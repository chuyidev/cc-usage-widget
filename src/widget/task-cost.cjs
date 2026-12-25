'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { setTimeout: wait } = require('node:timers/promises');
const rateStore = require('./rates.cjs');
const round = n => Number(n.toFixed(12));

function cleanTitle(text) {
  let value=String(text||'');
  const request=value.match(/(?:^|\n)##\s*My request:\s*([\s\S]*)$/i);
  if (request) value=request[1];
  else value=value.replace(/[\s\S]*?^#\s*Files mentioned by the user:[\s\S]*$/im,'');
  return value.replace(/^<environment_context>[\s\S]*?<\/environment_context>\s*/i,'')
    .replace(/^\s*#{1,6}\s+/gm,'').replace(/\s+/g,' ').trim();
}

function loadRates(db, provider, overrides = {}, learned = {}) {
  const channel = db.prepare("SELECT id, name, meta, cost_multiplier FROM providers WHERE app_type='codex' AND id=?").get(provider);
  if (!channel) return null;
  const fallback = db.prepare("SELECT default_cost_multiplier AS multiplier FROM proxy_config WHERE app_type='codex'").get();
  const provisional = rateStore.provisional(channel,overrides,learned) ?? fallback?.multiplier ?? 1;
  const prices = new Map();
  for (const p of db.prepare('SELECT * FROM model_pricing').all()) {
    const custom = rateStore.resolve(channel,p.model_id,overrides,learned);
    const multiplier = Number(custom?.value ?? provisional);
    if (!Number.isFinite(multiplier) || multiplier <= 0) continue;
    const rates = ['input','cache_read','cache_creation','output'].map(k => {
      const v = p[k + '_cost_per_million'];
      return v == null || v === '' ? NaN : Number(v);
    });
    prices.set(p.model_id, {rates, multiplier, source:custom?.source || 'pending', samples:custom?.samples, calibrated:custom != null});
  }
  return {provider, channel: channel.name, prices};
}

// A token_count reports the last request, plus the session-wide counter.
// Never charge the full session counter, even on the first event after restart.
class Session {
  constructor() {
    this.id = null;
    this.turn = null;
    this.total = null;
    this.pendingTitle = '';
  }
  read({type, timestamp, payload: p}) {
    if (!p) return;
    if (type === 'session_meta') {
      this.id = p.model_provider === 'custom' ? (p.session_id || p.id) : null;
      return;
    }
    if (type === 'response_item' && p.role === 'user') {
      const text = (p.content || []).filter(item => item.type === 'input_text')
        .map(item => item.text || '').join('\n').trim();
      const title = cleanTitle(text);
      if (title && !title.startsWith('<environment_context>')) {
        const titleText = [...title].slice(0, 120).join('');
        if (this.turn && !this.turn.title) {
          this.turn.title = titleText;
          return {kind:'title', turn:this.turn, title:titleText};
        }
        this.pendingTitle = titleText;
      }
      return;
    }
    if (!this.id) return;
    if (type === 'turn_context') {
      if (this.turn && p.turn_id === this.turn.turnId) this.turn.model = p.model;
      return;
    }
    if (type !== 'event_msg') return;
    if (p.type === 'task_started' && p.turn_id) {
      if (this.turn?.turnId === p.turn_id) return;
      const previous = this.turn;
      this.turn = {
        sessionId: this.id, turnId: p.turn_id, key: this.id + ':' + p.turn_id,
        started: timestamp, title: this.pendingTitle, requests: 0, models: new Map()
      };
      this.pendingTitle = '';
      return {kind:'start', turn:this.turn, previous};
    }
    const t = this.turn;
    if (p.type === 'token_count' && p.info) {
      const {last_token_usage:u, total_token_usage:sum} = p.info;
      const total = sum?.total_tokens;
      if (total != null && total === this.total) return;
      this.total = total ?? null;
      if (!t || (p.turn_id && p.turn_id !== t.turnId)) return;
      if (!u || !t.model) {
        t.invalid = '用量不完整';
      } else {
        const input = u.input_tokens, read = u.cached_input_tokens ?? 0;
        const write = u.cache_write_input_tokens ?? 0;
        const output = u.output_tokens + (p.info.last_usage_includes_reasoning === false ? (u.reasoning_output_tokens ?? 0) : 0);
        const counts = [input - read - write, read, write, output];
        if (!counts.every(x => Number.isSafeInteger(x) && x >= 0)) {
          t.invalid = '用量异常';
        } else {
          const old = t.models.get(t.model) || [0,0,0,0];
          t.models.set(t.model, counts.map((n,i) => old[i] + n));
          t.requests++;
        }
      }
      return {kind:'usage', turn:t};
    }
    if (t && p.turn_id === t.turnId && ['task_complete','turn_aborted'].includes(p.type)) {
      this.turn = null;
      t.time = timestamp;
      t.aborted = p.type === 'turn_aborted';
      return {kind:'finish', turn:t};
    }
  }
}

function estimate(t, config) {
  if (!config || t.invalid || !t.requests) return null;
  const models = [];
  let cost = 0;
  for (const [model, counts] of t.models) {
    const price = config.prices.get(model);
    if (!price) return null;
    const {rates,multiplier,calibrated} = price;
    let base = 0;
    for (let i=0; i<counts.length; i++) {
      if (!counts[i]) continue;
      if (!Number.isFinite(rates[i]) || rates[i] < 0) return null;
      base += counts[i] * rates[i];
    }
    const [input, cached, written, output] = counts;
    models.push({model,input,cached,written,output,multiplier,calibrated,source:price.source,samples:price.samples,base:round(base/1e6)});
    cost += base * multiplier / 1e6;
  }
  return {
    key:t.key, started:t.started, time:t.time, title:t.title || '', provider:config.provider, channel:config.channel,
    label:t.aborted ? '已中断' : t.time ? '任务完成' : '进行中',
    requests:t.requests, cost:round(cost), unit:'USD', models, source:'tokens'
  };
}

function writeHistory(file, history) {
  const tmp = file + '.' + process.pid + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(history.slice(-100), null, 2), 'utf8');
  fs.renameSync(tmp,file);
}

function reconcileHistory(file, learned) {
  if (!file || !fs.existsSync(file)) return [];
  const history = rateStore.read(file,[]);
  const changed = history.filter(record => rateStore.reprice(record,learned));
  if (changed.length) writeHistory(file,history);
  return changed;
}

function expireInactive(session, meter, lastEvent, now=Date.now(), timeout=10*60*1000) {
  const turn = session.turn;
  if (!turn || now - lastEvent < timeout) return false;
  session.turn = null;
  turn.time = new Date(now).toISOString();
  turn.aborted = true;
  turn.stale = true;
  meter.onEvent({kind:'finish',turn},true);
  return true;
}

function save(file, record, updateOnly=false) {
  const history = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'')) : [];
  const index = history.findIndex(h => h.key === record.key);
  if (index >= 0) history[index] = record;
  else if (!updateOnly) history.push(record);
  else return;
  writeHistory(file,history);
}

