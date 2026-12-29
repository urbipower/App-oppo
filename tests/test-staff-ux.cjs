const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync('index.html','utf8'),js=fs.readFileSync('academy-v1652.js','utf8');
const lighting=html.match(/<style id="academy-action-lighting">([\s\S]*?)<\/style>/)[1],staff=html.match(/<style id="academy-staff-ux">([\s\S]*?)<\/style>/)[1];
assert.match(lighting,/body :where\(\.academy-main-nav\) :is\(button,\[role="button"\],input:is\(/);assert.doesNotMatch(lighting,/#view-home/);assert.doesNotMatch(lighting,/body :is\(button/);assert.doesNotMatch(lighting,/select,summary,a\[href\]/);
assert.match(lighting,/:not\(:disabled,\[aria-disabled="true"\]/);assert.match(lighting,/--academy-action-pressed/);assert.match(lighting,/\.academy-main-nav \[data-mainnav\]/);assert.match(lighting,/html\.dark\s*\{/);assert.match(lighting,/prefers-reduced-motion/);
assert.match(staff,/min-height:44px!important/);assert.match(staff,/data-role="supervisor"\] \.am-nav/);assert.match(staff,/z-index:12001!important/);assert.match(html,/id="toastMsg" role="status"/);
const layout=html.match(/<style id="academy-staff-dashboard-layout">([\s\S]*?)<\/style>/)[1];assert.match(layout,/min-width:700px/);assert.match(layout,/repeat\(4,minmax\(0,1fr\)\)/);
for(const css of [lighting,staff,layout]){assert.equal((css.match(/\{/g)||[]).length,(css.match(/\}/g)||[]).length);assert.equal((css.match(/\(/g)||[]).length,(css.match(/\)/g)||[]).length);}
let doc;
class El{
 constructor(tag='div'){this.tagName=tag;this.children=[];this.style={setProperty(k,v){this[k]=v;}};this.dataset={};this.attributes={};this.className='';this.classList={add:(...cs)=>{this.className=[...new Set([...this.className.split(' ').filter(Boolean),...cs])].join(' ');},remove:(...cs)=>{this.className=this.className.split(' ').filter(c=>!cs.includes(c)).join(' ');},contains:c=>this.className.split(' ').includes(c),toggle:(c,on)=>{(on??!this.classList.contains(c))?this.classList.add(c):this.classList.remove(c)}};this.hidden=false;this.disabled=false;this.connected=true;this.value='';this._text='';this.scrollTop=0;this.open=false;}
 get textContent(){return this._text+this.children.map(x=>typeof x==='string'?x:x.textContent).join('');}
 set textContent(v){this.replaceChildren();this._text=String(v??'');}
 append(...xs){for(const x of xs){if(x&&typeof x==='object'){x.parent=this;x.connected=true;}this.children.push(x)}}
 replaceChildren(...xs){for(const x of this.children)if(x&&typeof x==='object'){if(doc?.activeElement&&x.contains(doc.activeElement))doc.activeElement=doc.body;x.connected=false;}this.children=[];this._text='';this.append(...xs)}
 setAttribute(k,v){this.attributes[k]=String(v)}
 getAttribute(k){return this.attributes[k]??null} hasAttribute(k){return k in this.attributes}
 removeAttribute(k){delete this.attributes[k]} addEventListener(){} removeEventListener(){} focus(){doc.activeElement=this;} scrollIntoView(){this.scrolled=true;}
 remove(){this.connected=false;if(this.parent)this.parent.children=this.parent.children.filter(x=>x!==this)}
 contains(x){return this===x||this.children.some(y=>y instanceof El&&y.contains(x));}
 get isConnected(){return this.connected&&(!this.parent||this.parent.isConnected)}
 get options(){return this.children.filter(x=>x.tagName==='option')}
 querySelectorAll(sel){return this.children.flatMap(x=>x instanceof El?[...(x.matches(sel)?[x]:[]),...x.querySelectorAll(sel)]:[])}
 matches(sel){return sel.split(',').some(q=>{q=q.trim();if(q.startsWith('.'))return this.classList.contains(q.slice(1));if(q.startsWith('#'))return this.id===q.slice(1);const m=q.match(/^([a-z]+)?\[([^=\]]+)(?:=["']?([^"'\]]+)["']?)?\]$/);if(m){const value=m[2]==='open'?this.open? '':null:this.getAttribute(m[2]);return (!m[1]||this.tagName===m[1])&&(m[3]?value===m[3]:value!==null);}return this.tagName===q;});}
 querySelector(sel){return this.querySelectorAll(sel)[0]||null}
}
const body=new El('body');doc={body,documentElement:new El('html'),activeElement:body,hidden:false,createElement:t=>new El(t),createElementNS:(_ns,t)=>new El(t),createTextNode:s=>s,getElementById:id=>body.querySelector('#'+id),querySelector:s=>body.querySelector(s),querySelectorAll:s=>body.querySelectorAll(s),addEventListener(){},removeEventListener(){}};
let role='master';const roster=[
 {id:'leader',role:'supervisor',name:'Supervisor ensayo',region:'R9A',active:true,assigned:['p1','p2'],activity:true,progress:true},
 {id:'p1',role:'promoter',last_active:new Date().toLocaleDateString('sv-SE',{timeZone:'America/Mexico_City'}),name:'Promotor grupo bajo',store:'Tienda A',region:'R9A',active:true},
 {id:'p2',role:'promoter',name:'Promotor grupo alto',store:'Tienda A',region:'R9A',active:true},
 {id:'p3',role:'promoter',last_active:new Date().toLocaleDateString('sv-SE',{timeZone:'America/Mexico_City'}),name:'Promotor externo bajo',store:'Tienda B',region:'R9B',active:true}];
const diag=[{id:'p1',score:4,total:15,categories:{Venta:{correct:1,total:4},Equipos:{correct:3,total:11}}},{id:'p2',score:13,total:15,categories:{Venta:{correct:4,total:4},Equipos:{correct:9,total:11}}},{id:'p3',score:3,total:15,categories:{Venta:{correct:1,total:4},Equipos:{correct:2,total:11}}}];
let diagOverride=null;const calls=[],store=new Map(),stash={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v),removeItem:k=>store.delete(k)};
const supabase={createClient(){return {auth:{onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),getSession:async()=>({data:{session:null}}),getUser:async()=>({data:{user:null}})},rpc:async(name,args)=>{
 calls.push({name,args});if(name==='academy_directory')return {data:role==='master'?roster:roster.filter(r=>['p1','p2'].includes(r.id)),error:null};
 if(name==='academy_diag_report_v2')return diagOverride||{data:diag,error:null};
 if(name==='academy_arena_team_results')return {data:{activity:true,progress:true,rows:[]},error:null};
 if(name==='academy_path_sync')return {data:{imported_categories:0},error:null};
 return {data:[],error:null};
 },from(){const q={select(){return q},eq(){return q},in(){return q},then(a,b){return Promise.resolve({data:[],error:null}).then(a,b)}};return q}}}};
const ctx={document:doc,navigator:{onLine:true},location:{href:'https://urbipower.github.io/App-oppo/'},history:{replaceState(){},pushState(){}},localStorage:stash,sessionStorage:stash,URL,URLSearchParams,Date,Math,console,performance,crypto:require('node:crypto').webcrypto,screen:{width:390,height:844},setInterval:()=>100,clearInterval(){},setTimeout,clearTimeout,requestAnimationFrame:()=>100,cancelAnimationFrame(){},addEventListener(){},matchMedia:()=>({matches:false,addEventListener(){}}),academyBootReady(){},supabase,confirm:()=>true};ctx.window=ctx;vm.createContext(ctx);const run=x=>vm.runInContext(x,ctx);run(js);
const flush=()=>new Promise(r=>setTimeout(r,15));
const panel=()=>doc.getElementById('academyAdmin');
async function login(r){role=r;run("state.user=defaultUserData({name:'Test',store:'Demo',email:'test@example.invalid',starterOllie:'rana'});academyEpoch++;academyVerifiedAccess={id:'leader',email:state.user.email,epoch:academyEpoch,role:"+JSON.stringify(r)+"}");await run("academyPanel("+JSON.stringify(r)+")");await flush();}
const byKey=(p,key)=>p.querySelector('[data-staff-focus-key="'+key+'"]');
function checkLayout(p){
 const root=p.querySelector('.am-body'),children=root.children;
 const ordered=['am-dashboard-overview','am-dashboard-attention','am-dashboard-charts','am-dashboard-workbench'];
 const indices=ordered.map(c=>children.findIndex(x=>x.classList.contains(c)));
 assert.ok(indices.every((n,i)=>n>=0&&(!i||n>indices[i-1])));
 assert.equal(p.querySelector('.am-dashboard-overview').querySelectorAll('.am-mini-stat').length,4);
 const tiles=p.querySelector('.am-dashboard-modules').querySelectorAll('.am-summary-tile');
 assert.equal(tiles.length,5);
 assert.deepEqual(tiles.map(x=>x.querySelector('strong').textContent).sort(),['Arena','Camino del Máster','Contrarreloj','Diagnóstico','Simulaciones'].sort());
 assert.ok(tiles.every(x=>x.getAttribute('aria-label')&&x.querySelector('.am-summary-info')));
 assert.ok(p.querySelector('.am-dashboard-workbench').contains(p.querySelector('.am-team-summary-section')));
 const chart=p.querySelector('.am-dashboard-charts');assert.equal(chart.querySelectorAll('.am-visual-card').length,2);
}

(async()=>{
 await login('master');let p=panel();assert.equal(p.dataset.role,'master');checkLayout(p);
 assert.equal(p.querySelector('.am-nav').querySelectorAll('button').length,4);
 assert.match(byKey(p,'reinforcement').textContent,/2 promotores con prioridad/);
 assert.match(byKey(p,'assignment').textContent,/1 sin equipo/);
 assert.ok(p.querySelector('.am-visual-grid'));assert.ok(p.querySelector('[class=am-visual-line]'));
 assert.equal(p.querySelector('.am-visual-headline').querySelector('strong').textContent,'2');
 assert.equal(p.querySelector('.am-visual-bars').querySelectorAll('.am-visual-column').length,5);
 assert.equal(run("academyChartActivity([{last_active:'2026-12-28'},{last_active:'2026-12-10'},{last_active:'2026-11-01'},{last_active:'2026-12-31'},{last_active:null}],new Date('2026-12-28T16:00:00Z')).within"),2);
 assert.equal(run("academyChartCategory({categories:{Venta:{correct:0,total:4}}},'Venta').hits"),0);
 assert.equal(run("academyChartCategory({categories:{Venta:{correct:null,total:4}}},'Venta')"),null);
 byKey(p,'reinforcement').focus();byKey(p,'reinforcement').onclick();let fold=p.querySelector('[data-academy-priority]');assert.ok(fold.open);assert.equal(p.querySelector('.am-nav').querySelector('[aria-current=page]').getAttribute('aria-label'),'Resultados');assert.equal(doc.activeElement,fold.querySelector('summary'));assert.match(fold.textContent,/Promotor externo bajo/i);assert.match(p.querySelector('.am-visual-heatmap').textContent,/Promotor externo bajo/i);assert.ok(p.querySelector('.am-diagnostic-charts').contains(p.querySelector('.am-diagnostic-level')));assert.ok(p.querySelector('.am-diagnostic-top').contains(fold));
 await login('supervisor');p=panel();assert.equal(p.dataset.role,'supervisor');checkLayout(p);assert.equal(p.querySelector('.am-nav').querySelectorAll('button').length,3);
 assert.match(byKey(p,'reinforcement').textContent,/1 promotor con prioridad/);assert.match(byKey(p,'assignment').textContent,/Asignar a mi grupo/);assert.doesNotMatch(p.textContent,/Promotor externo bajo/i);assert.doesNotMatch(p.textContent,/Gestionar supervisor/);assert.ok(p.querySelector('.am-dashboard-attention').contains(byKey(p,'reinforcement')));assert.ok(p.querySelector('.am-dashboard-workbench').contains(p.querySelector('.am-team-summary-section')));
 assert.equal(p.querySelector('.am-visual-headline').querySelector('strong').textContent,'1');
 byKey(p,'reinforcement').onclick();fold=p.querySelector('[data-academy-priority]');assert.ok(fold.open);assert.match(fold.textContent,/Promotor grupo bajo/i);assert.doesNotMatch(fold.textContent,/Promotor externo bajo/i);assert.doesNotMatch(p.querySelector('.am-visual-heatmap').textContent,/Promotor externo bajo/i);
 // Pending report resolves while the user is inspecting the fold: preserve the open state and focus.
 let resolve;diagOverride=new Promise(r=>resolve=r);
 await run("academyPanel('supervisor')");p=panel();assert.match(byKey(p,'reinforcement').textContent,/Consultando evaluaciones/);
 byKey(p,'reinforcement').onclick();fold=p.querySelector('[data-academy-priority]');assert.ok(fold.open);fold.querySelector('summary').focus();p.scrollTop=145;
 resolve({data:diag,error:null});await flush();fold=p.querySelector('[data-academy-priority]');assert.ok(fold.open);assert.equal(doc.activeElement,fold.querySelector('summary'));assert.equal(p.scrollTop,145);assert.match(fold.textContent,/Promotor grupo bajo/i);assert.doesNotMatch(fold.textContent,/Promotor externo bajo/i);
 diagOverride=null;
 // Unauthorized entry still cannot switch to the Master panel.
 await run("academyPanel('master')");assert.equal(panel().dataset.role,'supervisor');
 // The Excel action is independent of diagnostic availability and uses the verified staff role.
 let mounted=null,closed=0;
 ctx.AcademyReports={mount(args){mounted=args;return ()=>{closed++;};}};
 p=panel();let exportControl=p.querySelectorAll('button').find(b=>b.textContent==='↓ Reportes Excel');assert.ok(exportControl&&!exportControl.disabled&&!exportControl.hidden);exportControl.onclick();
 assert.equal(p.dataset.activeView,'Exportar');assert.equal(mounted.role,'supervisor');assert.equal(mounted.id,'leader');assert.ok(mounted.isCurrent());
 p.querySelector('.am-nav').querySelector('[aria-label="Resumen"]').onclick();assert.equal(closed,1);assert.equal(mounted.isCurrent(),false);
 await login('master');p=panel();exportControl=p.querySelectorAll('button').find(b=>b.textContent==='↓ Reportes Excel');assert.ok(exportControl&&!exportControl.disabled&&!exportControl.hidden);exportControl.onclick();
 assert.equal(mounted.role,'master');assert.equal(p.dataset.activeView,'Exportar');

 console.log('PASS: shared action surfaces and staff UX; Master/Supervisor navigation, scoped priorities, direct access, focus and scroll during report redraw (synthetic data).');
})().catch(e=>{console.error(e);process.exit(1)});
