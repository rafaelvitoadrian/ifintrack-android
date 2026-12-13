const {test}=require('node:test');
const assert=require('node:assert/strict');
const {extractAnswer}=require('../vendor/ai.js');

test('private reasoning never becomes a visible chatbot answer',()=>{
  assert.equal(extractAnswer({choices:[{message:{content:null,reasoning_content:'private fixture',reasoning:'private fixture'}}]}),null);
  assert.equal(extractAnswer({choices:[{message:{content:'Jawaban akhir',reasoning_content:'private fixture'}}]}),'Jawaban akhir');
});

test('content parts retain only final text',()=>{
  assert.equal(extractAnswer({choices:[{message:{content:[
    {type:'reasoning',text:'private fixture'},
    {type:'text',text:'Ringkasan'},
    {type:'output_text',text:'keuangan'}
  ]}}]}),'Ringkasan\nkeuangan');
  assert.equal(extractAnswer({choices:[{message:{content:[{type:'reasoning',text:'private fixture'}]}}]}),null);
});
