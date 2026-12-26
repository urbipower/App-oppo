const { chromium }=require('playwright');
const fs=require('fs'),http=require('http'),path=require('path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');const server=http.createServer((req,res)=>{const u=new URL(req.url,'http://localhost');const f=path.join(root,u.pathname==='/'?'index.html':u.pathname);if(!f.startsWith(root)||!fs.existsSync(f)){res.writeHead(404);return res.end()}const ext=path.extname(f);res.setHeader('Content-Type',({'.html':'text/html; charset=utf-8','.js':'application/javascript; charset=utf-8','.webp':'image/webp'})[ext]||'application/octet-stream');res.end(fs.readFileSync(f));});
(async()=>{await new Promise(r=>server.listen(0,'127.0.0.1',r));const port=server.address().port;const browser=await chromium.launch({...(process.env.CHROMIUM_PATH?{executablePath:process.env.CHROMIUM_PATH}:{}),args:['--no-sandbox'],headless:true});
const page=await browser.newPage({viewport:{width:390,height:844}});const errors=[],external=[],checks=[];const pass=(message)=>{checks.push(message);console.log('PASS '+message)};page.on('pageerror',e=>errors.push(e.message));page.on('request',r=>{if(!r.url().startsWith('http://127.0.0.1:'))external.push(r.url().split('?')[0])});
// Block all external requests except explicitly fulfilled static files and test doubles.
await page.route('**/*',r=>{const u=new URL(r.request().url());return u.hostname==='127.0.0.1'&&u.port===String(port)?r.continue():r.abort();});
const tailwindPath=process.env.ACADEMY_TAILWIND_JS;
// Use real Arena CSS included in index; Tailwind only needed for other modules.
await page.route('https://cdn.tailwindcss.com/**',r=>r.fulfill({contentType:'application/javascript',body:tailwindPath?fs.readFileSync(tailwindPath,'utf8'):'window.tailwind={config:{}};'}));
await page.route('https://cdn.jsdelivr.net/**',r=>r.fulfill({contentType:'application/javascript',body:`window.mockCalls=[];window.mockRole='promoter';window.mockUser=null;window.supabase={createClient(){return {auth:{getSession:async()=>({data:{session:window.mockUser?{user:mockUser}:null}}),getUser:async()=>({data:{user:mockUser}}),signOut:async()=>({error:null}),onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}})},from(table){const rec={table,select:null,filter:null};const q={select(f){rec.select=f;return q},eq(k,v){rec.filter=k;return q},in(k,v){rec.filter=k;return q},upsert(){return q},insert(){return q},order(){return q},range(){return q},then(a,b){mockCalls.push(rec);return Promise.resolve({data:[],error:null,count:0}).then(a,b)}};return q},rpc:async(name,args)=>{mockCalls.push({rpc:name,args});if(window.asyncMock&&(name==='academy_arena_challenge_api'||name==='academy_arena_online_api'))return {data:window.asyncMock(name,args),error:null};if(name==='academy_role')return {data:mockRole,error:null};if(name==='academy_diag_gate_v2')return {data:{role:mockRole,diagnostic:{done:true}},error:null};if(name==='academy_arena_access'||name==='academy_arena_online_access')return {data:true};if(name==='academy_arena_challenge_api')return {data:[]};if(name==='academy_path_status')return {data:{explored_count:4,challenge_count:2}};if(name==='academy_directory')return {data:[]};return {data:[],error:null}},functions:{invoke:async()=>({data:{reply:'Respuesta de prueba'},error:null})}}}}`}));
await page.route('https://fonts.googleapis.com/**',r=>r.fulfill({contentType:'text/css',body:''}));await page.route('https://fonts.gstatic.com/**',r=>r.abort());
await page.goto('http://127.0.0.1:'+port);await page.waitForFunction(()=>typeof state!=='undefined'&&document.getElementById('bootSplashOverlay').classList.contains('hidden'));pass('Arranque y archivo JS externo');

await page.evaluate(()=>{
 state.user=defaultUserData({name:'Persona de prueba',store:'Demo',email:'test@example.invalid',starterOllie:'rana'});
 academyEpoch++;academyVerifiedAccess={id:'00000000-0000-0000-0000-000000000111',role:'promoter',email:state.user.email,epoch:academyEpoch};mockRole='promoter';mockUser={id:academyVerifiedAccess.id,email:state.user.email};
 arenaOnlineCap=arenaOnlineKey();academyArenaOpen();
 const m=ARENA_MAPS.find(x=>x.mode==='territory');
 const owners=m.regions.map(r=>r.base==='player'?0:r.base==='ai'?1:-1);
 const target=m.regions.findIndex((r,i)=>owners[i]===-1&&r.neighbors.some(j=>owners[j]===0));
 window.room={id:'async-test',map:m.id,mode:'territory',async:true,status:'playing',side:0,mine:'Yo',opponent:'Rival',owners,stats:{total:0,correct:0},area:5,winner:null,duel:null,attempt:null,turn:0,turn_count:0,turn_serial:1,turn_deadline:Date.now()+172800000,now:Date.now()};
 window.testTarget=target;
 window.asyncMock=(name,{p_action:a,p_args:args})=>{
 if(name==='academy_arena_challenge_api'){
  if(a==='directory')return [{id:'offline-id',name:'Ríval',online:false,role:'promoter'},{id:'supervisor-id',name:'Adrián Arteaga',online:true,role:'supervisor'},{id:'master-id',name:'Cuenta Máster',online:true,role:'master'},...Array.from({length:300},(_,i)=>({id:'p'+i,name:'Participante '+(i+1)+' de nombre largo',role:'promoter',online:false}))];
  if(a==='send')return {async:true,room};
  if(a==='inbox')return [{id:'challenge',async:true,direction:'received',status:'accepted',room_status:'playing',awaiting_you:true,turn_serial:3,turn_deadline:room.turn_deadline,name:'Rival',mode:room.mode,map:room.map,created_at:new Date().toISOString(),room_id:room.id}];
 }
 if(a==='list')return {rooms:[{id:room.id,async:true,awaiting_you:room.turn===0,turn_deadline:room.turn_deadline,mine:true,status:'playing',mode:room.mode,map:room.map,p1:'Yo',p2:'Rival'}]};
 if(a==='target'){room.attempt={i:args.target,need:1,done:0,q:{q:'¿Qué beneficio explica esta función?',category:'ColorOS',token:'token-1',opts:['Ahorro','Distractor','Otro','Cuarto']}};}
 if(a==='answer'){room.attempt=null;room.turn=1;room.turn_serial++;room.stats={total:1,correct:1};room.owners[testTarget]=0;room.message='¡Conquistaste!';}
 if(a==='open_question'){room.duel.phase='question';room.duel.start=Date.now();room.duel.deadline=Date.now()+15000;room.duel.q={q:'Pregunta de disputa',category:'ColorOS',token:'token-2',opts:['A','B','C','D']};}
 if(a==='personal_history')return {played:1,wins:1,losses:0,draws:0,rows:[{mode:room.mode,map:room.map,opponent:'Rival',date:Date.now(),async:true,reason:'inactivity',result:'victory'}]};
 return {...room,now:Date.now()};
 };
 arenaChallengeComposer('territory');
});
await page.getByRole('button',{name:'Seleccionar participante',exact:false}).click();
await page.getByRole('searchbox',{name:'Buscar participante'}).waitFor();
assert.equal(await page.locator('.ara-rival-option').count(),302);
assert.equal(await page.getByRole('button',{name:'Cuenta Máster, Promotor'}).count(),0);
assert.equal(await page.getByText('Cuenta Máster',{exact:true}).count(),0);
assert.equal(await page.locator('.ara-rival-picker').getByText('Por turnos',{exact:false}).count(),0);
assert.equal(await page.locator('input[type=checkbox]').count(),0);
await page.setViewportSize({width:320,height:720});
const size=await page.locator('.ara-rival-list').evaluate(el=>({clientWidth:el.clientWidth,scrollWidth:el.scrollWidth,clientHeight:el.clientHeight,scrollHeight:el.scrollHeight}));
assert.ok(size.scrollWidth<=size.clientWidth+2);
assert.ok(size.scrollHeight>size.clientHeight);
await page.getByRole('searchbox',{name:'Buscar participante'}).fill('rival');
assert.equal(await page.locator('.ara-rival-option').count(),1);
await page.getByRole('button',{name:'Ríval, Promotor',exact:true}).click();
assert.equal(await page.locator('.ara-rival-trigger').getAttribute('aria-expanded'),'false');
assert.equal(await page.locator('select[aria-label="Rival"]').count(),0);
await page.setViewportSize({width:390,height:844});
pass('Selector móvil: 302 participantes, búsqueda sin acentos, sin Máster ni elección redundante, sin desborde');
await page.getByRole('button',{name:'Enviar reto',exact:true}).click();
await page.waitForFunction(()=>mockCalls.some(x=>x.rpc==='academy_arena_challenge_api'&&x.args.p_action==='send'));
const sent=await page.evaluate(()=>mockCalls.find(x=>x.rpc==='academy_arena_challenge_api'&&x.args.p_action==='send').args.p_args);assert.equal(sent.recipient,'offline-id');assert.equal(sent.async,undefined);
await page.getByText('Es tu turno',{exact:false}).waitFor();
assert.ok(await page.getByText('48 horas',{exact:false}).count());
await page.locator('select[aria-label="Elegir territorio"]').selectOption(String(await page.evaluate(()=>testTarget)));
await page.getByRole('button',{name:'Conquistar',exact:true}).click();
await page.getByText('¿Qué beneficio explica esta función?').waitFor();
await page.getByRole('button',{name:'Ahorro',exact:true}).click();
await page.getByText('Turno de Rival',{exact:false}).waitFor();
assert.equal(await page.getByRole('button',{name:'Conquistar',exact:true}).count(),0);
await page.getByRole('button',{name:'Volver a mis partidas',exact:true}).click();
await page.getByText('Turno del rival',{exact:true}).waitFor();pass('Rival desconectado: crear, conquistar, guardar y volver a partidas');
await page.locator('button').filter({hasText:'Mi historial'}).click();
await page.getByText('Por turnos · Por inactividad').waitFor();pass('Historial: victoria por inactividad');
await page.evaluate(()=>{room.turn=0;room.turn_serial=5;room.duel={i:testTarget,attacker:1,defender:0,round:1,need:1,score:[0,0],phase:'await_open',submitted:false};arenaOnlineOpenRoom(room.id,{...room,now:Date.now()});});
assert.ok(await page.getByRole('button',{name:'Responder más tarde',exact:true}).count());
assert.equal(await page.getByText('Pregunta de disputa',{exact:true}).count(),0);
await page.getByRole('button',{name:'Responder',exact:true}).click();
await page.getByText('Pregunta de disputa',{exact:true}).waitFor();pass('Disputa: pregunta oculta hasta activar cronómetro');
await page.evaluate(()=>{academyArenaClose();arenaChallengeStop();arenaChallengePollKey=arenaOnlineKey();});
await page.evaluate(()=>arenaChallengePoll(true));
await page.getByText('Turno pendiente contra Rival',{exact:true}).waitFor();
await page.locator('#arenaChallengeNotice').click();
await page.getByRole('button',{name:'Jugar mi turno',exact:true}).waitFor();pass('Aviso persistente y bandeja de turnos');
await page.evaluate(()=>{room.async=false;room.duel=null;room.mode='territory';room.ends_at=Date.now()+600000;arenaOnlineOpenRoom(room.id,{...room,now:Date.now()});});
assert.equal(await page.locator('.ara-async-turn').count(),0);
assert.ok(await page.getByRole('button',{name:'Abandonar partida',exact:true}).count());pass('Sala en tiempo real conserva pantalla existente');
await browser.close();server.close();assert.deepEqual(errors,[]);console.log('All async UI checks passed');
})().catch(e=>{console.error(e);server.close();process.exit(1)});
