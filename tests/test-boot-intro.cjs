const fs=require('node:fs'),assert=require('node:assert/strict'),vm=require('node:vm'),path=require('node:path');
const root=path.resolve(__dirname,'..');
const html=fs.readFileSync(path.join(root,'index.html'),'utf8');
const js=fs.readFileSync(path.join(root,'academy-v1652.js'),'utf8');
const intro=html.match(/<div id="bootSplashOverlay"[\s\S]*?<\/small>\s*<\/div>\s*<script>([\s\S]*?)<\/script>/);
assert.ok(intro,'Splash markup and logic present');
for(const needle of ['@keyframes academyBootRing','rotateY(90deg)','@keyframes academyBootStroke','rotate(90deg)','@keyframes academyBootWrite','steps(15,end)','prefers-reduced-motion:reduce','OPPO Academy MX','Sincronizando tu perfil y progreso…','V16.52','academyBootDismiss'])assert.ok(html.includes(needle),needle);
const light=html.match(/<style id="academy-action-lighting">([\s\S]*?)<\/style>/)[1];
assert.ok(light.includes('rgba(0,168,89,.19)'));
assert.ok(light.includes('rgba(26,210,112,.15)'));
assert.ok(light.includes('rgba(0,111,57,.39)'));
assert.ok(light.includes('#academyAdmin')&&light.includes('[role="button"]')&&light.includes('select'));
assert.ok(html.includes('academy-report-export.js?v=1'),'Excel module kept');
assert.ok(js.includes("typeof window.academyBootDismiss === 'function'"),'Main app wired to splash dismissal');
function harness({reduced=false,background=false}={}){
 let now=0,id=0;
 const queued=new Map(),intervals=[];
 function el(hidden=false){
  const classes=new Set(hidden?['hidden']:[]),attrs=new Map();
  return {hidden:false,inert:false,textContent:'',classList:{add:c=>classes.add(c),remove:c=>classes.delete(c),contains:c=>classes.has(c)},setAttribute:(k,v)=>attrs.set(k,String(v)),getAttribute:k=>attrs.get(k)??null,removeAttribute:k=>attrs.delete(k),getClientRects:()=>classes.has('hidden')?[]:[{}],querySelector:()=>({})};
 }
 const elements={bootSplashOverlay:el(),academyBootTitle:el(),academyBootStatus:el(),academyBootRetry:el(),authScreen:el(true),mainApp:el(true)};
 elements.academyBootRetry.hidden=true;
 const win={matchMedia:()=>({matches:reduced})};
 const context={window:win,document:{hidden:background,getElementById:i=>elements[i],body:{lastElementChild:null,appendChild(){}}},Date:{now:()=>now},getComputedStyle:()=>({visibility:'visible'}),setTimeout:(fn,ms)=>{queued.set(++id,{fn,at:now+ms});return id},clearTimeout:i=>queued.delete(i),setInterval:fn=>intervals.push(fn)};
 vm.runInNewContext(intro[1],context);
 return{win,els:elements,queued,intervals,advance(ms){now+=ms;for(const [k,t] of [...queued])if(t.at<=now){queued.delete(k);t.fn();}},hidden:()=>elements.bootSplashOverlay.classList.contains('hidden')};
}
let h=harness();h.win.academyBootDismiss();h.win.academyBootDismiss();assert.equal(h.queued.size,1);h.advance(1599);assert.equal(h.hidden(),false);h.advance(1);assert.equal(h.hidden(),true);
h=harness();h.advance(1601);h.win.academyBootDismiss();assert.equal(h.hidden(),true);
h=harness({reduced:true});h.win.academyBootDismiss();assert.equal(h.hidden(),true);
h=harness({background:true});h.win.academyBootDismiss();assert.equal(h.hidden(),true);
h=harness();h.win.academyBootDismiss();h.win.academyBootRecovery('Prueba');assert.equal(h.queued.size,0);h.advance(2000);assert.equal(h.hidden(),false);assert.equal(h.els.academyBootRetry.hidden,false);assert.equal(h.els.academyBootTitle.textContent,'No pudimos completar el inicio');
h.win.academyBootReady();h.els.mainApp.classList.remove('hidden');h.intervals.forEach(fn=>fn());assert.equal(h.hidden(),true);
h=harness();h.advance(12001);h.intervals.forEach(fn=>fn());assert.equal(h.els.academyBootRetry.hidden,false);assert.equal(h.hidden(),false);
console.log('OK boot intro: green actions, animation phases, quick/slow load, reduced motion, background, retry cancellation and recovery.');