class Meter {
  constructor({rates, current, publish, sample, historyFile, learn, learned=()=>({}), delay=2500, confirmDelay=1800}) {
    Object.assign(this,{rates,current,publish,sample,historyFile,learn,learned,delay,confirmDelay});
    this.activeSince=0;
    this.active = new Map();
    this.generation = 0;
    // Each update belongs to one turn, including turns without usage yet.
  }
  status(t) {
    const record = estimate(t, t.config);
    if (record) rateStore.reprice(record,this.learned());
    if (record) return {record, active:this.active.size};
    const text = t.invalid || (!t.config ? '渠道已变更' : t.requests ? '缺少费率' : t.time ? '暂无用量' : '任务中');
    return {text,active:this.active.size};
  }
  notify(t, kind, status=this.status(t)) {
    this.publish({...status, key:t.key, started:t.started, title:t.title || '', stale:!!t.stale, kind, settling:!!this.settling});
  }
  persist(record, updateOnly=false) {
    if (!this.historyFile) return;
    try {
      rateStore.reprice(record,this.learned());
      save(this.historyFile,record,updateOnly);
    }
    catch { this.publish({text:'历史保存失败'}); }
  }
  onEvent({kind,turn:t,previous}, resumed=false) {
    if (Date.parse(t.started) < this.activeSince) return;
    if (kind === 'start' || !this.active.has(t.key)) {
      if (previous && this.active.delete(previous.key)) {
        if (this.batch) this.batch.invalid = true;
        previous.time = t.started;
        previous.aborted = true;
        const final = this.status(previous);
        if (final.record) this.persist(final.record);
        this.notify(previous,'finish',final);
      }
      this.generation++;
      this.settling = false;
      t.config = this.rates();
      // Keep the same baseline if another task starts during settlement.
      if (!this.batch) {
        this.batch = {turns:new Map(), invalid:false};
        if (!resumed && kind === 'start' && t.config && this.sample) {
          this.batch.before = Promise.resolve(this.sample()).catch(()=>null);
        } else this.batch.invalid = true;
      }
      if (resumed || !t.config) this.batch.invalid = true;
      this.batch.turns.set(t.key,t);
      this.active.set(t.key,t);
    }
    if (t.config && !this.current()) t.invalid = '渠道已变更';
    if (t.invalid || t.aborted || t.stale) this.batch.invalid = true;
    if (kind !== 'finish') return this.notify(t,kind);
    this.active.delete(t.key);
    const result = this.status(t);
    if (result.record) this.persist(result.record);
    this.settling = !this.active.size && !!this.sample && !!t.config && !t.invalid;
    this.notify(t,'finish',result);
    if (this.settling) {
      const generation = this.generation;
      const batch = this.batch;
      void this.compare(t,result.record,generation,batch).catch(() => null).then(balance => {
        if (this.generation !== generation) return;
        this.batch = null;
        this.settling = false;
        this.publish({...balance, key:t.key, kind:'settled', settling:false});
      });
    }
    if (!this.active.size && !this.settling) this.batch = null;
  }
  saveBalance(record, after) {
    record.balanceAfter = after.amount;
    record.balanceUnit = after.unit;
    record.balanceTime = new Date().toISOString();
    this.persist(record,true);
  }
  async compare(t, record, generation, batch) {
    // A balance difference can support the estimate, but cannot identify a request.
    await wait(this.delay);
    if (this.generation !== generation || !this.current()) return;
    const before = await batch.before;
    if (this.generation !== generation || !this.current()) return;
    let after = await this.sample();
    if (!after || this.generation !== generation || !this.current()) return;
    const event = {balance:after.amount, unit:after.unit};
    if (record) {
      this.saveBalance(record,after);
      event.record = record;
    }
    const turns = [...batch.turns.values()];
    if (record && turns.length === 1 && !batch.invalid && before?.unit === 'USD' && after.unit === 'USD' && before.amount > after.amount) {
      record.balanceDelta = round(before.amount - after.amount);
      record.matches = Math.abs(record.cost-record.balanceDelta) <= 1e-8;
      this.persist(record,true);
    }
    if (!batch.invalid && before?.unit === 'USD' && after.unit === 'USD' && before.amount > after.amount) {
      const records = turns.filter(turn=>turn.requests).map(turn=>estimate(turn,turn.config));
      if (this.learn && batchSample(records,round(before.amount-after.amount))) {
        let stable = false;
        for (let attempt=0; attempt<4; attempt++) {
          await wait(this.confirmDelay);
          if (this.generation !== generation || !this.current()) return;
          const confirm=await this.sample();
          if (this.generation !== generation || !this.current()) return;
          if (confirm?.unit !== 'USD' || confirm.amount > after.amount) break;
          if (confirm.amount === after.amount) { stable=true; break; }
          after=confirm;
        }
        const candidate = stable && batchSample(records,round(before.amount-after.amount));
        if (candidate) {
          event.balance=after.amount;
          if (record) this.saveBalance(record,after);
          try {
            if (this.learn(candidate)) {
              // Apply the batch rate to every member, including existing auto estimates.
              for (const member of records) {
                for (const model of member.models) {
                  if (model.model !== candidate.models[0].model || !['pending','auto'].includes(model.source)) continue;
                  Object.assign(model,{multiplier:candidate.models[0].multiplier,source:'auto',calibrated:true,samples:candidate.models[0].samples});
                }
                member.cost = round(member.models.reduce((sum,m)=>sum+m.base*m.multiplier,0));
                member.learningBatch = {key:candidate.key,tasks:turns.length,balanceDelta:round(before.amount-after.amount)};
                if (turns.length === 1) {
                  member.balanceDelta = round(before.amount-after.amount);
                  member.learningSample = true;
                  member.matches = Math.abs(member.cost-member.balanceDelta) <= 1e-8;
                }
                if (member.key === record?.key) {
                  Object.assign(member,{balanceAfter:after.amount,balanceUnit:after.unit,balanceTime:record.balanceTime});
                  Object.assign(record,member);
                }
                this.persist(member,true);
                this.publish({key:member.key,kind:'repriced',record:member});
              }
              for (const corrected of reconcileHistory(this.historyFile,this.learned())) {
                this.publish({key:corrected.key,kind:'repriced',record:corrected});
              }
            }
          } catch { if (record) record.learnFailed=true; }
        }
      }
    }
    return event;
  }
}
// One account delta determines one unknown model rate. Known local rates can
// be subtracted; multiple unknown model rates cannot be identified separately.
function batchSample(records, delta) {
  if (!records.length || records.some(r=>!r || r.provider!==records[0].provider)) return null;
  const pending = new Set(records.flatMap(r=>r.models.filter(m=>m.source==='pending').map(m=>m.model)));
  const targets = pending.size ? pending : new Set(records.flatMap(r=>r.models.filter(m=>m.source==='auto').map(m=>m.model)));
  if (targets.size !== 1) return null;
  const unknown = new Map();
  let known = 0;
  for (const record of records) for (const m of record.models) {
    if (targets.has(m.model) && ['pending','auto'].includes(m.source)) {
      const combined = unknown.get(m.model) || {...m,base:0};
      combined.base = round(combined.base+m.base);
      unknown.set(m.model,combined);
    } else known += m.base*m.multiplier;
  }
  if (unknown.size !== 1 || delta <= known) return null;
  return {key:'batch:'+JSON.stringify(records.map(r=>r.key).sort()),provider:records[0].provider,
    models:[...unknown.values()],balanceDelta:round(delta-known)};
}
function watchSessions(root, meter, report, onEnd = () => {}, track = () => true) {
  const files = new Map();
  const started = Date.now();
  function read(file) {
    if (!file.endsWith('.jsonl') || !path.basename(file).startsWith('rollout-')) return;
    const stat = fs.statSync(file, {throwIfNoEntry:false});
    if (!stat) return;
    let c = files.get(file);
    if (!c || stat.size < c.offset) {
      c = {offset:0, pending:Buffer.alloc(0), session:new Session()};
      files.set(file,c);
    }
    if (stat.size === c.offset) return;
    const fd = fs.openSync(file,'r');
    try {
      while (c.offset < stat.size) {
        const chunk = Buffer.allocUnsafe(Math.min(stat.size-c.offset,131072));
        const n = fs.readSync(fd,chunk,0,chunk.length,c.offset);
        if (!n) break;
        c.offset += n;
        const bytes = Buffer.concat([c.pending,chunk.subarray(0,n)]);
        let at = 0, end;
        while ((end = bytes.indexOf(10,at)) >= 0) {
          const line = bytes.subarray(at,end);
          at = end+1;
          if (!['session_meta','turn_context','task_started','task_complete','turn_aborted','token_count','response_item'].some(k => line.includes(k))) continue;
          let record;
          try { record = JSON.parse(line); } catch { continue; }
          const event = record.payload;
          const time = Date.parse(record.timestamp);
          if (record.type === 'event_msg' && event?.turn_id && time >= started &&
              (!event.root_turn_id || event.turn_id === event.root_turn_id) &&
              (event.type === 'task_complete' || event.type === 'turn_aborted')) {
            onEnd();
          }
          const change = c.session.read(record);
          if (!change) continue;
          c.lastEvent = Date.parse(record.timestamp);
          if (c.lastEvent < started || !track(change.turn)) continue;
          meter.onEvent(change,Date.now()-time>5000);
        }
        c.pending = Buffer.from(bytes.subarray(at));
      }
    } finally { fs.closeSync(fd); }
    const turn = c.session.turn;
    if (turn && !meter.active.has(turn.key) && c.lastEvent > started-600000 && track(turn)) {
      meter.onEvent({kind:'start',turn},true);
    }
  }
  function scan(file) {
    try { read(file); } catch { report(); }
  }
  const watcher = fs.watch(root,{recursive:true},(_,name) => {
    if (name) scan(path.join(root,name));
  });
  watcher.on('error',report);
  for (const name of fs.readdirSync(root,{recursive:true})) {
    if (!name.endsWith('.jsonl')) continue;
    const file = path.join(root,name);
    // On Windows the modification time can stay at creation until the writer closes the file.
    if (fs.statSync(file,{throwIfNoEntry:false})?.mtimeMs > started-86400000) scan(file);
  }
  // File-change notifications can be coalesced on Windows.
  const poll = setInterval(() => {
    for (const [file,c] of files) {
      if (c.session.turn) {
        scan(file);
        if (c.session.turn) expireInactive(c.session,meter,c.lastEvent);
      }
    }
  },2000);
  poll.unref();
  watcher.once('close',()=>clearInterval(poll));
  return watcher;
}

