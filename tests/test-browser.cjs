const { chromium }=require('playwright');
const fs=require('fs'),http=require('http'),path=require('path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');const server=http.createServer((req,res)=>{const u=new URL(req.url,'http://localhost');const f=path.join(root,u.pathname==='/'?'index.html':u.pathname);if(!f.startsWith(root)||!fs.existsSync(f)){res.writeHead(404);return res.end()}const ext=path.extname(f);res.setHeader('Content-Type',({'.html':'text/html; charset=utf-8','.js':'application/javascript; charset=utf-8','.webp':'image/webp'})[ext]||'application/octet-stream');res.end(fs.readFileSync(f));});
(async()=>{await new Promise(r=>server.listen(0,'127.0.0.1',r));const port=server.address().port;const browser=await chromium.launch({...(process.env.CHROMIUM_PATH?{executablePath:process.env.CHROMIUM_PATH}:{}),args:['--no-sandbox'],headless:true});
const page=await browser.newPage({viewport:{width:390,height:844}});const errors=[],external=[],checks=[];const pass=(message)=>{checks.push(message);console.log('PASS '+message)};page.on('pageerror',e=>errors.push(e.message));page.on('request',r=>{if(!r.url().startsWith('http://127.0.0.1:'))external.push(r.url().split('?')[0])});
// Block all external requests except explicitly fulfilled static files and test doubles.
await page.route('**/*',r=>{const u=new URL(r.request().url());return u.hostname==='127.0.0.1'&&u.port===String(port)?r.continue():r.abort();});
const tailwindPath=process.env.ACADEMY_TAILWIND_JS;
assert.ok(tailwindPath&&fs.existsSync(tailwindPath),'Provide local Tailwind browser script via ACADEMY_TAILWIND_JS');
await page.route('https://cdn.tailwindcss.com/**',r=>r.fulfill({contentType:'application/javascript',body:fs.readFileSync(tailwindPath,'utf8')}));
await page.route('https://cdn.jsdelivr.net/**',r=>r.fulfill({contentType:'application/javascript',body:`window.mockCalls=[];window.mockRole='promoter';window.mockUser=null;window.supabase={createClient(){return {auth:{getSession:async()=>({data:{session:window.mockUser?{user:mockUser}:null}}),getUser:async()=>({data:{user:mockUser}}),signOut:async()=>({error:null}),onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}})},from(table){const rec={table,select:null,filter:null};const q={select(f){rec.select=f;return q},eq(k,v){rec.filter=k;return q},in(k,v){rec.filter=k;return q},upsert(){return q},insert(){return q},order(){return q},range(){return q},then(a,b){mockCalls.push(rec);return Promise.resolve({data:[],error:null,count:0}).then(a,b)}};return q},rpc:async(name,args)=>{mockCalls.push({rpc:name,args});if(name==='academy_role')return {data:mockRole,error:null};if(name==='academy_diag_gate_v2')return {data:{role:mockRole,diagnostic:{done:true}},error:null};if(name==='academy_arena_access'||name==='academy_arena_online_access')return {data:true};if(name==='academy_arena_challenge_api')return {data:[]};if(name==='academy_path_status')return {data:{explored_count:4,challenge_count:2}};if(name==='academy_directory')return {data:[]};return {data:[],error:null}},functions:{invoke:async()=>({data:{reply:'Respuesta de prueba'},error:null})}}}}`}));
await page.route('https://fonts.googleapis.com/**',r=>r.fulfill({contentType:'text/css',body:''}));await page.route('https://fonts.gstatic.com/**',r=>r.abort());
await page.goto('http://127.0.0.1:'+port);await page.waitForFunction(()=>typeof state!=='undefined'&&document.getElementById('bootSplashOverlay').classList.contains('hidden'));pass('Arranque y archivo JS externo');
await page.evaluate(()=>handleGuestLogin());await page.waitForFunction(()=>!document.getElementById('mainApp').hidden);assert.equal(await page.locator('#academyFocusPause').innerText(),'Reproducir');pass('Inicio invitado y carrusel por defecto manual');
for(const width of [320,360,390,500]){
 await page.setViewportSize({width,height:844});
 const nav=page.getByRole('navigation',{name:'Navegación principal'});
 for(const tab of ['learn','ollie','practice','profile','home']){
  const button=nav.locator('[data-mainnav="'+tab+'"]');
  await button.click();assert.equal(await button.getAttribute('aria-current'),'page');
  assert.equal(await nav.locator('[aria-current="page"]').count(),1);
  const layout=await nav.evaluate(el=>{const n=el.getBoundingClientRect();return {inside:n.left>=0&&n.right<=innerWidth,buttons:[...el.querySelectorAll('button')].map(b=>{const r=b.getBoundingClientRect(),label=b.querySelector('.academy-nav-label').getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,labelFits:label.width<=r.width}})}});
  assert.ok(layout.inside);assert.ok(layout.buttons.every(b=>b.y===layout.buttons[0].y&&b.h>=44&&b.labelFits));
 }
}
await page.setViewportSize({width:390,height:844});
await page.emulateMedia({reducedMotion:'reduce'});
await page.evaluate(()=>document.documentElement.classList.add('dark'));
const dark=await page.locator('.academy-main-nav').evaluate(el=>({bg:getComputedStyle(el).getPropertyValue('--nav-glass'),motion:getComputedStyle(el.querySelector('button')).transitionDuration}));
assert.ok(dark.bg.includes('16,32,27'));assert.equal(dark.motion,'0s');
await page.emulateMedia({reducedMotion:'no-preference'});
await page.evaluate(()=>document.documentElement.classList.remove('dark'));
pass('Modo oscuro y movimiento reducido');
pass('Vidrio flotante, cinco accesos en una fila a 320–500 px, selección por toque y sin recortes');

for(const tab of ['models','vs','coloros','lab','alliances']){await page.evaluate(t=>{switchMainTab('learn');setLearnTab(t)},tab);assert.ok((await page.locator('#learn-content').innerHTML()).length>300,tab);pass('Aprender '+tab)}
await page.evaluate(()=>{setLearnTab('coloros');academyColorLibraryPick(ACADEMY_COLOR_LIBRARY[0].id)});assert.ok(await page.locator('#learn-content').innerHTML());pass('ColorOS y catálogo de funciones');
await page.evaluate(()=>academyColorSectionSet('novelties'));
const demos=page.locator('#learn-content .ac-os-demo');
assert.ok(await demos.count()>1);assert.ok(await demos.evaluateAll(nodes=>nodes.every(n=>n.tagName==='SECTION'&&n.querySelector('.ac-os-demo-body')&&getComputedStyle(n).display!=='none')));
const firstDemo=demos.first();await firstDemo.locator('.ac-os-d-phone-action button').click();assert.equal(await firstDemo.getAttribute('data-step'),'1');
await firstDemo.locator('.ac-os-d-controls button').last().click();assert.equal(await firstDemo.getAttribute('data-step'),'0');
await page.locator('#academyModelTrigger-coloros').click();assert.ok(await page.locator('#academyModelPicker').evaluate(n=>n.open));await page.evaluate(()=>window.academyHandleBack());assert.equal(await page.locator('#academyModelPicker').count(),0);
await page.locator('#academyModelTrigger-coloros').click();await page.locator('#academyModelPicker .ac-model-option').nth(1).click();assert.equal(await page.locator('#academyModelTrigger-coloros').innerText().then(t=>t.split('⌄')[0].trim()),await page.evaluate(()=>OPPO_MODELS[0].name));
assert.equal(await page.locator('#learn-content #academyColorModel').count(),0);pass('ColorOS: simuladores siempre abiertos, controles y selector personalizado');
await page.evaluate(()=>{academyColorSectionSet('library');academyColorLibraryPick(ACADEMY_COLOR_LIBRARY.find(f=>f.demo).id)});assert.equal(await page.locator('#academyColorLibraryDetail .ac-os-demo').evaluate(n=>n.tagName),'SECTION');

const library=page.locator('.ac-os-library'),category=page.locator('#academyModelTrigger-color-category'),func=page.locator('#academyModelTrigger-color-function');
assert.equal(await library.locator('.ac-os-lib-controls button').count(),2);
assert.equal(await library.locator('.ac-os-lib-cats,.ac-os-lib-items').count(),0);
for(const width of [320,360,390,500]){
 await page.setViewportSize({width,height:844});
 for(const dark of [false,true]){
  await page.evaluate(d=>document.documentElement.classList.toggle('dark',d),dark);
  const geometry=await library.locator('.ac-os-lib-controls').evaluate(el=>{
   const r=el.getBoundingClientRect(),b=[...el.querySelectorAll('button')].map(n=>n.getBoundingClientRect());
   return {fits:r.left>=0&&r.right<=innerWidth,compact:r.height<=100,aligned:Math.abs(b[0].top-b[1].top)<1&&b[0].right<=b[1].left,targets:b.every(n=>n.height>=44),beforeDemo:r.bottom<=document.getElementById('academyColorLibraryDetail').getBoundingClientRect().top};
  });
  assert.ok(Object.values(geometry).every(Boolean),JSON.stringify({width,dark,geometry}));
 }
}
await page.evaluate(()=>document.documentElement.classList.remove('dark'));
await page.setViewportSize({width:390,height:844});
await category.click();assert.ok(await page.locator('#academyModelPicker').evaluate(n=>n.open));await page.evaluate(()=>window.academyHandleBack());assert.equal(await page.locator('#academyModelPicker').count(),0);
const categories=await page.evaluate(()=>ACADEMY_COLOR_LIBRARY_CATEGORIES.map(([id,name])=>({id,name,functions:ACADEMY_COLOR_LIBRARY.filter(f=>f.cat===id).map(({id,name})=>({id,name}))})));
for(const [i,cat] of categories.entries()){
 await category.click();assert.deepEqual(await page.locator('#academyModelPicker .ac-model-option span:first-child').allTextContents(),categories.map(c=>c.name));
 await page.locator('#academyModelPicker .ac-model-option').nth(i).click();
 assert.equal(await page.evaluate(()=>academyColorLibraryCat),cat.id);
 await func.click();assert.deepEqual(await page.locator('#academyModelPicker .ac-model-option span:first-child').allTextContents(),cat.functions.map(f=>f.name));
 await page.locator('#academyModelPicker .ac-model-option').last().click();assert.equal(await page.evaluate(()=>academyColorLibraryId),cat.functions.at(-1).id);
 assert.equal(await library.locator('#academyColorLibraryDetail h3').innerText(),cat.functions.at(-1).name);
 assert.ok(await library.locator('#academyColorLibraryDetail .ac-os-demo,#academyColorLibraryDetail .ac-os-lib-old-sim').isVisible());
}
pass('ColorOS: dos selectores en una sola fila a 320–500 px, todas las categorías y funciones, detalle inmediato, tema claro/oscuro y gesto de volver');

await page.evaluate(()=>switchMainTab('ollie'));assert.equal(await page.locator('button[onclick^="askOllieFaq"]').count(),3);
await page.locator('#ollieInput').fill('Texto sin enviar');await page.locator('#academyModelTrigger-ollie').click();await page.locator('#academyModelPicker .ac-model-option').nth(2).click();assert.equal(await page.locator('#ollieInput').inputValue(),'Texto sin enviar');
assert.equal(await page.evaluate(()=>state.ollieFocusModelId),await page.evaluate(()=>OPPO_MODELS[1].id));
const avatar=await page.locator('#navOllieMini').evaluate(el=>{const i=el.querySelector('img,svg').getBoundingClientRect(),b=el.closest('button').getBoundingClientRect();return (i.left+i.right-b.left-b.right)/2});assert.ok(Math.abs(avatar+1)<0.6);
pass('Ollie: tres sugerencias, selector personalizado, borrador preservado e icono centrado ópticamente');

for(const tab of ['reto','client','ai_duel']){await page.evaluate(t=>{switchMainTab('practice');setPracticeTab(t)},tab);assert.ok((await page.locator('#practice-content').innerHTML()).length>200,tab);pass('Práctica '+tab)}
await page.evaluate(()=>setPracticeTab('reto'));assert.equal(await page.locator('.ac-practice-level').count(),3);
for(const cname of ['practice-clock','practice-reto','practice-master','practice-legend'])assert.ok((await page.locator('.'+cname).evaluate(n=>getComputedStyle(n).backgroundImage)).includes('assets/v1650/'));
for(const [mode,cls] of [['client','practice-client'],['ai_duel','practice-ai']]){await page.evaluate(t=>setPracticeTab(t),mode);assert.equal(await page.locator('.ac-client-hero.'+cls).count(),1);}
const resultCheck=await page.evaluate(()=>['client','ai'].map(mode=>[true,false].map(won=>{const side={practiceOutcome:{id:'test-outcome',won,rival:'Modelo de ejemplo',quote:'Respuesta',reason:'Falta explicar el valor',missing:['Beneficio'],},messages:[]};const html=renderPracticeOutcome(side,mode,OPPO_MODELS[0]);return html.includes(won?'finish-win':'finish-loss')&&html.includes(won?PRACTICE_WIN_IMAGE:PRACTICE_LOSS_IMAGE)&&html.includes(won?'Dominas el reto':'Una venta perdida');})));
assert.ok(resultCheck.flat().every(Boolean));pass('Práctica: arte tecnológico en 6 modos/tarjetas, victoria y derrota compartidas en ambos clientes');

await page.evaluate(()=>switchMainTab('profile'));assert.ok(await page.locator('.academy-account-actions summary').count());await page.locator('.academy-account-actions summary').click();assert.ok(await page.locator('.academy-account-actions').evaluate(el=>el.open));pass('Configuración desplegable y colecciones');
const pics=await page.evaluate(async()=>{const a=[...Object.values(OLLIE_PHOTOS),...Object.values(ARENA_ART),...Object.values(ARENA_MENU_ART),...Object.values(ARENA_RESULT_ART),...Object.values(ARENA_THEMED_ART),ARENA_COLOSSEUM_ART,IMPERIAL_ART,PRACTICE_WIN_IMAGE,PRACTICE_LOSS_IMAGE,ACADEMY_TIP_ART,RETO_MOOD_ART,...['client-atlas','coloros-atlas','lab-atlas'].map(n=>'assets/v1649/'+n+'.webp'),...['clock','normal','pressure','critical','client','ai'].map(n=>'assets/v1650/practice-'+n+'.webp')];return Promise.all(a.map(async src=>{const i=new Image();i.src=src;try{await i.decode();return {src,w:i.naturalWidth}}catch{return {src,w:0}}}))});assert.equal(pics.length,45);assert.ok(pics.every(p=>p.w>0));pass('45 imágenes WebP cargadas en Chromium');
const profile=await page.evaluate(async()=>{mockCalls.length=0;const u=defaultUserData({name:'Prueba',store:'Demo',email:'test@example.invalid'});await loadFullUserFromSupabase({id:'00000000-0000-0000-0000-000000000111',email:u.email},u);return mockCalls.filter(x=>x.table)});assert.equal(profile.length,2);assert.ok(profile.every(x=>x.select!=='*'));pass('Carga del perfil: dos consultas sin comodines');
for(const role of ['promoter','supervisor','master']){const outcome=await page.evaluate(async role=>{arenaChallengeStop();state.user=defaultUserData({name:'Persona de prueba',store:'Sucursal de prueba',email:role+'@example.invalid',starterOllie:'rana'});academyEpoch++;academyVerifiedAccess={id:'00000000-0000-0000-0000-000000000111',role,email:state.user.email,epoch:academyEpoch};mockRole=role;mockUser={id:academyVerifiedAccess.id,email:state.user.email};academyArenaCap=academyArenaKey();arenaOnlineCap=arenaOnlineKey();switchMainTab('profile');academyArenaOpen();return {entry:!!document.querySelector('.ara-hero-card'),imperial:!!document.querySelector('button.imp-entry'),locked:!!document.querySelector('.imp-entry.locked')}},role);assert.ok(outcome.entry);assert.equal(outcome.imperial,role==='master');if(role!=='master')assert.ok(outcome.locked);pass('Arena y permiso Torneo Imperial · '+role)}
await page.evaluate(()=>{arenaSetup()});assert.ok(await page.locator('#academyArena').getByText('Elegir modalidad').count());pass('Selección de modo y mapa');
assert.equal(await page.evaluate(()=>window.academyHandleBack()),true);assert.equal(await page.evaluate(()=>academyArenaView),'menu');
assert.equal(await page.evaluate(()=>window.academyHandleBack()),true);assert.equal(await page.locator('#academyArena').count(),0);assert.equal(await page.evaluate(()=>state.mainTab),'profile');
await page.evaluate(()=>{academyBackStack.length=0;switchMainTab('home');academyBackStack.length=0});assert.equal(await page.evaluate(()=>window.academyHandleBack()),false);
await page.locator('[data-mainnav="profile"]').click();await page.evaluate(()=>academyArenaOpen());await page.evaluate(()=>arenaSetup());
await page.evaluate(()=>history.back());await page.waitForFunction(()=>academyArenaView==='menu');await page.evaluate(()=>history.back());await page.waitForFunction(()=>!document.getElementById('academyArena'));assert.equal(await page.evaluate(()=>state.mainTab),'profile');pass('Retroceso central y popstate: Conquista → Arena → Perfil; raíz no interceptada');

await page.evaluate(async()=>{academyArenaClose();arenaChallengeStop();arenaChallengePollKey=arenaOnlineKey();mockCalls.length=0;await arenaChallengePoll(true);await arenaChallengePoll();});const n=await page.evaluate(()=>mockCalls.filter(c=>c.rpc==='academy_arena_challenge_api').length);assert.equal(n,1);pass('Notificaciones: evita consulta repetida');
for(const role of ['master','supervisor']){await page.evaluate(async role=>{academyArenaClose();state.user.email=role+'@example.invalid';academyVerifiedAccess={id:'00000000-0000-0000-0000-000000000111',role,email:state.user.email,epoch:academyEpoch};mockRole=role;await academyPanel(role);},role);assert.ok(await page.locator('#academyAdmin').count());assert.ok(await page.locator('#academyAdmin .am-nav button').count()>=3);pass('Panel '+role)}
await browser.close();server.close();console.log(JSON.stringify({checks,errors,external:[...new Set(external)]},null,2));assert.equal(errors.length,0);
})().catch(e=>{console.error(e);server.close();process.exit(1)});
