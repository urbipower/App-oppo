const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
class El{
 constructor(tag='div'){this.tagName=tag;this.children=[];this.style={setProperty(){}};this.dataset={};this.attributes={};this.className='';this.classList={add:(c)=>this.className+=' '+c,remove:()=>{},contains:c=>this.className.split(' ').includes(c),toggle:()=>{}};this.hidden=false;this.disabled=false;this.connected=true;this.value='';this.textContent='';}
 append(...xs){for(const x of xs){if(x&&typeof x==='object'){x.parent=this;x.connected=true;}this.children.push(x)}}
 replaceChildren(...xs){for(const x of this.children)if(x&&typeof x==='object')x.connected=false;this.children=[];this.append(...xs)}
 setAttribute(k,v){this.attributes[k]=v} removeAttribute(k){delete this.attributes[k]} addEventListener(){} removeEventListener(){} focus(){}
 remove(){this.connected=false;if(this.parent)this.parent.children=this.parent.children.filter(x=>x!==this)}
 get isConnected(){return this.connected&&(!this.parent||this.parent.isConnected)}
 getBoundingClientRect(){return {width:0,height:0,left:0,top:0}}
 querySelectorAll(sel){return this.children.flatMap(x=>x instanceof El?[...(x.matches(sel)?[x]:[]),...x.querySelectorAll(sel)]:[])}
 matches(sel){return sel==='button'?this.tagName==='button':sel.startsWith('.')?this.className.split(' ').includes(sel.slice(1)):sel.startsWith('#')?this.id===sel.slice(1):sel.startsWith('[data-online-tab=')?this.dataset.onlineTab==='inbox':false}
 querySelector(sel){return this.querySelectorAll(sel)[0]||null}
}
const body=new El('body'),doc={body,documentElement:new El('html'),hidden:false,createElement:t=>new El(t),createTextNode:s=>s,getElementById:id=>body.querySelector('#'+id),querySelector:s=>body.querySelector(s),querySelectorAll:s=>body.querySelectorAll(s),addEventListener(){},removeEventListener(){}};
let room,rows=[],calls=[],target,matchmakingTest=false,matchmakingRace=false,store=new Map();const stash={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v),removeItem:k=>store.delete(k)};
const supabase={createClient(){return {auth:{onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),getSession:async()=>({data:{session:null}}),getUser:async()=>({data:{user:null}})},rpc:async(name,{p_action:a,p_args:args}={})=>{
 calls.push({name,a,args});
 if(name==='academy_arena_online_access')return {data:true,error:null};
 if(name==='academy_op_rank')return {data:{kind:'op',period:'all',rows:[
  {id:'r1',name:'Líder',own:false,points:1500,position:1,ollie:'rana',detail_allowed:false},
  {id:'mock',name:'Mi cuenta',own:true,points:1013,position:2,ollie:'alas',detail_allowed:true,op:{base:383,verified:630,journey:500,arena_human:100,arena_bot:30,other:0}},
  {id:'r2',name:'Rival',own:false,points:900,position:3,ollie:'llamas',detail_allowed:false}
 ]},error:null};
 if(name==='academy_arena_rank')return {data:{period:'all',rows:[{id:'mock',name:'Mi cuenta',own:true,points:650,position:1,coverage:3,detail_allowed:true}]},error:null};
 if(name==='academy_reward_summary')return {data:{total:500,journey:500,arena_bot:0,arena_human:0,award:0},error:null};
 if(name==='academy_arena_challenge_api'){
  if(a==='directory')return {data:[
   {id:'rival',name:'Rival Águila',online:false,role:'promoter',ollie:'rana'},
   {id:'supervisor',name:'Rival Dos',online:true,role:'supervisor',ollie:'gamer'},
   {id:'fallback',name:'Sin Avatar',online:false,role:'promoter',ollie:'https://invalid.example/bad.png'},
   {id:'master',name:'Oculto Máster',online:true,role:'master',ollie:'clasico'},
   {id:'mock',name:'Mi cuenta',online:true,role:'promoter',ollie:'clasico'},
   {id:'rival',name:'Duplicado',online:true,role:'promoter',ollie:'clasico'}
  ],error:null};
  if(a==='wallet')return {data:{available:735,reserved:0},error:null};
  if(a==='send'&&args.stake_op>0)return {data:{status:'pending',stake_op:args.stake_op},error:null};
  if(a==='send')return {data:{async:true,room},error:null};
  if(a==='inbox')return {data:rows,error:null};
 }
 if(name==='academy_arena_online_api'){
  if(matchmakingTest&&a==='matchmake')return {data:{status:'waiting',id:'queue'},error:null};
  if(matchmakingTest&&a==='cancel_matchmaking')return {data:matchmakingRace?{status:'playing',id:'human-match'}:{status:'cancelled'},error:null};
  if(a==='list')return {data:{rooms:[{...room,mine:true,awaiting_you:room.turn===0,p1:'Yo',p2:'Rival'}]},error:null};
  if(a==='target')room.attempt={i:args.target,need:1,done:0,q:{category:'Venta',q:'Pregunta de territorio',opts:['A','B','C','D'],token:'t'+calls.length}};
  if(a==='answer'&&room.attempt){const i=room.attempt.i,ok=args.choice===0;room.attempt=null;room.stats={total:room.stats.total+1,correct:room.stats.correct+Number(ok)};if(ok){room.owners[i]=0;room.message='¡Conquistaste el territorio! Respuesta correcta: conservas el turno.';}else{room.turn=1;room.turn_serial++;room.message='Incorrecto. Turno del rival.';}}
  if(a==='open_question'){room.duel={...room.duel,phase:'question',start:Date.now(),deadline:Date.now()+15000,q:{category:'ColorOS',q:'Pregunta de disputa',opts:['A','B','C','D'],token:'t2'}};}
  return {data:JSON.parse(JSON.stringify({...room,now:Date.now()})),error:null};
 }
 return {data:[],error:null};
 },from(){const q={select(){return q},eq(){return q},in(){return q},then(a,b){return Promise.resolve({data:[],error:null}).then(a,b)}};return q}}}};
