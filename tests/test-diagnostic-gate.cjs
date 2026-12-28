const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
const js=fs.readFileSync(path.join(__dirname,'../academy-v1652.js'),'utf8');
const gate=js.slice(js.indexOf('   async function academyRefresh(){'),js.indexOf('   function academyDiagnosticView(preview)'));
assert(gate.includes('academyBootVerify')&&gate.includes('academyValidQuestion'));
const question={done:false,index:3,total:21,bank_version:3,question:'Pregunta de prueba',options:['A','B','C']};
const flush=()=>new Promise(r=>setImmediate(r));
function setup(role='promoter'){
 const events=[],user={id:'test',email:'a@example.com'},state={user:{email:user.email,isGuest:false},};
 let resolveGate,retry,choose,answerNext={done:true};const main={inert:false,hidden:false,classList:{add(){}}};
 const gatePromise=()=>new Promise(resolve=>{resolveGate=resolve;events.push('rpc')});
 const ctx={state,academyEpoch:0,academyVerifiedAccess:null,document:{getElementById:()=>main},recoveryFlow:{active:false,verifiedId:null},window:{
  academyBootVerify:()=>{events.push('cover');return 8;},academyBootWait:async()=>events.push('animation'),academyBootReleaseVerification:()=>events.push('reveal')
 },academyClose:()=>{ctx.academyEpoch++;events.push('close')},academyShowMain:()=>events.push('home'),
 academyRestoreMasterOllie:()=>events.push('master'),retoAnalyticsFlush:()=>{},showToast:()=>events.push('submitted'),
 academyFetchGate:gatePromise,withTimeout:p=>p,
 supabaseClient:{auth:{getSession:async()=>({data:{session:{user}}})},rpc:async(name,args)=>{events.push('answer');assert.equal(args.p_index,3);return {data:answerNext};}},
 academyDiagnosticView:()=>{events.push('dialog');const panel={isConnected:true,remove(){this.isConnected=false;events.push('removed')}};return {panel,loading:()=>events.push('saving'),error:(err,r,logout,access)=>{assert.equal(access,true);retry=r;events.push('access-error')},question:(q,cb)=>{assert.equal(q.index,3);choose=cb;events.push('question')}}}};
 vm.createContext(ctx);vm.runInContext(gate,ctx);
 return {ctx,events,main,state,start:()=>vm.runInContext('academyRefresh()',ctx),respond:data=>resolveGate(data),choose:()=>choose(1),retry:()=>retry(),switchAccount(){ctx.academyEpoch++;state.user={email:'b@example.com'};}};
}
(async()=>{
 for(const role of ['promoter','master','supervisor']){
  const h=setup(role),run=h.start();await flush();assert.deepEqual(h.events,['close','cover','rpc']);assert.equal(h.main.hidden,true);
  h.respond({data:{role,diagnostic:role==='promoter'?{done:true}:undefined},answerRpc:'academy_diag_next_v2'});await run;
  assert(!h.events.includes('dialog')&&!h.events.includes('question'),'Completed promoter or staff never mounts question screen');
  assert(h.events.indexOf('home')<h.events.indexOf('reveal'));assert.equal(h.ctx.academyVerifiedAccess.role,role);
 }
 const h=setup(),run=h.start();await flush();h.respond({data:{role:'promoter',diagnostic:question},answerRpc:'academy_diag_next_v2'});await run;
 assert.equal(h.events.filter(x=>x==='dialog').length,1);assert(h.events.indexOf('question')<h.events.indexOf('reveal'));assert(!h.events.includes('home'));
 await h.choose();assert(h.events.includes('answer')&&h.events.includes('home'));
 const e=setup(),prior=e.start();await flush();e.respond({error:{code:'timeout'}});await prior;assert(e.events.includes('access-error'));assert(!e.events.includes('home')&&!e.events.includes('question'));
 const again=e.retry();await flush();e.respond({data:{role:'promoter',diagnostic:{done:true}}});await again;assert(e.events.includes('removed')&&e.events.includes('home'));
 const stale=setup(),pending=stale.start();await flush();stale.switchAccount();stale.respond({data:{role:'promoter',diagnostic:{done:true}}});await pending;
 assert(!stale.events.includes('home')&&!stale.events.includes('dialog'));assert.equal(stale.ctx.academyVerifiedAccess,null);
 console.log('PASS: verified completed promoters, Supervisor and Master go directly home; only pending questions render; neutral access error/retry; no stale-account access.');
})().catch(e=>{console.error(e);process.exit(1)});
