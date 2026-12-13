const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createServer,stage}=require('../server.cjs');
const {readTransactions}=require('../vendor/ai-stream.js');
const originalFetch=global.fetch;
const backend='http://127.0.0.1:9091';
function profiles(level='Approve') {return [{activationStatus:'Active',userRoles:[{activationStatus:'Active',userRoleFunctions:['AI Chatbot','AkunKeuangan','Category','Transaction'].map(name=>({function:{functionName:name},accessLevel:{accessLevelName:level}}))}]}];}
test('stream parser handles wrapped and bare arrays and discards credentials',async()=>{
 const tx={id:1,idAkunKeuangan:2,jenis:2,nominal:50,name:'Makan',transactionDate:'2026-10-23T10:00:00',user:{password:'never-forward'},category:{id:3}};
 for(const payload of [[tx],{data:[tx]}]){
  const result=await readTransactions(new Response(JSON.stringify(payload)),2,true,30,{maxBytes:1024,maxRows:5000});
  assert.equal(result.stats.total,1);assert.equal(result.stats.expense,50);assert.equal(result.stats.partial,false);
  assert.equal(result.rows[0].user,undefined);assert.equal(JSON.stringify(result).includes('never-forward'),false);
 }
});
test('large context stops at byte budget and reports partial',async()=>{
 const tx={id:1,idAkunKeuangan:2,jenis:2,nominal:50,transactionDate:'2026-10-23T10:00:00'};
 const raw=Buffer.from(JSON.stringify({data:Array(300).fill(tx)}));
 const stream=new ReadableStream({start(c){for(let i=0;i<raw.length;i+=100)c.enqueue(raw.subarray(i,i+100));c.close();}});
 const result=await readTransactions(new Response(stream),2,true,3,{maxBytes:500,maxRows:5000});
 assert.equal(result.stats.partial,true);assert.ok(result.rows.length<=3);assert.ok(result.stats.total<300);
});
test('unknown hosts and missing credentials cannot reach backend/provider',async()=>{
 const server=createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));
 const base='http://127.0.0.1:'+server.address().port;
 try{
  const denied=await originalFetch(base+'/__akun/ai/chat',{method:'POST',body:JSON.stringify({target:'http://example.com',token:'test',question:'hello'})});assert.equal(denied.status,403);
  const unauth=await originalFetch(base+'/__akun/ai/chat',{method:'POST',body:JSON.stringify({target:backend,question:'hello'})});assert.equal(unauth.status,401);
  const deployed=await originalFetch(base+'/__akun/ai/chat',{method:'POST',body:JSON.stringify({target:'https://dev-ifintrack.rafaelvito.online',question:'hello'})});assert.equal(deployed.status,401,'Configured backend must pass the host check but still require login');
  global.fetch=async()=>new Response(JSON.stringify(profiles('View')),{headers:{'Content-Type':'application/json'}});
  const view=await originalFetch(base+'/__akun/ai/chat',{method:'POST',body:JSON.stringify({target:backend,token:'test',question:'hello'})});assert.equal(view.status,403);
 }finally{global.fetch=originalFetch;await new Promise(r=>server.close(r));}
});
test('MCP tool preview never performs a business write and rejects wrong direction',async()=>{
 const server=createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));
 const base='http://127.0.0.1:'+server.address().port;let writes=0;
 global.fetch=async(url,opts={})=>{
  if(opts.method&&opts.method!=='GET')writes++;
  const p=new URL(url).pathname;
  const value=p.endsWith('fetchAuthorizedPermissionProfiles')?profiles():p==='/api/v1/akunkeuangan'?[{id:2,name:'Kas'}]:[{id:3,category_name:'Makan',category_type:2}];
  return new Response(JSON.stringify(value),{headers:{'Content-Type':'application/json'}});
 };
 try{
  const response=await originalFetch(base+'/__akun/ai/mcp',{method:'POST',headers:{'Authorization':'Bearer test','x-akun-target':backend,'MCP-Protocol-Version':'2025-11-25'},body:JSON.stringify({jsonrpc:'2.0',id:1,method:'tools/call',params:{name:'prepare_action',arguments:{tool:'create_transaction',arguments:{accountId:2,name:'Gaji',amount:100,type:1,date:'2026-10-23T10:00:00',categoryId:3}}}})});
  const result=await response.json();assert.ok(result.error||result.result?.isError);assert.equal(writes,0);
  const previewResponse=await originalFetch(base+'/__akun/ai/mcp',{method:'POST',headers:{'Authorization':'Bearer test','x-akun-target':backend,'MCP-Protocol-Version':'2025-11-25'},body:JSON.stringify({jsonrpc:'2.0',id:2,method:'tools/call',params:{name:'prepare_action',arguments:{tool:'create_account',arguments:{name:'Kas Uji',accountType:1}}}})});
  const previewResult=await previewResponse.json();assert.ok(previewResult.result?.structuredContent?.fingerprint);assert.equal(writes,0);
 }finally{global.fetch=originalFetch;await new Promise(r=>server.close(r));}
});
test('stages expose observable operations only',()=>{
 assert.deepEqual(stage('context.account'),['context','Membaca data rekening']);
 assert.equal(stage('reasoning'),undefined);
});

test('model discovery verifies API Logging before contacting provider',async()=>{
 const server=createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));
 let grant=false,providerCalls=0;
 global.fetch=async(url)=>{
  if(new URL(url).pathname.endsWith('fetchAuthorizedPermissionProfiles'))
   return new Response(JSON.stringify([{userRoles:[{userRoleFunctions:grant?[{function:{functionName:'API Logging'},accessLevel:{accessLevelName:'View'}}]:[]}]}]));
  providerCalls++;return new Response(JSON.stringify({data:[{id:'iFintrack'}]}));
 };
 const call=token=>originalFetch(`http://127.0.0.1:${server.address().port}/__akun/ai/models`,{method:'POST',body:JSON.stringify({target:backend,token})});
 try{
  assert.equal((await call('')).status,401);
  assert.equal((await call('fixture')).status,403);
  assert.equal(providerCalls,0);
  grant=true;const response=await call('fixture');assert.equal(response.status,200);
  assert.deepEqual((await response.json()).models,['iFintrack']);assert.equal(providerCalls,1);
 }finally{global.fetch=originalFetch;await new Promise(r=>server.close(r));}
});

test('public readiness exposes no filesystem path or provider configuration',async()=>{
 const server=createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
  const res=await originalFetch(`http://127.0.0.1:${server.address().port}/__akun/ai/config`);
  const value=await res.json();
  assert.equal(res.status,200);
  assert.deepEqual(Object.keys(value).sort(),['active','enabled','mastraEnabled']);
  assert.deepEqual(Object.keys(value.active).sort(),['endpoint','label','model','ready']);
  assert.equal(value.mastraEnabled,false);
 }finally{await new Promise(r=>server.close(r));}
});
