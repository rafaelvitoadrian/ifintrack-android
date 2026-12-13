import {httpServerHandler} from 'cloudflare:node';
import {DurableObject} from 'cloudflare:workers';
import {createHash} from 'node:crypto';
import {Buffer} from 'node:buffer';
import gateway from '../server.cjs';
import ai from '../vendor/ai.js';
import ledger from './ledger.cjs';
import presentation from '../presentation.cjs';

const hash = value => createHash('sha256').update(value).digest('hex');
const hosts = env => new Set((env.AKUN_BACKEND_ALLOWLIST || '').split(',').map(value=>value.trim().replace(/\/+$/, '')).filter(Boolean));
const json = (value,status=200) => Response.json(value,{status,headers:{'Cache-Control':'no-store'}});

function config(env) {
  const cfg=ai.buildAiConfig({envFile:null,log:()=>{},env:{
    'ai.enabled':'true', 'ai.provider':'ninerouter',
    'ai.ninerouter.base-url':env.AI_ROUTER_URL,
    'ai.ninerouter.api-key':env.AI_ROUTER_KEY || '',
    'ai.ninerouter.timeout-ms':'120000',
    'ai.ninerouter.model':env.AI_MODEL || 'iFintrack',
    'ai.custom.base-url':env.AI_CUSTOM_URL || '',
    'ai.custom.api-key':env.AI_CUSTOM_KEY || '',
    'ai.custom.model':env.AI_CUSTOM_MODEL || 'iFintrack',
    'ai.custom.auth-header':env.AI_CUSTOM_AUTH_HEADER || 'Authorization',
    'ai.custom.auth-prefix':env.AI_CUSTOM_AUTH_PREFIX ?? 'Bearer ',
    'ai.ninerouter.fallback-models':'', 'ai.auto-fallback-to-custom':'false',
    'ai.vision.enabled':'false', 'ai.retry-count':'1'
  }});
  return cfg;
}

function serve(request,env,ctx) {
  const server=gateway.createServer({config:config(env),backendAllowlist:hosts(env)});
  server.on('request',(_,res)=>{
    let closed=false;
    const close=()=>{if(!closed){closed=true;server.close();}};
    res.once('finish',close);
    res.once('close',close);
  });
  return httpServerHandler(server).fetch(request,env,ctx);
}

async function readBody(request) {
  const reader=request.body?.getReader();
  if (!reader) return '';
  const chunks=[];let size=0;
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>65536){await reader.cancel();throw Object.assign(new Error('Too large'),{status:413});}chunks.push(value);}
  return Buffer.concat(chunks).toString('utf8');
}

export class ApprovalLedger extends DurableObject {
  constructor(ctx,env) {
    super(ctx,env);
    this.actions=new ledger.ActionLedger(ctx.storage.sql);
  }
  async fetch(request) {
    const raw=await readBody(request),input=JSON.parse(raw);
    const approval=input.params?._meta?.approval;
    const visible=body=>presentation.mcpResult(body,request.headers.get('x-ifintract-diagnostics')==='1');
    const claim=this.ctx.storage.transactionSync(()=>this.actions.claim(approval.requestId,hash(JSON.stringify(input.params))));
    if (claim.state === 'done') return json(visible({...claim.response.body,...(claim.response.body.jsonrpc?{id:input.id}:{})}),claim.response.status);
    if (claim.state !== 'new') return json({jsonrpc:'2.0',id:input.id,result:{isError:true,content:[{type:'text',text:claim.state==='pending'?'Status tindakan sebelumnya belum pasti. Periksa data sebelum mencoba tindakan baru.':'Permintaan tidak dapat dipakai ulang. Siapkan preview baru.'}]}});
    // A durable pending claim survives eviction before the backend write finishes.
    const response=await serve(new Request(request,{body:raw}),this.env,this.ctx);
    const result=await response.json();
    this.actions.complete(approval.requestId,{status:response.status,body:result});
    return json(visible(result),response.status);
  }
}

export default {
  async fetch(request,env,ctx) {
    try {
      if (request.method==='GET' && new URL(request.url).pathname==='/') return json({service:'iFintract AI gateway',status:'online'});
      if (new URL(request.url).pathname !== '/__akun/ai/mcp' || request.method !== 'POST') return await serve(request,env,ctx);
      const raw=await readBody(request),input=JSON.parse(raw);
      const name=input.params?.name,approval=input.params?._meta?.approval;
      if (input.method === 'tools/call' && gateway.toolMenus[name] && /^[\w-]{8,100}$/.test(approval?.requestId || '')) {
        const target=(request.headers.get('x-akun-target') || '').replace(/\/+$/, '');
        const token=(request.headers.get('authorization') || '').replace(/^Bearer\s+/i,'');
        const ranks=await gateway.permissions(target,token,hosts(env));
        gateway.requireRank(ranks,'ai chatbot',2);
        gateway.requireRank(ranks,gateway.toolMenus[name],2);
        const object=env.APPROVALS.get(env.APPROVALS.idFromName(hash(target+'\n'+token)));
        const headers=new Headers(request.headers);
        // Replace client claims so cached receipts follow the current logging permission.
        headers.set('x-ifintract-diagnostics',(ranks['api logging']||0)>=1?'1':'0');
        return await object.fetch(new Request(request,{body:raw,headers}));
      }
      return await serve(new Request(request,{body:raw}),env,ctx);
    } catch(error) {
      return json({error:error.status===401?'Sesi tidak aktif.':error.status===403?'Profil izin atau host tidak mengizinkan permintaan.':'Permintaan gateway belum dapat diselesaikan.'},error.status || 502);
    }
  }
};
