'use strict';
function routerConfig(cfg, choice) {
  if (!choice?.baseUrl && !choice?.model) return cfg;
  let url;
  try { url = new URL(choice.baseUrl || cfg.ninerouter.baseUrl); }
  catch { throw Object.assign(new Error('URI router tidak valid.'), {status:400}); }
  const configured = [cfg.ninerouter, cfg.custom].find(provider => {
    try { return provider.apiKey && new URL(provider.baseUrl).origin === url.origin; }
    catch { return false; }
  });
  // A saved server key must never be forwarded to an unconfigured origin.
  if (!configured) throw Object.assign(new Error('Domain router ini belum memiliki key di gateway. Minta pengelola mengonfigurasinya terlebih dahulu.'), {status:400});
  if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password || url.search || url.hash)
    throw Object.assign(new Error('Gunakan URI HTTP(S) tanpa kredensial, query, atau fragment.'), {status:400});
  const model = choice.model || cfg.ninerouter.chain[0];
  if (typeof model !== 'string' || !model.trim() || model.length > 200 || /[\r\n\x00-\x1f]/.test(model))
    throw Object.assign(new Error('Model tidak valid.'), {status:400});
  return {...cfg, provider:'ninerouter', autoFallback:false, custom:{...cfg.custom,baseUrl:'',apiKey:''},
    ninerouter:{...cfg.ninerouter, baseUrl:url.href.replace(/\/+$/, ''), apiKey:configured.apiKey,
      authHeader:configured.authHeader,authPrefix:configured.authPrefix,
      path:'/chat/completions',models:[model.trim()],chain:[model.trim()]}};
}
async function fetchModels(cfg, fetcher=fetch) {
  const router=cfg.ninerouter;
  const response=await fetcher(router.baseUrl+'/models', {headers:{[router.authHeader]:[router.authPrefix?.trim(),router.apiKey].filter(Boolean).join(' ')},redirect:'manual',signal:AbortSignal.timeout(20000)});
  if (!response.ok) throw Object.assign(new Error('Daftar model belum dapat diambil dari router.'), {status:502});
  const reader=response.body.getReader(),chunks=[];let size=0;
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>1024*1024){await reader.cancel();throw new Error('Daftar model terlalu besar.');}chunks.push(value);}
  const data=JSON.parse(Buffer.concat(chunks).toString('utf8'));
  if (!Array.isArray(data.data)) throw new Error('Format daftar model tidak valid.');
  return [...new Set(data.data.map(item=>item?.id).filter(id=>typeof id==='string'&&id.trim()&&id.length<=200&&!/[\x00-\x1f]/.test(id)).map(id=>id.trim()))].sort().slice(0,1000);
}
module.exports={routerConfig,fetchModels};
