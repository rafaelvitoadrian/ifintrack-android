const {test}=require('node:test');
const assert=require('node:assert/strict');
const {DatabaseSync}=require('node:sqlite');
const {ActionLedger}=require('../ledger.cjs');
function database(){
 const db=new DatabaseSync(':memory:');
 return {exec(query,...values){const rows=db.prepare(query).all(...values);return {toArray:()=>rows};}};
}
test('a pending claim survives object reconstruction without repeating the write',()=>{
 const sql=database(),first=new ActionLedger(sql);
 assert.equal(first.claim('request-a','signature').state,'new');
 const restarted=new ActionLedger(sql);
 assert.equal(restarted.claim('request-a','signature').state,'pending');
 assert.equal(restarted.claim('request-a','different').state,'conflict');
 restarted.complete('request-a',{status:200,body:{jsonrpc:'2.0',result:{ok:true}}});
 assert.deepEqual(new ActionLedger(sql).claim('request-a','signature').response,{status:200,body:{jsonrpc:'2.0',result:{ok:true}}});
});
test('durable claims are bounded and old records are pruned after approval expiry',()=>{
 const store=new ActionLedger(database());
 for(let i=0;i<500;i++)assert.equal(store.claim(String(i),'signature',1000).state,'new');
 assert.equal(store.claim('overflow','signature',1000).state,'full');
 assert.equal(store.claim('new-day','signature',86401001).state,'new');
});
