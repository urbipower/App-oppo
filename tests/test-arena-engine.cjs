// Repeatable synthetic test. Optional argument: anonymized practice-bank metadata
// (NDJSON arrays of IDs, category, tier and statement hashes; no answers or players).
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const source=fs.readFileSync('academy-v1652.js','utf8');
const slice=(a,b)=>source.slice(source.indexOf(a),source.indexOf(b,source.indexOf(a)));
let uid='synthetic-A',epoch=1,offline=false,fail=false,delay=null,calls=[],local=new Map(),remote=new Map(),now=0;
const context={console,Math,Map,Set,navigator:{get onLine(){return !offline;}},safeStorage:{getItem:k=>local.get(k)||null,setItem:(k,v)=>local.set(k,String(v))},academyMasterTrialActive:()=>false,academyArenaUser:()=>uid,academyArenaKey:()=>epoch+':'+uid,academyArenaFlush:async()=>{},withTimeout:p=>p,setTimeout:()=>++now,clearTimeout(){},academyPathRpc:async(name,args)=>{
 assert.equal(name,'academy_arena_practice_sync_v1');assert.equal(args.p_owner,uid);assert.ok(args.p_seen.length<=100);calls.push({uid,args});
 if(delay){const hold=delay;delay=null;await hold;}
 if(fail)throw Error('Mock network error');
 const seen=remote.get(args.p_owner)||[];for(const id of args.p_seen){const index=seen.indexOf(id);if(index>=0)seen.splice(index,1);seen.push(id);}remote.set(args.p_owner,seen);
 return {ok:true,ids:args.p_context?seen.slice():[],focus:args.p_context?['Venta','ColorOS']:[]};
}};
vm.createContext(context);
vm.runInContext(slice('const ARENA_MAPS=','function arenaMapViewport(')+slice('function arenaPracticeQuestionKey(','async function academyArenaLoadBank()')+slice('class AcademyArenaGame {','\nlet academyArenaCap=')+'\nthis.Game=AcademyArenaGame;this.maps=ARENA_MAPS;this.family=arenaPracticeFamily;this.textKey=arenaPracticeTextKey;',context);
const run=x=>vm.runInContext(x,context),{Game,maps,family,textKey}=context,topics=['Venta','Equipos','Tecnología','ColorOS','Competencia'];
function rand(seed){return ()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;};}
const make=(tier,id,q,cat=topics[0])=>({id:'gen:practice:'+tier+':'+id,tier,q,category:cat,opts:['A','B','C','D'],answer:0});
const tiny=[make(1,'single:foo:1','¿Pregunta uno?'),make(1,'single:foo:2','  ¿Pregunta  uno? '),make(1,'single:bar:1','¿Pregunta dos?','ColorOS'),make(1,'single:baz:1','¿Pregunta tres?','Tecnología')];
const map={id:'synthetic',regions:[{base:'player',questions:1},{base:'ai',questions:1}]};
async function syncTests(){
 const g=new Game(map,tiny,'estratega',rand(1),'classic',[],null,['Venta']);const q=[g.question(0),g.question(0),g.question(0)];
 assert.equal(new Set(q.map(x=>textKey(x.q))).size,3);assert.equal(textKey(g.question(0).q),textKey(q[0].q)); // oldest, only after exhausting unique text
 context.tiny=tiny;
 local.set('academy-arena-recent-v2:'+uid,JSON.stringify([run('arenaPracticeQuestionKey(tiny[0].q)')]));
 const first=await run('arenaPracticePrepare(tiny)');assert.ok(first.recent.includes(tiny[0].id));assert.ok(remote.get(uid).includes(tiny[0].id));
 run('arenaPracticeRemember(tiny[2].id)');offline=true;assert.equal(await run('arenaPracticeSync(false)'),false);assert.equal(run('arenaPracticeState().pending.size'),1);
 offline=false;fail=true;assert.equal(await run('arenaPracticeSync(false)'),false);assert.equal(run('arenaPracticeState().pending.size'),1);
 fail=false;assert.equal(await run('arenaPracticeSync(false)'),true);assert.equal(run('arenaPracticeState().pending.size'),0);
 // Simulate a new device: no history or storage left on this browser.
 local=new Map();run('arenaPracticeMemory.clear()');epoch++;const restored=await run('arenaPracticePrepare(tiny)');
 assert.deepEqual(Array.from(restored.recent),[tiny[0].id,tiny[2].id]);assert.deepEqual(Array.from(restored.focus),['Venta','ColorOS']);
 uid='synthetic-B';epoch++;const other=await run('arenaPracticePrepare(tiny)');assert.equal(other.recent.length,0);
 // A slow RPC from account B must not update the state of account C.
 let release;delay=new Promise(r=>release=r);run('arenaPracticeRemember(tiny[1].id)');const delayed=run('arenaPracticeSync(true)');uid='synthetic-C';epoch++;release();assert.equal(await delayed,false);
 assert.equal(run('arenaPracticeState().history.length'),0);assert.equal(run("arenaPracticeMemory.get('synthetic-B').pending.size"),1);
 // Last-seen sync is deduplicated by owner/id; nothing about scores is uploaded.
 uid='synthetic-A';epoch++;assert.ok((await run('arenaPracticePrepare(tiny)')).recent.includes(tiny[2].id));
 assert.ok(calls.every(c=>Object.keys(c.args).sort().join(',')==='p_context,p_owner,p_seen'));
 const large=Array.from({length:180},(_,i)=>make(2,'applied:test-'+i,'Test '+i));
 context.large=large;run('large.forEach(q=>arenaPracticeRemember(q.id))');
 await run('arenaPracticeSync(false)');assert.equal(run('arenaPracticeState().pending.size'),80);
 await run('arenaPracticeSync(false)');assert.equal(run('arenaPracticeState().pending.size'),0);
 assert.equal(remote.get(uid).length,182);
 console.log('PASS: normalized dedup, exhaustion/LRU, legacy migration, offline outbox, device restoration, account isolation, stale session rejection and bounded batches.');
}
// Synthetic bank mirrors the production variant topology, used for reproducible CI.
// The optional input enables the same test using the actual bank's non-sensitive hashes.
function fixture(){
 const a=[];
 for(let t=1;t<=4;t++){
  if(t<=2){for(let i=0;i<35;i++)for(let j=1;j<=3;j++)a.push(make(t,'single:seed-'+i+':'+j,'single-'+t+'-'+i+'-'+j,topics[i%5]));}
  else{for(let i=0;i<145;i++)for(let j=1;j<=3;j++)a.push(make(t,'pair:seed-'+i+':partner-'+i+':'+j,'pair-'+t+'-'+i,topics[i%5]));}
  for(let i=0;i<(t<=2?8:28);i++)a.push(make(t,t<=2?'catalog:model-'+i+':battery':'catalogpair:model-'+i+':partner-'+i,'catalog-'+t+'-'+i,'Equipos'));
  for(let i=0;i<5;i++)for(let j=1;j<=24;j++)a.push(make(t,'calc:type-'+i+':'+j,'calc-'+t+'-'+i+'-'+j,topics[i]));
  for(let i=0;i<15;i++)a.push(make(t,'applied:scenario-'+t+'-'+i,'applied-'+t+'-'+i,topics[i%5]));
 }
 return a;
}
const bank=process.argv[2]?fs.readFileSync(process.argv[2],'utf8').trim().split('\n').flatMap(JSON.parse):fixture();
assert.equal(bank.length,1692);assert.equal(new Set(bank.map(q=>q.q)).size,1112);
const oldBank=bank.filter(q=>!q.id.includes(':applied:')),oldTiers=new Map([1,2,3,4].map(t=>[t,oldBank.filter(q=>q.tier===t)]));
function oldQuestion(tier,rng,used,recent,reset){
 const all=oldTiers.get(tier);let pool=all.filter(q=>!used.has(q.q));if(!pool.length){all.forEach(q=>used.delete(q.q));pool=all;}
 const fresh=pool.filter(q=>!recent.has(q.q));if(fresh.length)pool=fresh;else{const order=new Map([...recent].map((k,i)=>[k,i]));const oldest=Math.min(...pool.map(q=>order.get(q.q)));pool=pool.filter(q=>order.get(q.q)===oldest);}
 const q=pool[Math.floor(rng()*pool.length)];used.add(q.q);recent.delete(q.q);recent.add(q.q);for(let k=3;k>0;k--)rng();return q;
}
function simulate(mode){
 const out={users:300,matches:0,draws:0,exactPrevious:0,exactWithin:0,similarPrevious:0,usersWithExact:0,focusDraws:0,correct:0};
 for(let u=0;u<300;u++){
  let seen=new Set(),history=[],ever=new Set(),prevFamilies=new Set(),anyExact=false;
  const rng=rand(40591+u*9157),workload=rand(91202+u*4151),weak=[topics[u%5],topics[(u+2)%5]],skill=[.48,.63,.79][Math.floor(u/5)%3];
  for(let m=0;m<3;m++){
   const map=maps[(u+m)%maps.length],past=new Set(ever),cur=new Set(),families=new Set(),used=new Set();
   if(mode==='old-lost')seen=new Set();
   const game=mode==='new'?new Game(map,bank,['aprendiz','estratega','maestro'][u%3],rng,map.mode==='territory'?'territory':'flag',history.slice(),id=>{history=history.filter(x=>x!==id);history.push(id);},weak):null;
   const n=18+Math.floor(workload()*26);
   for(let k=0;k<n;k++){
    const i=Math.floor(workload()*map.regions.length);
    const q=game?game.question(i):oldQuestion(map.regions[i].questions,rng,used,seen);
    const key=q.q,fam=family(q.id);
    if(cur.has(key))out.exactWithin++;if(past.has(key)){out.exactPrevious++;anyExact=true;}if(prevFamilies.has(fam))out.similarPrevious++;
    if(weak.includes(q.category))out.focusDraws++;
    if(workload()<Math.max(.05,Math.min(.98,skill+(q.category===weak[0]?-.25:.1))))out.correct++;
    cur.add(key);ever.add(key);families.add(fam);out.draws++;
   }
   prevFamilies=families;out.matches++;
  }
  if(anyExact)out.usersWithExact++;
 }
 return out;
}
(async()=>{
 await syncTests();
 const original=simulate('old-kept'),originalLost=simulate('old-lost'),updated=simulate('new');
 assert.equal(updated.draws,27183);assert.equal(updated.exactPrevious,0);assert.equal(updated.exactWithin,0);
 assert.ok(updated.similarPrevious<original.similarPrevious*.8);assert.ok(updated.focusDraws>original.focusDraws);
 console.log(JSON.stringify({bank:process.argv[2]?'production ID/hash metadata':'synthetic topology',entries:bank.length,unique:new Set(bank.map(q=>q.q)).size,original,originalLost,updated},null,2));
 console.log('PASS: 300 profiles x 3 practice matches each, matching simulated workload, fresh question priority and targeted practice.');
})().catch(e=>{console.error(e);process.exitCode=1;});
