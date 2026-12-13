const {test}=require('node:test');
const assert=require('node:assert/strict');
const {routerConfig,fetchModels}=require('../router-config.cjs');
const base={provider:'ninerouter',custom:{},ninerouter:{baseUrl:'https://router.example/v1',apiKey:'fixture-key',authHeader:'Authorization',authPrefix:'Bearer ',chain:['old'],models:['old']}};
test('router choices are isolated and cannot forward the key to another origin',()=>{
 const choice=routerConfig(base,{baseUrl:'https://router.example/other/v1/',model:'new'});
 assert.equal(choice.ninerouter.baseUrl,'https://router.example/other/v1');
 assert.deepEqual(choice.ninerouter.chain,['new']);
 assert.deepEqual(base.ninerouter.chain,['old']);
 for(const uri of ['https://attacker.example/v1','http://router.example/v1','https://user:pass@router.example/v1','https://router.example/v1?key=x'])
  assert.throws(()=>routerConfig(base,{baseUrl:uri}),error=>error.status===400);
});
test('model discovery normalizes IDs and sends the server key only as authorization',async()=>{
 const ids=await fetchModels(base,async(url,options)=>{
  assert.equal(url,'https://router.example/v1/models');
  assert.equal(options.headers.Authorization,'Bearer fixture-key');
  assert.equal(options.redirect,'manual');
  return new Response(JSON.stringify({data:[{id:'z'},{id:'iFintrack'},{id:'z'},{id:'bad\nvalue'},{id:null}]}));
 });
 assert.deepEqual(ids,['iFintrack','z']);
 await assert.rejects(()=>fetchModels(base,async()=>new Response('',{status:401})),error=>error.status===502);
 await assert.rejects(()=>fetchModels(base,async()=>new Response('',{status:302,headers:{location:'https://elsewhere.example'}})),error=>error.status===502);
});