const ctx={document:doc,navigator:{onLine:true,vibrate(){}},location:{href:'https://urbipower.github.io/App-oppo/'},history:{replaceState(){},pushState(){}},localStorage:stash,sessionStorage:stash,URL,URLSearchParams,Date,Math,console,performance,crypto:require('node:crypto').webcrypto,screen:{width:390,height:844},setInterval:()=>100,clearInterval(){},setTimeout,clearTimeout,requestAnimationFrame:()=>100,cancelAnimationFrame(){},addEventListener(){},matchMedia:()=>({matches:false,addEventListener(){}}),academyBootReady(){},supabase,confirm:()=>true};ctx.window=ctx;vm.createContext(ctx);const run=x=>vm.runInContext(x,ctx);
run(fs.readFileSync('academy-v1652.js','utf8'));
const flush=()=>new Promise(r=>setTimeout(r,10));
function flatten(e=body){return [e,...e.children.flatMap(x=>x instanceof El?flatten(x):[])]}
function btn(t){return flatten().find(e=>e.tagName==='button'&&e.textContent===t&&e.isConnected)}
function has(t){return flatten().some(e=>e.isConnected&&e.textContent.includes(t))}
(async()=>{
 run("state.user=defaultUserData({name:'Test',store:'Demo',email:'test@example.invalid',starterOllie:'rana'});academyEpoch=7;academyVerifiedAccess={id:'mock',email:state.user.email,epoch:7,role:'promoter'};arenaOnlineCap=arenaOnlineKey();academyArenaOverlay=arenaEl('section',null,document.body);");
 const m=run("ARENA_MAPS.find(x=>x.mode==='territory')");const own=m.regions.map(r=>r.base==='player'?0:r.base==='ai'?1:-1);target=m.regions.findIndex((r,i)=>own[i]===-1&&r.neighbors.some(j=>own[j]===0));
 room={id:'test',map:m.id,mode:'territory',tactics:true,tactic_scores:[400,1000],tactic_bonus:[0,0],stake_op:0,async:true,status:'playing',side:0,mine:'Yo',opponent:'Rival',owners:own,stats:{total:0,correct:0},area:5,winner:null,duel:null,attempt:null,turn:0,turn_count:0,turn_serial:1,turn_deadline:Date.now()+172800000,now:Date.now()};
 run("arenaChallengeComposer('territory')");await flush();const send=btn('Enviar reto');assert.ok(send.disabled);const trigger=flatten().find(e=>e.className==='ara-rival-trigger'&&e.isConnected);assert.equal(trigger.attributes['aria-expanded'],'false');trigger.onclick();assert.equal(trigger.attributes['aria-expanded'],'true');const options=()=>flatten().filter(e=>e.className==='ara-rival-option'&&e.isConnected);assert.equal(options().length,3);assert.ok(has('Rival Águila'));assert.ok(has('En línea'));assert.ok(has('Desconectado'));assert.ok(!has('Oculto Máster'));assert.ok(!has('Mi cuenta'));assert.ok(!has('Duplicado'));
 const avatar=flatten().find(e=>e.tagName==='img'&&e.src?.endsWith('ollie-rana.webp'));assert.ok(avatar);assert.ok(flatten().find(e=>e.tagName==='img'&&e.src?.endsWith('ollie-gamer.webp')));assert.ok(!flatten().find(e=>e.tagName==='img'&&e.src?.includes('invalid.example')));assert.ok(has('SA'));
 const search=flatten().find(e=>e.attributes['aria-label']==='Buscar participante por nombre');search.value='aguila';search.oninput();assert.equal(options().length,1);assert.ok(has('Rival Águila'));options()[0].onclick();assert.equal(trigger.attributes['aria-expanded'],'false');assert.equal(trigger.attributes['aria-label'],'Cambiar rival: Rival Águila');assert.equal(send.disabled,false);assert.equal(calls.filter(c=>c.a==='send').length,0);
 trigger.onclick();search.value='sin coincidencias';search.oninput();assert.equal(options().length,0);assert.ok(has('No se encontraron participantes'));search.value='rival';search.oninput();assert.equal(options().length,2);assert.ok(options().some(e=>e.attributes['aria-pressed']==='true'));options().find(e=>e.attributes['aria-pressed']==='true').onclick();
 const op=flatten().find(e=>e.attributes['aria-label']==='Cantidad de OP por participante'&&e.isConnected);assert.ok(op);btn('500 OP').onclick();assert.equal(op.value,'500');assert(has('premio total 1,000 OP'));op.value='736';op.oninput();assert(send.disabled);op.value='12.5';op.oninput();assert(send.disabled);op.value='347';op.oninput();assert(!send.disabled);assert(has('694 OP'));btn('Gratis').onclick();assert(!send.disabled);
 await send.onclick();await flush();const sent=calls.find(c=>c.a==='send');assert.equal(sent.args.recipient,'rival');assert.equal(sent.args.mode,'territory');assert.equal(sent.args.client_async,true);assert.equal(sent.args.stake_op,0);assert.ok(has('Es tu turno'));assert.ok(has('48 horas'));
 const sel=flatten().find(e=>e.attributes['aria-label']==='Elegir territorio');sel.value=String(target);sel.onchange();btn('Conquistar').onclick();await flush();assert(has('Pregunta de territorio'));assert(has('Marcador de conquista'));const risk=flatten().find(e=>e.attributes['aria-label']==='OP extra para esta pregunta'&&e.isConnected);assert.ok(risk);assert.equal(risk.value,'0');risk.value='600';risk.oninput();assert(has('600 OP en esta pregunta'));btn('A').onclick();await flush();assert.equal(calls.filter(c=>c.a==='answer').at(-1).args.question_op,600);assert(has('Es tu turno'));assert(has('conservas el turno'));assert(btn('Conquistar'));const nextTarget=m.regions.findIndex((r,i)=>room.owners[i]===-1&&r.neighbors.some(j=>room.owners[j]===0));assert.ok(nextTarget>=0);const selectNext=flatten().find(e=>e.attributes['aria-label']==='Elegir territorio'&&e.isConnected);selectNext.value=String(nextTarget);selectNext.onchange();btn('Conquistar').onclick();await flush();const risk2=flatten().find(e=>e.attributes['aria-label']==='OP extra para esta pregunta'&&e.isConnected);assert.equal(risk2.value,'0');btn('B').onclick();await flush();assert.equal(calls.filter(c=>c.a==='answer').at(-1).args.question_op,0);assert(has('Turno de Rival'));assert(!btn('Conquistar'));btn('Volver a mis partidas').onclick();await flush();assert(has('Turno del rival'));
 room.turn=0;room.duel={i:target,attacker:1,defender:0,round:1,need:1,score:[0,0],phase:'await_open',submitted:false,streak:true};ctx.demo=room;run("arenaOnlineOpenRoom(demo.id,demo)");assert(btn('Responder más tarde'));assert(has('Meta: 1 aciertos'));assert(has('Un fallo o el tiempo agotado pasa el turno'));assert(!has('Pregunta de disputa'));btn('Responder').onclick();await flush();assert(has('Pregunta de disputa'));
 run("academyArenaClose();arenaChallengeStop();arenaChallengePollKey=arenaOnlineKey()");rows=[{id:'challenge',async:true,direction:'received',status:'accepted',room_status:'playing',awaiting_you:true,turn_serial:3,turn_deadline:room.turn_deadline,name:'Rival',map:room.map,mode:room.mode,created_at:new Date().toISOString(),room_id:room.id}];await run("arenaChallengePoll(true)");assert(has('Turno pendiente contra Rival'));assert(run("arenaChallengeAlerts(arenaChallengeRows).length")===1);assert.notEqual(run("arenaChallengeSignature(arenaChallengeRows[0])"),run("arenaChallengeSignature({...arenaChallengeRows[0],turn_serial:4})"));
 run("academyArenaOverlay=arenaEl('section',null,document.body)");room.async=false;room.duel=null;room.ends_at=Date.now()+600000;ctx.demo=room;run("arenaOnlineOpenRoom(demo.id,demo)");assert(!has('CONQUISTA POR TURNOS'));assert(btn('Abandonar partida'));// Reward XP is displayed once without ever inflating the legacy synced XP field.
 const base=run('state.user.xp');await run('academyRefreshRewards()');await run('academyRefreshRewards()');
 assert.equal(run('academyTotalXp(state.user)'),base+500);assert.equal(run('state.user.xp'),base);
 // Paid challenge: custom amount persists; no immediate room or unilateral start.
 run("arenaChallengeComposer('territory')");await flush();flatten().find(e=>e.className==='ara-rival-trigger'&&e.isConnected).onclick();flatten().find(e=>e.className==='ara-rival-option'&&e.isConnected).onclick();const op2=flatten().find(e=>e.attributes['aria-label']==='Cantidad de OP por participante'&&e.isConnected);op2.value='347';op2.oninput();await btn('Enviar reto').onclick();await flush();assert.equal(calls.filter(c=>c.a==='send').at(-1).args.stake_op,347);assert.equal(calls.filter(c=>c.a==='send').at(-1).args.client_op,true);
 // Exercise the actual matchmaking poll using a deterministic clock and timer.
 let tick,clock=1000;ctx.Date=class extends Date{static now(){return clock;}};
 ctx.setInterval=fn=>{tick=fn;return 7;};
 matchmakingTest=true;run("academyArenaCap=academyArenaKey();arenaSetup=(mode,bots)=>{globalThis.testBotMode=mode;globalThis.testBotProfiles=bots};arenaOnlineOpenRoom=(id)=>{globalThis.testHuman=id};arenaMatchmakingScreen('territory')");
 btn('Buscar partida').onclick();await flush();assert.equal(ctx.testBotMode,undefined);
 clock+=16000;tick();await flush();await flush();assert.equal(ctx.testBotMode,'territory');assert.equal(ctx.testBotProfiles,true);assert.ok(calls.some(c=>c.a==='cancel_matchmaking'));
 // If a real rival joined during cancellation, the real room wins over a bot.
 ctx.testBotMode=undefined;matchmakingRace=true;run("arenaMatchmakingScreen('flag')");btn('Buscar partida').onclick();await flush();clock+=16000;tick();await flush();await flush();
 assert.equal(ctx.testHuman,'human-match');assert.equal(ctx.testBotMode,undefined);
 // The default ranking is accumulated OP (not normalized performance).
 run("arenaRanking()");await flush();assert.ok(calls.some(c=>c.name==='academy_op_rank'));
 assert.ok(has('1,013 OP acumulados'));assert.ok(!has('/ 1,000 pts'));
 assert.equal(flatten().filter(e=>e.className.includes('ara-podium-card')&&e.isConnected).length,3);
 const ownPodium=flatten().find(e=>e.className.includes('ara-podium-card')&&e.className.includes('own')&&e.isConnected);assert.ok(ownPodium);ownPodium.onclick();
 assert.ok(has('Camino del Máster'));assert.ok(has('500 OP'));assert.ok(has('100 OP'));assert.ok(has('30 OP'));assert.ok(has('383 OP'));
 btn('Rendimiento').onclick();await flush();assert.ok(has('650 / 1,000 pts'));assert.ok(btn('Este mes'));
 btn('OP acumulados').onclick();await flush();assert.ok(has('1,013 OP acumulados'));assert.ok(!btn('Este mes'));
 // Master is a local test participant only, while retaining admin viewing.
 run("academyVerifiedAccess={...academyVerifiedAccess,role:'master'};academyArenaCap=academyArenaKey();arenaOnlineCap=arenaOnlineKey();academyArenaGame=null;academyArenaSaved=false;arenaMenu()");
 assert.ok(has('Modo Máster'));assert.ok(btn('Observar partidas reales'));assert.ok(!btn('Buscar partida'));
 const before=calls.length;run("academyArenaGame={result:'victory',snapshot:()=>({result:'victory',points:100})};academyArenaGameId='synthetic-master-match';arenaCommitResult()");
 assert.ok(run("arenaReadLocal().some(x=>x.id==='synthetic-master-match'&&x.synced)"));
 await run('academyArenaFlush()');await run('arenaPracticeSync(false)');await run('arenaChallengeStart()');
 assert.equal(calls.slice(before).filter(c=>['academy_arena_save','academy_arena_practice_sync_v1','academy_reward_summary','academy_arena_challenge_api'].includes(c.name)).length,0);
 run('arenaRanking()');await flush();assert.ok(has('Vista de Máster'));assert.ok(has('Sin posición'));assert.ok(has('fuera del podio'));
 console.log('PASS: avatar rival picker, search, presence, self/master exclusion, selection, async create, capture, saved turn, resume, pending notice, live room rendering (simulated DOM/RPC).');
})().catch(e=>{console.error(e);process.exit(1)});
