const {test}=require('node:test');
const assert=require('node:assert/strict');
const presentation=require('../presentation.cjs');
const ai=require('../vendor/ai.js');
const {createServer}=require('../server.cjs');

test('display projection hides raw JSON, metadata and internal references',()=>{
  const value={answer:'{"accountId":123}',traceId:'secret-trace',usage:{tokens:2},
    accounts:[{id:123,name:'Kas',accountNumber:'AKN01'}],stats:{partial:true,unavailableAccounts:[123]},
    actions:[{tool:'update_account',arguments:{accountId:123,name:'Kas'}}]};
  const safe=presentation.chatResult(value,false);
  assert.equal(safe.traceId,undefined);
  assert.equal(safe.accounts[0].id,undefined);
  assert.equal(safe.stats.unavailableAccounts,undefined);
  assert.equal(safe.accounts[0].name,'Kas');
  assert.equal(safe.actions[0].arguments.accountId,123,'execution contract must remain intact');
  assert.equal(safe.answer.includes('accountId'),false);
  assert.equal(presentation.safeText('ID rekening: 123').includes('123'),false);
  assert.equal(presentation.safeText('Rp25.000 untuk Makan'),'Rp25.000 untuk Makan');
  assert.equal(presentation.safeText('Ref 123e4567-e89b-12d3-a456-426614174000').includes('123e4567'),false);
  assert.equal(presentation.chatResult(value,true),value);
});

test('preview keeps safe names and approval contract without technical text duplicate',()=>{
  const output=presentation.mcpResult({result:{structuredContent:{title:'Buat transaksi',
    entries:[['Rekening','Kas'],['ID','123'],['Referensi eksternal','ref-secret']],
    fingerprint:'approval-only',arguments:{accountId:123},scope:'create:123',recordId:123},
    content:[{type:'text',text:'{"accountId":123}'}]}},false);
  assert.deepEqual(output.result.content,[]);
  assert.deepEqual(output.result.structuredContent.entries,[['Rekening','Kas']]);
  assert.equal(output.result.structuredContent.fingerprint,'approval-only');
  assert.equal(output.result.structuredContent.recordId,undefined);
});

test('server derives diagnostic access from fresh profiles, ignoring client claims',async()=>{
  const originalFetch=global.fetch,originalHandle=ai.handleChat;
  const server=createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));
  let logPermission=false;
  global.fetch=async()=>new Response(JSON.stringify([{userRoles:[{userRoleFunctions:[
    ...['AI Chatbot','AkunKeuangan','Category','Transaction'].map(name=>({function:{functionName:name},accessLevel:{accessLevelName:'Approve'}})),
    ...(logPermission?[{function:{functionName:'API Logging'},accessLevel:{accessLevelName:'View'}}]:[])
  ]}]}]));
  ai.handleChat=async(req,res,url,ctx)=>ctx.sendJson(res,200,{answer:'accountId: 123',traceId:'trace-private',allowed:presentation.diagnosticsAllowed()});
  const request=()=>originalFetch(`http://127.0.0.1:${server.address().port}/__akun/ai/chat`,{
    method:'POST',body:JSON.stringify({target:'http://127.0.0.1:9091',token:'fixture',question:'hello',diagnostics:true})}).then(r=>r.json());
  try{
    let value=await request();assert.equal(value.allowed,false);assert.equal(value.traceId,undefined);assert.equal(value.answer.includes('123'),false);
    logPermission=true;value=await request();assert.equal(value.allowed,true);assert.equal(value.traceId,'trace-private');
  }finally{global.fetch=originalFetch;ai.handleChat=originalHandle;await new Promise(r=>server.close(r));}
});