module.exports = {Meter, Session, estimate, loadRates, watchSessions, reconcileHistory, expireInactive, cleanTitle};
if (require.main === module) {
  const provider = process.argv[2];
  const home = path.join(process.env.USERPROFILE,'.cc-switch');
  const db = new (require('node:sqlite').DatabaseSync)(path.join(home,'cc-switch.db'),{readOnly:true});
  const overrides = () => rateStore.read(path.join(__dirname,'cost-rates.json'));
  const check = db.prepare("SELECT 1 FROM providers WHERE id=? AND app_type='codex' AND is_current=1");
  const publish = event => process.stdout.write(JSON.stringify(event)+'\n');
  async function sample() {
    try {
      const {data} = await require('./query.cjs')(provider,'codex',true);
      const plan = Array.isArray(data) ? (data.length === 1 ? data[0] : null) : data;
      if (!plan || plan.isValid === false || plan.remaining == null || !plan.unit) return null;
      const amount = Number(plan.remaining);
      if (Number.isFinite(amount)) return {amount,unit:String(plan.unit)};
    } catch {}
    return null;
  }
  const meter = new Meter({
    publish, sample, learn:rateStore.learn, rates:()=>loadRates(db,provider,overrides(),rateStore.read(rateStore.learnedFile)), current:()=>!!check.get(provider),
    learned:()=>rateStore.read(rateStore.learnedFile),
    historyFile:path.join(home,'cc-usage-task-history.json')
  });
  try { reconcileHistory(meter.historyFile,rateStore.read(rateStore.learnedFile)); }
  catch { publish({text:'历史倍率更新失败'}); }
  meter.activeSince = Number(process.argv[3]) || 0;
  const root = path.join(process.env.CODEX_HOME || path.join(process.env.USERPROFILE,'.codex'),'sessions');
  const watcher = watchSessions(root,meter,()=>publish({text:'任务记录读取失败'}),
    ()=>publish({taskEnded:true}),
    turn=>provider!=='--balance-only' && (meter.active.has(turn.key) || !!check.get(provider)));
  process.stdin.resume();
  process.stdin.on('end',()=>{ watcher.close(); db.close(); process.exit(0); });
}



