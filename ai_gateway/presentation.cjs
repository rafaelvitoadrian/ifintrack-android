'use strict';
const {AsyncLocalStorage}=require('node:async_hooks');
const access=new AsyncLocalStorage();
exports.withDiagnostics=(allowed,task)=>access.run(allowed===true,task);
exports.diagnosticsAllowed=()=>access.getStore()===true;
const internal=/\b(?:accountId|categoryId|transactionId|recordId|traceId|identRevision|identMaster|identEntity|internalreference|externalreference|fingerprint|sessionToken|lifecycleEntity|ID|ident)\b/i;
const uuid=/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/ig;
exports.safeText=(value)=>{
  const text=String(value??'');
  if(/```|\{\s*"|^\s*[\[{][\s\S]*[\]}]\s*$/i.test(text)||internal.test(text))
    return 'Rincian teknis disembunyikan. Tanyakan nama rekening, kategori, atau ringkasan transaksi.';
  return text.replace(uuid,'[referensi disembunyikan]');
};
exports.chatResult=(data,allowed)=>{
  if(allowed)return data;
  const {traceId,usage,provider,ms,accounts,...visible}=data;
  return {...visible,
    ...(typeof data.answer==='string'?{answer:exports.safeText(data.answer)}:{}),
    ...(accounts?{accounts:accounts.map(({id,...account})=>account)}:{}),
    ...(data.stats?{stats:{...data.stats,unavailableAccounts:undefined}}:{}),
  };
};
exports.mcpResult=(body,allowed)=>{
  if(allowed)return body;
  const result=body?.result;
  if(!result)return body?.error?{...body,error:{...body.error,message:'Permintaan belum dapat diselesaikan.'}}:body;
  if(result.isError)return {...body,result:{isError:true,content:[{type:'text',text:'Tindakan belum terkonfirmasi. Periksa data sebelum mencoba kembali.'}]}};
  if(!result.structuredContent)return body;
  const {recordId,scope,previous,...value}=result.structuredContent;
  const clean={...value,
    ...(value.message?{message:exports.safeText(value.message)}:{}),
    ...(value.title?{title:exports.safeText(value.title)}:{}),
    ...(value.scopeLabel?{scopeLabel:exports.safeText(value.scopeLabel)}:{}),
    ...(value.entries?{entries:value.entries.filter(([key])=>!internal.test(key)&&!/\bID\b|referensi/i.test(key)).map(([key,text])=>[key,exports.safeText(text)])}:{}),
  };
  // arguments/fingerprint stay in structuredContent as the execution contract;
  // never duplicate these internal values as a visible text content block.
  return {...body,result:{...result,content:[],structuredContent:clean}};
};
