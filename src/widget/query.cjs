const { DatabaseSync } = require('node:sqlite');
const vm = require('node:vm');
const path = require('node:path');
function providers() {
  const db = new DatabaseSync(path.join(process.env.USERPROFILE,'.cc-switch','cc-switch.db'),{readOnly:true});
  try { return db.prepare('SELECT id,app_type,name,settings_config,meta,is_current,cost_multiplier FROM providers ORDER BY app_type,sort_index,name').all(); }
  finally { db.close(); }
}
async function query(id, app, currentOnly = false) {
  const rows=providers();
  if(id==='list') return rows.map(p=>({id:p.id,app:p.app_type,name:p.name,current:!!p.is_current,rate:require('./rates.cjs').display(p),enabled:!!JSON.parse(p.meta).usage_script?.enabled}));
  const p=rows.find(p=>p.id===id&&p.app_type===app);
  if(!p) throw Error('渠道已删除，请重新加载渠道');
  if(currentOnly && !p.is_current) throw Error('渠道已切换');
  const s=JSON.parse(p.settings_config), u=JSON.parse(p.meta).usage_script;
  if(!u?.enabled || !u.code) throw Error('此渠道尚未启用用量查询，请在 CC Switch 中配置后刷新');
  const env=s.env||{}, auth=s.auth||{};
  const config=s.config||'';
  const val=(key)=>typeof config==='string'?config.match(new RegExp('(?:^|\\n)\\s*'+key+'\\s*=\\s*"([^"\\n]*)"'))?.[1]:config[key];
  const vars={baseUrl:u.baseUrl||env.ANTHROPIC_BASE_URL||env.OPENAI_BASE_URL||env.GOOGLE_GEMINI_BASE_URL||val('base_url')||s.baseURL||'',apiKey:u.apiKey||auth.OPENAI_API_KEY||env.ANTHROPIC_AUTH_TOKEN||env.ANTHROPIC_API_KEY||env.OPENAI_API_KEY||env.GEMINI_API_KEY||val('experimental_bearer_token')||'',accessToken:u.accessToken||'',userId:u.userId||''};
  const code=u.code.replace(/\{\{(baseUrl|apiKey|accessToken|userId)\}\}/g,(_,k)=>JSON.stringify(String(vars[k])).slice(1,-1));
  const context=vm.createContext({});
  const spec=vm.runInContext(code,context,{timeout:1000});
  if(!spec?.request?.url || typeof spec.extractor!=='function') throw Error('查询脚本格式不受支持');
  const req=spec.request, url=new URL(req.url);
  if(!['https:','http:'].includes(url.protocol)) throw Error('查询地址格式不正确');
  const res=await fetch(url,{method:req.method||'GET',headers:req.headers,body:req.body==null?undefined:typeof req.body==='string'?req.body:JSON.stringify(req.body),redirect:'error',signal:AbortSignal.timeout(Math.min(Math.max(Number(u.timeout)||10,1),60)*1000)});
  if(!res.ok) throw Error('渠道查询返回 HTTP '+res.status);
  const raw=await res.text(); if(raw.length>2000000) throw Error('查询响应过大');
  let data; try {data=JSON.parse(raw)} catch {data=raw}
  context.response=JSON.stringify(data);
  const result=vm.runInContext('('+spec.extractor.toString()+')(JSON.parse(response))',context,{timeout:1000});
  return {data:result,time:new Date().toISOString(),interval:Number(u.autoQueryInterval)||0};
}
module.exports = query;
if (require.main === module) {
  query(process.argv[2], process.argv[3]).then(data=>console.log(JSON.stringify({ok:true,result:data}))).catch(()=>{console.log(JSON.stringify({ok:false,error:'查询失败：请检查 CC Switch 中的用量脚本、网络及凭据配置'}));process.exitCode=1;});
}
