const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),assert=require('node:assert/strict');
const {Meter}=require('../src/widget/task-cost.cjs');
const {learn,resolve,read}=require('../src/widget/rates.cjs');
const {setTimeout:wait}=require('node:timers/promises');
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'cc-rate-'));
const file=path.join(dir,'rates.json'), historyFile=path.join(dir,'history.json');
const row={id:'A',meta:'{}',cost_multiplier:'1.0'};
const config={provider:'A',channel:'Group A',prices:new Map([['m',{rates:[1,0,0,0],source:'pending',multiplier:1}]])};
const samples=[9,8.95,8.95],events=[];
const meter=new Meter({rates:()=>config,current:()=>true,delay:10,publish:e=>events.push(e),sample:async()=>({amount:samples.shift(),unit:'USD'}),learn:r=>learn(r,file),historyFile});
(async()=>{
 try {
 const turn={key:'first',started:new Date().toISOString(),requests:0,models:new Map()};
 meter.onEvent({kind:'start',turn});
 await wait(5);
 turn.requests=1; turn.models.set('m',[100000,0,0,0]);turn.time=new Date().toISOString();
 meter.onEvent({kind:'finish',turn});
 await wait(2020);
 const ledger=read(historyFile),saved=read(file);
 assert.equal(ledger.length,1);
 assert.equal(ledger[0].cost,.05);
 assert.equal(events.at(-1).record.models[0].multiplier,.5);
 assert.equal(resolve(row,'m',{},saved).value,.5);
 assert.equal(resolve(row,'other',{},saved),null);
 assert.equal(resolve({...row,id:'B'},'m',{},saved),null);
 assert.equal(resolve(row,'m',{A:{m:2}},saved).value,2);
 assert.equal(resolve({...row,cost_multiplier:'0.9'},'m',{},saved).value,.9);
 assert.equal(learn({...ledger[0],key:'second',balanceDelta:.09},file),false);
 assert.equal(read(file).A.m.value,.5);
 console.log('PASS automatic multiplier, saved rate reuse, independent models/groups, configured priorities and anomaly rejection');
 } finally {fs.rmSync(dir,{recursive:true,force:true})}
})();
