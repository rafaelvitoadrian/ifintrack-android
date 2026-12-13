'use strict';
const http = require('node:http');
const path = require('node:path');
const { Readable } = require('node:stream');
const ai = require('./vendor/ai.js');
const mcp = require('./vendor/mcp.js');
const {withSignal}=require('./request-scope.cjs');
const presentation=require('./presentation.cjs');
const {routerConfig,fetchModels}=require('./router-config.cjs');
const localConfig = () => ai.buildAiConfig({envFile:path.join(__dirname,'.secrets','ai.env'),env:process.env,log:()=>{}});
const allowed = new Set((process.env.AKUN_BACKEND_ALLOWLIST || 'https://dev-ifintrack.rafaelvito.online,http://192.168.100.210:9090,http://192.168.100.210:9091,http://127.0.0.1:9090,http://127.0.0.1:9091').split(',').map(host=>host.trim().replace(/\/+$/,'')));
const toolMenus={create_account:'akunkeuangan',update_account:'akunkeuangan',create_category:'category',update_category:'category',create_transaction:'transaction',update_transaction:'transaction'};
function json(res,status,data) {
  if(res.destroyed||res.writableEnded)return;
  res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store'});res.end(JSON.stringify(data));
}
async function body(req) {
  const chunks=[];let size=0;
  for await(const chunk of req){size+=chunk.length;if(size>65536)throw Object.assign(new Error('Too large'),{status:413});chunks.push(chunk);}
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}
async function permissions(target,token,hosts=allowed) {
  if(!hosts.has(target))throw Object.assign(new Error('Host not allowed'),{status:403});
  if(!token)throw Object.assign(new Error('Login required'),{status:401});
  const res=await fetch(target+'/api/v2/user/fetchAuthorizedPermissionProfiles',{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(15000),redirect:'manual'});
  if(res.status>=300&&res.status<400)throw Object.assign(new Error('Backend redirect rejected'),{status:502});
  if(!res.ok)throw Object.assign(new Error('Permissions unavailable'),{status:res.status});
  const data=await res.json(),profiles=Array.isArray(data)?data:data.data;
  if(!Array.isArray(profiles))throw new Error('Invalid permissions');
  const ranks={},active=r=>!r.activationStatus||String(r.activationStatus).toLowerCase()==='active';
  for(const p of profiles.filter(active))for(const r of(p.userRoles||[]).filter(active))for(const f of r.userRoleFunctions||[]){
    const name=String(f.function?.functionName||'').trim().toLowerCase();
    const rank=({view:1,initiate:2,approve:3})[String(f.accessLevel?.accessLevelName||'').toLowerCase()]||({2:1,3:2,4:3})[f.accessLevel?.identAccessLevel??f.accessLevel?.ident]||0;
    if(name)ranks[name]=Math.max(ranks[name]||0,rank);
  }return ranks;
}
function requireRank(ranks,name,level=1){if((ranks[name]||0)<level)throw Object.assign(new Error('Not permitted'),{status:403});}
function frame(res,data){if(!res.destroyed&&!res.writableEnded)res.write(JSON.stringify(data)+'\n');}
function stage(event){return({'chat.started':['request','Menyiapkan permintaan'],'context.account':['context','Membaca data rekening'],'provider.request':['provider','Menunggu respons AI'],'chat.completed':['response','Respons AI diterima']})[event];}
function createServer({config,backendAllowlist=allowed}={}){const cfg=config||localConfig();return http.createServer(async(req,res)=>{
 try{
  const url=new URL(req.url,'http://localhost');
  if(req.method==='GET'&&url.pathname==='/__akun/ai/config')return ai.handleConfig(req,res,{cfg,sendJson:(r,s,d)=>json(r,s,{enabled:d.enabled,mastraEnabled:false,active:{ready:d.active.ready,label:d.active.label,endpoint:d.active.endpoint,model:d.active.model}}),log:()=>{}});
  if(req.method!=='POST'||!['/__akun/ai/chat','/__akun/ai/chat-stream','/__akun/ai/mcp','/__akun/ai/models'].includes(url.pathname))return json(res,404,{error:'Endpoint tidak tersedia.'});
  const input=await body(req),isMcp=url.pathname.endsWith('/mcp');
  const target=String(isMcp?req.headers['x-akun-target']||'':input.target||'').replace(/\/+$/,'');
  const token=String(isMcp?(req.headers.authorization||'').replace(/^Bearer\s+/i,''):input.token||'');
  const ranks=await permissions(target,token,backendAllowlist);
  if(url.pathname==='/__akun/ai/models'){
    requireRank(ranks,'api logging');
    const selected=routerConfig(cfg,input.router);
    return json(res,200,{models:await fetchModels(selected),baseUrl:selected.ninerouter.baseUrl});
  }
  requireRank(ranks,'ai chatbot',2);
  const requestCfg=routerConfig(cfg,input.router);
  if(isMcp){
   const name=input.params?.name,proposed=name==='prepare_action'?input.params?.arguments?.tool:name;
   if(input.method==='tools/call'){
    if(proposed==='get_context'){requireRank(ranks,'akunkeuangan');requireRank(ranks,'category');}
    else if(toolMenus[proposed])requireRank(ranks,toolMenus[proposed],2);
    else throw Object.assign(new Error('Unknown tool'),{status:403});
   }
   const result=await mcp.handleHttp({method:'POST',headers:req.headers,origin:'http://'+req.headers.host,body:JSON.stringify(input),enabled:cfg.enabled});return json(res,result.status,presentation.mcpResult(result.body,(ranks['api logging']||0)>=1));
  }
  for(const menu of['akunkeuangan','category','transaction'])requireRank(ranks,menu);
  delete input.prepared;delete input.accountIds;input.toolMode=true;
  const streaming=url.pathname.endsWith('chat-stream');
  if(streaming){res.writeHead(200,{'Content-Type':'application/x-ndjson; charset=utf-8','Cache-Control':'no-store','X-Accel-Buffering':'no'});frame(res,{type:'activity',key:'access',label:'Akses terverifikasi',detail:'Profil izin sesi aktif telah diperiksa.'});}
  const proxyReq=Readable.from([Buffer.from(JSON.stringify({...input,target,token}))]);proxyReq.headers={'content-type':'application/json'};
  const heartbeat=streaming?setInterval(()=>frame(res,{type:'heartbeat'}),10000):null;
  const controller=new AbortController();
  const disconnected=()=>{if(!res.writableEnded)controller.abort();};res.on('close',disconnected);
  const diagnostics=(ranks['api logging']||0)>=1;
  try{await presentation.withDiagnostics(diagnostics,()=>withSignal(controller.signal,()=>ai.handleChat(proxyReq,res,url,{cfg:requestCfg,sendJson:(r,status,data)=>{
    data=presentation.chatResult(data,diagnostics);
    if(!streaming)return json(r,status,data);frame(r,{type:status>=400?'error':'result',status,data});r.end();
   },log:(name,details)=>{if(name==='ai.trace'&&['provider.attempt_failed','plan.invalid','plan.repair_failed'].includes(details.event))console.log(JSON.stringify({event:details.event,status:details.status,reason:details.reason,outputChars:details.outputChars,finishReason:details.finishReason}));if(!streaming||name!=='ai.trace')return;const mapped=stage(details.event);if(mapped)frame(res,{type:'activity',key:mapped[0],label:mapped[1],detail:details.detail||''});}
  })));}finally{res.off('close',disconnected);if(heartbeat)clearInterval(heartbeat);}
 }catch(error){
  if(res.headersSent){frame(res,{type:'error',status:error.status||502,data:{error:'Permintaan AI belum selesai.'}});res.end();}
  else json(res,error.status||502,{error:error.status===400?error.message:error.status===403?'Profil izin atau host tidak mengizinkan permintaan ini.':error.status===401?'Sesi tidak aktif. Silakan masuk kembali.':'Gateway belum dapat menyelesaikan permintaan.'});
 }
});}
if(require.main===module)createServer().listen(Number(process.env.AKUN_AI_PORT||3001),process.env.AKUN_AI_BIND||'0.0.0.0',()=>console.log('IFINTRACK AI gateway ready; Mastra disabled.'));
module.exports={createServer,stage,toolMenus,permissions,requireRank};
