const {AsyncLocalStorage}=require('node:async_hooks');
const scope=new AsyncLocalStorage();
exports.withSignal=(signal,task)=>scope.run(signal,task);
exports.requestSignal=(ms)=>{const signal=scope.getStore();return signal?AbortSignal.any([signal,AbortSignal.timeout(ms)]):AbortSignal.timeout(ms);};
exports.isCancelled=()=>scope.getStore()?.aborted===true;
