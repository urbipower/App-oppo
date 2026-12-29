const fs=require('node:fs'),assert=require('node:assert/strict'),vm=require('node:vm'),path=require('node:path');
const root=path.resolve(__dirname,'..'),html=fs.readFileSync(path.join(root,'index.html'),'utf8'),js=fs.readFileSync(path.join(root,'academy-v1652.js'),'utf8');
const intro=html.match(/<div id="bootSplashOverlay"[\s\S]*?<\/small>\s*<\/div>\s*<script>([\s\S]*?)<\/script>/);
assert.ok(intro,'Splash markup/logic');
for(const text of ['@keyframes academyBootRing','rotateY(90deg)','@keyframes academyBootStroke','rotate(90deg)','@keyframes academyBootWrite','@keyframes academyBootReveal','ellipse(0% 0% at 85% 0%)','prefers-reduced-motion:reduce','conic-gradient','OPPO Academy MX','V16.52'])assert.ok(html.includes(text),text);
const light=html.match(/<style id="academy-action-lighting">([\s\S]*?)<\/style>/)[1];
assert.ok(light.includes('rgba(255,255,255,.52)'),'Original light reflection retained');
assert.ok(light.includes('rgba(255,255,255,.25)'),'Original dark reflection retained');
assert.ok(!light.includes('rgba(116,255,170,.76)'),'No green button shadow');
assert.ok(/academy-report-export\.js\?v=\d+/.test(html),'Excel module kept');
function harness({reduced=false,background=false}={}){
 let now=0,id=0;
 const queued=new Map(),intervals=[];
 function el(hidden=false){
  const classes=new Set(hidden?['hidden']:[]),attrs=new Map();
  return {hidden:false,inert:false,textContent:'',offsetWidth:240,classList:{add:c=>classes.add(c),remove:c=>classes.delete(c),contains:c=>classes.has(c)},setAttribute:(k,v)=>attrs.set(k,String(v)),getAttribute:k=>attrs.get(k)??null,removeAttribute:k=>attrs.delete(k),getClientRects:()=>classes.has('hidden')?[]:[{}],querySelector:()=>({})};
 }
 const elements={bootSplashOverlay:el(),academyBootTitle:el(),academyBootStatus:el(),academyBootRetry:el(),authScreen:el(true),mainApp:el(true)};
 elements.bootSplashOverlay.setAttribute('data-intro','true');elements.academyBootRetry.hidden=true;
 const win={matchMedia:()=>({matches:reduced})};
 const context={window:win,document:{hidden:background,getElementById:i=>elements[i],body:{lastElementChild:null,appendChild(){}}},Date:{now:()=>now},getComputedStyle:()=>({visibility:'visible'}),setTimeout:(fn,ms)=>{queued.set(++id,{fn,at:now+ms});return id},clearTimeout:i=>queued.delete(i),setInterval:fn=>intervals.push(fn)};
 vm.runInNewContext(intro[1],context);
 return{win,els:elements,queued,intervals,advance(ms){now+=ms;for(const [k,t] of [...queued])if(t.at<=now){queued.delete(k);t.fn();}},hidden:()=>elements.bootSplashOverlay.classList.contains('hidden')};
}
async function test(){
 let h=harness(),done=false;
 const wait=h.win.academyBootWait(h.win.academyBootToken()).then(()=>{done=true;});
 h.advance(1859);await Promise.resolve();assert.equal(done,false);h.advance(1);await wait;assert.equal(done,true);h.win.academyBootHide(1);assert.equal(h.hidden(),false,'Curved exit starts after full intro');
 assert.equal(h.els.bootSplashOverlay.getAttribute('data-outro'),'true');
 h.win.academyBootHide(1);h.advance(339);assert.equal(h.hidden(),false,'Repeated hide cannot cut the outro short');h.advance(1);assert.equal(h.hidden(),true);
 h=harness();h.advance(1860);h.win.academyBootHide(1);const next=h.win.academyBootShow('Nuevo acceso');h.advance(340);assert.equal(h.hidden(),false,'Earlier exit cannot hide a newer intro');h.win.academyBootHide(next);assert.equal(h.hidden(),true,'Early login failure closes immediately');
 const token=h.win.academyBootShow('Iniciando sesión…');assert.equal(h.hidden(),false);assert.equal(h.els.bootSplashOverlay.getAttribute('data-intro'),'true');assert.equal(h.els.academyBootStatus.textContent,'Iniciando sesión…');
 h.win.academyBootMessage(token,'Sincronizando');assert.equal(h.els.academyBootStatus.textContent,'Sincronizando');
 h.win.academyBootHide(1);assert.equal(h.hidden(),false,'Old boot cannot dismiss fresh login');
 h.win.academyBootHide(token);assert.equal(h.hidden(),true,'Login failures return to form');
 assert.equal(h.queued.size,0,'Manual safety timer cleared');
 h=harness();let t=h.win.academyBootShow('Inicio');h.advance(12000);assert.equal(h.hidden(),true,'Stalled requests cannot trap overlay');
 h=harness();h.win.academyBootReady();h.els.authScreen.classList.add('hidden');t=h.win.academyBootVerify('Verificando tu evaluación');
 h.advance(6000);h.intervals.forEach(fn=>fn());h.win.academyBootHide(t);assert.equal(h.hidden(),false,'The access check cannot be hidden by startup/login timers');
 assert.equal(h.els.bootSplashOverlay.getAttribute('data-verifying'),'true');
 h.els.mainApp.classList.remove('hidden');h.win.academyBootReleaseVerification(t);h.win.academyBootHide(t);assert.equal(h.els.bootSplashOverlay.getAttribute('data-outro'),'true');h.advance(340);assert.equal(h.hidden(),true);
 h=harness();h.win.academyBootReady();t=h.win.academyBootVerify('Comprobación');h.advance(28000);assert.equal(h.els.bootSplashOverlay.getAttribute('data-retry'),'true','Hung verification recovers safely');h.win.academyBootReleaseVerification(t);assert.equal(h.hidden(),false);
 h=harness();t=h.win.academyBootVerify();h.win.academyBootCancelVerification();assert.equal(h.hidden(),true);const newGate=h.win.academyBootVerify();h.win.academyBootReleaseVerification(t);assert.equal(h.els.bootSplashOverlay.getAttribute('data-verifying'),'true');h.win.academyBootCancelVerification();assert.equal(h.hidden(),true);
 h=harness();t=h.win.academyBootShow();h.win.academyBootRecovery('Prueba');h.advance(13000);h.win.academyBootHide(t);assert.equal(h.hidden(),false,'Recovery not hidden by stale timer');assert.equal(h.els.academyBootRetry.hidden,false);assert.equal(h.els.academyBootTitle.textContent,'No pudimos completar el inicio');
 h.win.academyBootReady();h.els.mainApp.classList.remove('hidden');h.intervals.forEach(fn=>fn());assert.equal(h.hidden(),true);
 h=harness();h.advance(12001);h.intervals.forEach(fn=>fn());assert.equal(h.els.academyBootRetry.hidden,false);
 for(const opts of [{reduced:true},{background:true}]){h=harness(opts);await h.win.academyBootWait(1);h.advance(1860);h.win.academyBootHide(1);assert.equal(h.hidden(),true);assert.equal(h.queued.size,0);}
 const login=js.slice(js.indexOf('async function handleExistingAccountLogin'),js.indexOf('// Clasificación común para registro'));
 assert.ok(login.includes('academyBootShow'));assert.ok(login.includes('academyBootMessage'));assert.ok(login.includes('await window.academyBootWait'));assert.ok(login.includes('if(loginBoot!=null)hideBootSplash(loginBoot)'));
 assert.ok(login.indexOf('academyLoginBusy=true')<login.indexOf('academyBootShow'));assert.ok(login.indexOf('academyBootWait')<login.indexOf('openMainApp();'));
 const startup=js.slice(js.indexOf('async function initAcademyApp'),js.indexOf("document.addEventListener('visibilitychange', () =>",js.indexOf('async function initAcademyApp')));
 assert.ok(startup.includes('window.academyBootToken'));assert.ok(startup.includes('await window.academyBootWait'));assert.ok(startup.includes('hideBootSplash(bootToken)'));assert.ok(startup.includes('freshAuth && authUser'));
 const loginCode=js.slice(js.indexOf('let academyLoginBusy=false'),js.indexOf('// Clasificación común para registro'));
 async function loginScenario({email='demo@example.com',pass='password',ok=true,temp=false}={}){
  const events=[],state={user:null},mk=value=>({value,disabled:false,textContent:'',classList:{add(){},remove(){}}});
  const els={loginEmailInput:mk(email),loginPassInput:mk(pass),loginErrorText:mk(''),btnSubmitLogin:mk('')};
  const user={id:'test-id',email,user_metadata:{full_name:'Demo'},is_anonymous:false};
  const ctx={state,document:{getElementById:k=>els[k]},recoveryFlow:{active:false},recoveryStored:()=>false,Date,
   window:{academyBootShow:m=>{events.push('show:'+m);return 7;},academyBootMessage:()=>events.push('sync'),academyBootWait:async()=>events.push('wait')},
   supabaseClient:{auth:{signInWithPassword:async()=>{events.push('auth');return ok?{data:{user,session:{}}}:{error:{status:400}};}}},
   academyTempGate:()=>temp,getStoredAccounts:()=>({}),setStoredAccounts(){},syncRealDailyStreak:v=>v,defaultUserData:v=>v,
   loadFullUserFromSupabase:async(_,v)=>v,saveUserProgress(){},syncUserToSupabase:async()=>{},openMainApp:()=>events.push('open'),showToast(){},hideBootSplash:t=>events.push('hide:'+t)};
  vm.runInNewContext(loginCode,ctx);await vm.runInNewContext('handleExistingAccountLogin()',ctx);
  assert.equal(els.btnSubmitLogin.disabled,false);
  return {events,error:els.loginErrorText.textContent,state};
 }
 let r=await loginScenario();assert.deepEqual(r.events,['show:Iniciando sesión…','auth','sync','wait','open','hide:7']);assert.ok(r.state.user);
 r=await loginScenario({ok:false});assert.deepEqual(r.events,['show:Iniciando sesión…','auth','hide:7']);assert.match(r.error,/incorrectos/);
 r=await loginScenario({email:'bad'});assert.deepEqual(r.events,[]);assert.match(r.error,/válido/);
 r=await loginScenario({temp:true});assert.deepEqual(r.events,['show:Iniciando sesión…','auth','hide:7']);
 async function startupScenario(authenticated){
  const events=[],state={user:null},user={id:'test-id',email:'demo@example.com',user_metadata:{full_name:'Demo'},is_anonymous:false};
  const el=()=>({classList:{add(){},remove(){}},innerHTML:''});
  const els={authScreen:el(),mainApp:el(),authShieldSvgWrap:el()};
  const ctx={state,document:{getElementById:k=>els[k]},navigator:{onLine:true},console,window:{academyBootToken:()=>1,academyBootMessage:()=>events.push('sync'),academyBootWait:async()=>events.push('wait')},
   setTimeout:()=>1,clearTimeout(){},safeStorage:{getItem:()=>null,removeItem(){}},KEYS:{SESSION:'session'},applyTheme(){},buildAcademyShieldEmblemSVG:()=>'',renderStarterOllies(){},
   recoveryBoot:async()=>false,recoveryFlow:{active:false,verifiedId:null},academyTempMarker:()=>false,academyTempGate:()=>false,defaultUserData:v=>v,syncRealDailyStreak:v=>v,
   supabaseClient:{auth:{getSession:async()=>({data:{session:authenticated?{user}:null}}),getUser:async()=>({data:{user}})}},withTimeout:async p=>p,
   loadFullUserFromSupabase:async(_,v)=>v,saveUserProgress(){},syncUserToSupabase(){},openMainApp:()=>events.push('open'),hideBootSplash:t=>events.push('hide:'+t)};
  vm.runInNewContext(startup,ctx);await vm.runInNewContext('initAcademyApp()',ctx);return events;
 }
 assert.deepEqual(await startupScenario(false),['wait','hide:1']);
 assert.deepEqual(await startupScenario(true),['sync','wait','open','wait','hide:1']);
 console.log('OK splash: original button styles, boot with and without session, login success/failure, recovery, stale timer, safety escape, reduced motion and Excel.');
}
test().catch(e=>{console.error(e);process.exit(1)});
