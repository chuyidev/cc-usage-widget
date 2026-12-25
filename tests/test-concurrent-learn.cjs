'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const {setTimeout:wait}=require('node:timers/promises');
const {Meter}=require('../src/widget/task-cost.cjs');
const store=require('../src/widget/rates.cjs');
const root=fs.mkdtempSync(path.join(os.tmpdir(),'cc-batch-'));
let serial=0;
function fixture(amounts=[10,9.85,9.85], prices={m:'pending'}) {
  const dir=path.join(root,String(serial++));fs.mkdirSync(dir);
  const file=path.join(dir,'rates.json'),historyFile=path.join(dir,'history.json'),events=[];
  let calls=0,current=true;
  const meter=new Meter({delay:8,confirmDelay:8,historyFile,current:()=>current,
    rates:()=>({provider:'A',channel:'A',prices:new Map(Object.entries(prices).map(([model,source])=>[model,{rates:[1,1,1,1],multiplier:source==='local'?2:1,source}]))}),
    sample:async()=>{const amount=amounts[Math.min(calls++,amounts.length-1)];return amount==null?null:{amount,unit:'USD'};},
    publish:e=>events.push(JSON.parse(JSON.stringify(e))),learn:r=>store.learn(r,file),learned:()=>store.read(file)});
  function start(key,model='m',tokens=100000,resumed=false) {
    const turn={key,started:new Date().toISOString(),requests:0,models:new Map()};
    meter.onEvent({kind:'start',turn},resumed);
    turn.requests=1;turn.models.set(model,[tokens,0,0,0]);
    meter.onEvent({kind:'usage',turn});return turn;
  }
  function finish(turn,aborted=false) {turn.time=new Date().toISOString();turn.aborted=aborted;meter.onEvent({kind:'finish',turn});}
  async function settled() {
    for(let i=0;i<100 && meter.settling;i++) await wait(5);
    assert.equal(!!meter.settling,false,'settlement completed');
  }
  return {meter,start,finish,settled,events,rates:()=>store.read(file),history:()=>store.read(historyFile,[]),calls:()=>calls,changeChannel:()=>{current=false;}};
}
(async()=>{try {
  // Independent histories, one combined measurement, one sample per batch.
  let f=fixture(),a=f.start('a'),b=f.start('b','m',200000);
  f.finish(a);assert.deepEqual(f.rates(),{});f.finish(b);await f.settled();
  assert.equal(f.rates().A.m.value,.5);assert.equal(f.rates().A.m.samples,1);
  assert.deepEqual(f.history().map(r=>r.cost),[.05,.1]);
  assert.ok(f.history().every(r=>r.learningBatch.tasks===2 && r.balanceDelta==null));
  assert.equal(f.calls(),3,'baseline, final balance and confirmation only');
  assert.equal(f.events.filter(e=>e.kind==='repriced').length,2);

  // New work in the settlement window extends the original batch.
  f=fixture();a=f.start('a');f.finish(a);b=f.start('b','m',200000);f.finish(b);await f.settled();
  assert.equal(f.rates().A.m.value,.5);assert.equal(f.calls(),3);

  // New work while confirmation is pending cancels the old measurement.
  f=fixture([10,9.95,9.85,9.85]);a=f.start('a');f.finish(a);
  while(f.calls()<2) await wait(1);
  b=f.start('b','m',200000);f.finish(b);await f.settled();
  assert.equal(f.rates().A.m.value,.5);assert.equal(f.rates().A.m.samples,1);

  // Deduct fixed model charges; do not invent separate unknown model rates.
  f=fixture([10,9.55,9.55],{m:'pending',fixed:'local'});
  a=f.start('a');b=f.start('b','fixed',200000);f.finish(a);f.finish(b);await f.settled();
  assert.equal(f.rates().A.m.value,.5);assert.deepEqual(f.history().map(r=>r.cost),[.05,.4]);
  f=fixture([10,9.85,9.85],{m:'pending',other:'pending'});
  a=f.start('a');b=f.start('b','other',200000);f.finish(a);f.finish(b);await f.settled();
  assert.deepEqual(f.rates(),{});

  // Delayed debit is sampled again until the balance stabilizes.
  f=fixture([10,9.9,9.85,9.85]);a=f.start('a');b=f.start('b','m',200000);
  f.finish(a);f.finish(b);await f.settled();assert.equal(f.rates().A.m.value,.5);

  // Incomplete, interrupted, resumed or changed-channel batches must not teach.
  for(const reason of ['aborted','resumed','invalid','channel','missing']) {
    f=fixture(reason==='missing'?[null,9.85,9.85]:undefined);
    a=f.start('a','m',100000,reason==='resumed');b=f.start('b','m',200000);
    if(reason==='invalid') a.invalid='用量不完整';
    if(reason==='channel') f.changeChannel();
    f.finish(a,reason==='aborted');f.finish(b);await f.settled();
    assert.deepEqual(f.rates(),{},reason);
  }
  // A rejected batch must not prevent the next clean batch from calibrating.
  f=fixture([10,9.9,9.9,9.75,9.75]);a=f.start('a');f.finish(a,true);await f.settled();
  a=f.start('next','m',300000);f.finish(a);await f.settled();assert.equal(f.rates().A.m.value,.5);
  console.log('PASS concurrent batch calibration, settlement races, mixed models, delayed debits and rejected samples');
} finally {fs.rmSync(root,{recursive:true,force:true});}})().catch(error=>{console.error(error);process.exitCode=1;});
