const {Session,Meter,watchSessions,estimate}=require('../src/widget/task-cost.cjs');
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {setTimeout:wait}=require('node:timers/promises');
const prices=new Map([['model',{rates:[8,.4,10,40],multiplier:.5,calibrated:true}]]);
const rates=()=>({provider:'mock',channel:'模拟',prices});
const root=fs.mkdtempSync(path.join(os.tmpdir(),'widget-test-'));
const historyFile=path.join(root,'history.json');
const read=()=>JSON.parse(fs.readFileSync(historyFile,'utf8'));
const events=[],samples=[10,9.88,9.88,9.88];
const meter=new Meter({rates,current:()=>true,publish:e=>events.push(e),sample:async()=>({amount:samples.shift(),unit:'USD'}),historyFile,delay:25});
const meta=id=>({type:'session_meta',payload:{id,model_provider:'custom'}});
const msg=(type,turn_id)=>({type:'event_msg',payload:{type,turn_id}});
const context=turn_id=>({type:'turn_context',payload:{turn_id,model:'model'}});
const count=(total,n)=>({type:'event_msg',payload:{type:'token_count',info:{total_token_usage:{total_tokens:total},last_token_usage:{input_tokens:n,cached_input_tokens:100,cache_write_input_tokens:10,output_tokens:20,reasoning_output_tokens:5},last_usage_includes_reasoning:true}}});
const start=id=>[meta(id),msg('task_started',id),context(id)];
const add=(id,rows,time=new Date().toISOString())=>fs.appendFileSync(path.join(root,'rollout-'+id+'.jsonl'),rows.map(r=>JSON.stringify({...r,timestamp:time})+'\n').join(''));
(async()=>{
 const old=new Date(Date.now()-5000).toISOString();
 add('R',[...start('R'),count(5000,200)],old);
 const watcher=watchSessions(root,meter,()=>{throw Error('watch failed')});
 try{
  assert.equal(meter.active.size,1);
  assert.equal(events.at(-1).record.cost,.00083);
  add('R',[count(5000,200),msg('task_complete','R')]);await wait(150);
  assert.equal(read()[0].requests,1);
  add('A',[...start('A'),count(1020,1000)]);await wait(100);
  add('B',[...start('B'),count(520,500)]);await wait(100);
  assert.equal(events.at(-1).active,2);
  add('A',[count(1020,1000),count(2040,1000),msg('task_complete','A')]);await wait(100);
  assert.equal(events.at(-1).record.key,'A:A');
  assert.equal(events.at(-1).kind,'finish');
  assert.equal(events.at(-2).record.requests,2);
  assert.ok(events.some(e=>e.key==='B:B' && e.kind==='start' && !e.record));
  add('B',[msg('turn_aborted','B')]);await wait(150);
  const [r,a,b]=read();
  assert.equal(a.requests,2);assert.equal(b.requests,1);
  assert.equal(a.cost,.00806);assert.equal(b.cost,.00203);
  assert.equal(b.label,'已中断');assert(!a.balanceDelta&&!b.balanceDelta);
  samples.splice(0,samples.length,8,7.9);
  add('C',[...start('C'),count(520,500),msg('task_complete','C')]);await wait(180);
  const c=read().at(-1);
  assert.equal(c.cost,.00203);assert.equal(c.balanceDelta,.1);assert.equal(c.matches,false);
  add('D',[...start('D'),msg('task_complete','D')]);await wait(150);
  assert.equal(read().length,4);
  assert.equal(estimate({requests:1,models:new Map([['unknown',[1,0,0,1]]])},rates()),null);
  console.log('PASS replay, deduplication, concurrency, cached input, cache creation, reasoning, abort, mismatch and missing rates');
 }finally{watcher.close();fs.rmSync(root,{recursive:true,force:true})}
})()
