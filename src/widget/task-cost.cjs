'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { setTimeout: wait } = require('node:timers/promises');
const rateStore = require('./rates.cjs');
const round = n => Number(n.toFixed(12));

function loadRates(db, provider, overrides = {}, learned = {}) {
  const channel = db.prepare("SELECT id, name, meta, cost_multiplier FROM providers WHERE app_type='codex' AND id=?").get(provider);
  if (!channel) return null;
  const fallback = db.prepare("SELECT default_cost_multiplier AS multiplier FROM proxy_config WHERE app_type='codex'").get();
  const prices = new Map();
  for (const p of db.prepare('SELECT * FROM model_pricing').all()) {
    const custom = rateStore.resolve(channel,p.model_id,overrides,learned);
    const multiplier = Number(custom?.value ?? fallback?.multiplier ?? 1);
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
  }
  read({type, timestamp, payload: p}) {
    if (!p) return;
    if (type === 'session_meta') {
      this.id = p.model_provider === 'custom' ? (p.session_id || p.id) : null;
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
        started: timestamp, requests: 0, models: new Map()
      };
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
    key:t.key, started:t.started, time:t.time, provider:config.provider, channel:config.channel,
    label:t.aborted ? '已中断' : t.time ? '任务完成' : '进行中',
    requests:t.requests, cost:round(cost), unit:'USD', models, source:'tokens'
  };
}

function save(file, record, updateOnly=false) {
  const history = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'')) : [];
  const index = history.findIndex(h => h.key === record.key);
  if (index >= 0) history[index] = record;
  else if (!updateOnly) history.push(record);
  else return;
  const tmp = file + '.' + process.pid + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(history.slice(-100), null, 2), 'utf8');
  fs.renameSync(tmp,file);
}

class Meter {
  constructor({rates, current, publish, sample, historyFile, learn, delay=2500}) {
    Object.assign(this,{rates,current,publish,sample,historyFile,learn,delay});
    this.activeSince=0;
    this.active = new Map();
    this.generation = 0;
    // Each update belongs to one turn, including turns without usage yet.
  }
  status(t) {
    const record = estimate(t, t.config);
    if (record) return {record, active:this.active.size};
    const text = t.invalid || (!t.config ? '渠道已变更' : t.requests ? '缺少费率' : t.time ? '暂无用量' : '任务中');
    return {text,active:this.active.size};
  }
  notify(t, kind, status=this.status(t)) {
    this.publish({...status, key:t.key, started:t.started, kind, settling:!!this.settling});
  }
  persist(record, updateOnly=false) {
    if (!this.historyFile) return;
    try { save(this.historyFile,record,updateOnly); }
    catch { this.publish({text:'历史保存失败'}); }
  }
  onEvent({kind,turn:t,previous}, resumed=false) {
    if (Date.parse(t.started) < this.activeSince) return;
    if (kind === 'start' || !this.active.has(t.key)) {
      if (previous && this.active.delete(previous.key)) {
        previous.time = t.started;
        previous.aborted = true;
        const final = this.status(previous);
        if (final.record) this.persist(final.record);
        this.notify(previous,'finish',final);
      }
      this.generation++;
      this.settling = false;
      t.config = this.rates();
      if (this.active.size) {
        for (const other of this.active.values()) other.shared = true;
        t.shared = true;
      }
      if (!resumed && kind === 'start' && !t.shared && t.config && this.sample) {
        t.before = this.sample().then(b => { if (!t.requests && !t.time) t.early=true; return b; });
      }
      this.active.set(t.key,t);
    }
    if (t.config && !this.current()) t.invalid = '渠道已变更';
    if (kind !== 'finish') return this.notify(t,kind);
    this.active.delete(t.key);
    const result = this.status(t);
    if (result.record) this.persist(result.record);
    this.settling = !this.active.size && !!this.sample && !!t.config && !t.invalid;
    this.notify(t,'finish',result);
    if (this.settling) {
      const generation = this.generation;
      void this.compare(t,result.record,generation).catch(() => null).then(balance => {
        if (this.generation !== generation) return;
        this.settling = false;
        this.publish({...balance, key:t.key, kind:'settled', settling:false});
      });
    } else if (result.record && this.sample && t.config && !t.invalid) {
      void wait(this.delay).then(()=>this.sample()).then(after=>{
        if (!after) return;
        this.saveBalance(result.record,after);
      }).catch(()=>null);
    }
  }
  saveBalance(record, after) {
    record.balanceAfter = after.amount;
    record.balanceUnit = after.unit;
    record.balanceTime = new Date().toISOString();
    this.persist(record,true);
  }
  async compare(t, record, generation) {
    // A balance difference can support the estimate, but cannot identify a request.
    await wait(this.delay);
    if (this.generation !== generation || !this.current()) return;
    const before = await t.before, after = await this.sample();
    if (!after || this.generation !== generation || !this.current()) return;
    const event = {balance:after.amount, unit:after.unit};
    if (record) {
      this.saveBalance(record,after);
      event.record = record;
    }
    if (record && !t.shared && before?.unit === 'USD' && after.unit === 'USD' && before.amount > after.amount) {
      record.balanceDelta = round(before.amount - after.amount);
      if (this.learn && t.early && !t.aborted && record.models.length===1 &&
          ['pending','auto'].includes(record.models[0].source)) {
        await wait(1800);
        if (this.generation !== generation || !this.current()) return;
        const confirm=await this.sample();
        if (this.generation !== generation || !this.current()) return;
        if (confirm?.unit==='USD' && confirm.amount===after.amount) {
          try { this.learn(record); } catch { record.learnFailed=true; }
        }
      }
      record.matches = Math.abs(record.cost-record.balanceDelta) <= 1e-8;
      this.persist(record,true);
      event.record = record;
    }
    return event;
  }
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
          if (!['session_meta','turn_context','task_started','task_complete','turn_aborted','token_count'].some(k => line.includes(k))) continue;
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
    for (const [file,c] of files) if (c.session.turn) scan(file);
  },2000);
  poll.unref();
  watcher.once('close',()=>clearInterval(poll));
  return watcher;
}

module.exports = {Meter, Session, estimate, loadRates, watchSessions};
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
    publish, sample, learn:rateStore.learn, rates:()=>loadRates(db,provider,overrides(),rateStore.read(rateStore.learnedFile)), current:()=>true,
    historyFile:path.join(home,'cc-usage-task-history.json')
  });
  meter.activeSince = Number(process.argv[3]) || 0;
  const root = path.join(process.env.CODEX_HOME || path.join(process.env.USERPROFILE,'.codex'),'sessions');
  const watcher = watchSessions(root,meter,()=>publish({text:'任务记录读取失败'}),
    ()=>publish({taskEnded:true}),
    turn=>provider!=='--balance-only' && (meter.active.has(turn.key) || !!check.get(provider)));
  process.stdin.resume();
  process.stdin.on('end',()=>{ watcher.close(); db.close(); process.exit(0); });
}



