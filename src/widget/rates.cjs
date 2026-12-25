'use strict';
const fs = require('node:fs');
const path = require('node:path');
const learnedFile = path.join(__dirname,'learned-rates.json');
function read(file, fallback={}) {
  if (!fs.existsSync(file)) return fallback;
  return JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
}
function positive(n) { return Number.isFinite(+n) && +n>0 ? +n : null; }
function explicit(row) {
  const meta = JSON.parse(row.meta || '{}');
  // The database column defaults to 1.0 even for channels with no setting.
  return positive(meta.costMultiplier) ?? (+row.cost_multiplier!==1 ? positive(row.cost_multiplier) : null);
}
function resolve(row,model,manual,learned) {
  const custom = positive(manual[row.id]?.['*']) ?? positive(manual[row.id]?.[model]);
  if (custom) return {value:custom,source:'local'};
  const channel = explicit(row);
  if (channel) return {value:channel,source:'channel'};
  const saved = learned[row.id]?.[model];
  if (positive(saved?.value)) return {value:+saved.value,source:'auto',samples:saved.samples};
  return null;
}
function display(row) {
  const manual=read(path.join(__dirname,'cost-rates.json')), learned=read(learnedFile);
  const models=[...new Set([...Object.keys(manual[row.id]||{}),...Object.keys(learned[row.id]||{})])];
  const model=models.sort((a,b)=>(learned[row.id]?.[b]?.updated||0)-(learned[row.id]?.[a]?.updated||0))[0];
  const rate=resolve(row,model,manual,learned);
  return rate ? {...rate,model:rate.source==='channel'?null:model} : null;
}
function learn(record, file=learnedFile) {
  const m=record.models[0];
  if (record.models.length!==1 || !m || m.base<=0 || !['auto','pending'].includes(m.source)) return false;
  const ratio=record.balanceDelta/m.base;
  if (!positive(ratio) || ratio>1000 || record.balanceDelta<0.00001) return false;
  const learned=read(file);
  const group=learned[record.provider] ||= {};
  const old=group[m.model];
  if (old?.key===record.key) return false;
  // Do not replace an established rate with a single inconsistent account delta.
  if (old && Math.abs(old.value-ratio)>Math.max(0.00005,0.01*old.value)) return false;
  const samples=(old?.samples||0)+1;
  const value=+(((old?.value||0)*(samples-1)+ratio)/samples).toPrecision(6);
  if (!positive(value)) return false;
  group[m.model]={value,samples,updated:Date.now(),key:record.key};
  const tmp=file+'.'+process.pid+'.tmp';
  fs.writeFileSync(tmp,JSON.stringify(learned,null,2),'utf8');
  fs.renameSync(tmp,file);
  m.multiplier=value;
  m.source='auto';
  m.samples=samples;
  m.calibrated=true;
  record.cost=+(m.base*value).toFixed(12);
  record.learningSample=true;
  return true;
}
module.exports={read,learnedFile,resolve,display,learn};
