const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),assert=require('node:assert/strict');
const {Meter,loadRates,reconcileHistory}=require('../src/widget/task-cost.cjs');
const {learn,resolve,read}=require('../src/widget/rates.cjs');
const {setTimeout:wait}=require('node:timers/promises');
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'cc-rate-'));
const file=path.join(dir,'rates.json'), historyFile=path.join(dir,'history.json');
const row={id:'A',meta:'{}',cost_multiplier:'1.0'};
const channel={...row,name:'Group A',cost_multiplier:'0.9'};
const db={prepare(sql) {
 return {
  get:()=>sql.includes('providers') ? channel : {multiplier:'1'},
  all:()=>[{model_id:'m',input_cost_per_million:'1'}, {model_id:'other',input_cost_per_million:'1'}]
 };
}};
const samples=[9,8.95,8.95],events=[];
const meter=new Meter({rates:()=>loadRates(db,'A',{},read(file)),current:()=>true,delay:10,
 publish:e=>events.push(JSON.parse(JSON.stringify(e))),sample:async()=>({amount:samples.shift(),unit:'USD'}),
 learn:r=>learn(r,file),learned:()=>read(file),historyFile});
(async()=>{
 try {
 const prior={key:'prior',source:'tokens',provider:'A',cost:.13,models:[
  {model:'m',base:.1,multiplier:.9,source:'pending'},
  {model:'other',base:.02,multiplier:2,source:'local'}
 ]};
 const unrelated={...prior,key:'unrelated',provider:'B'};
 fs.writeFileSync(historyFile,JSON.stringify([prior,unrelated]));
 const turn={key:'first',started:new Date().toISOString(),requests:0,models:new Map()};
 meter.onEvent({kind:'start',turn});
 await wait(5);
 turn.requests=1; turn.models.set('m',[100000,0,0,0]);turn.time=new Date().toISOString();
 meter.onEvent({kind:'usage',turn});
 assert.equal(events.at(-1).record.cost,.09);
 assert.equal(events.at(-1).record.models[0].source,'pending');
 meter.onEvent({kind:'finish',turn});
 await wait(2020);
 const ledger=read(historyFile),saved=read(file);
 assert.equal(ledger.length,3);
 assert.equal(ledger[0].cost,.09);
 assert.equal(ledger[0].models[0].source,'auto');
 assert.equal(ledger[1].cost,.13);
 assert.equal(ledger[2].cost,.05);
 assert.ok(events.some(e=>e.kind==='repriced' && e.key==='prior' && e.record.cost===.09));
 assert.deepEqual(reconcileHistory(historyFile,saved),[]);
 assert.equal(events.at(-1).record.models[0].multiplier,.5);
 assert.equal(resolve(row,'m',{},saved).value,.5);
 assert.equal(resolve(row,'other',{},saved),null);
 assert.equal(resolve({...row,id:'B'},'m',{},saved),null);
 assert.equal(resolve(row,'m',{A:{m:2}},saved).value,2);
 assert.equal(loadRates(db,'A',{},saved).prices.get('m').multiplier,.5);
 assert.equal(loadRates(db,'A',{},saved).prices.get('other').multiplier,.9);
 assert.equal(loadRates(db,'A',{A:{'*':.8}},saved).prices.get('m').multiplier,.8);
 assert.equal(learn({...ledger[2],key:'second',balanceDelta:.09},file),false);
 assert.equal(read(file).A.m.value,.5);
 console.log('PASS automatic multiplier, saved rate reuse, independent models/groups, configured priorities and anomaly rejection');
 } finally {fs.rmSync(dir,{recursive:true,force:true})}
})();
