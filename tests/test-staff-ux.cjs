const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync('index.html','utf8'),js=fs.readFileSync('academy-v1652.js','utf8');
const lighting=html.match(/<style id="academy-action-lighting">([\s\S]*?)<\/style>/)[1],staff=html.match(/<style id="academy-staff-ux">([\s\S]*?)<\/style>/)[1];
assert.match(lighting,/body :where\(\.academy-main-nav\) :is\(button,\[role="button"\],input:is\(/);assert.doesNotMatch(lighting,/#view-home/);assert.doesNotMatch(lighting,/body :is\(button/);assert.doesNotMatch(lighting,/select,summary,a\[href\]/);
assert.match(lighting,/:not\(:disabled,\[aria-disabled="true"\]/);assert.match(lighting,/--academy-action-pressed/);assert.match(lighting,/\.academy-main-nav \[data-mainnav\]/);assert.match(lighting,/html\.dark\s*\{/);assert.match(lighting,/prefers-reduced-motion/);
assert.match(staff,/min-height:44px!important/);assert.match(staff,/data-role="supervisor"\] \.am-nav/);assert.match(staff,/z-index:12001!important/);assert.match(html,/id="toastMsg" role="status"/);
const layout=html.match(/<style id="academy-staff-dashboard-layout">([\s\S]*?)<\/style>/)[1];assert.match(layout,/min-width:700px/);assert.match(layout,/repeat\(4,minmax\(0,1fr\)\)/);
const attentionCss=html.match(/<style id="academy-staff-attention">([\s\S]*?)<\/style>/)[1];assert.match(attentionCss,/am-attention-person/);
const workspaceCss=html.match(/<style id="academy-staff-workspace">([\s\S]*?)<\/style>/)[1];assert.match(workspaceCss,/am-staff-record-grid/);assert.match(workspaceCss,/am-staff-export-block/);
for(const css of [lighting,staff,layout,attentionCss,workspaceCss]){assert.equal((css.match(/\{/g)||[]).length,(css.match(/\}/g)||[]).length);assert.equal((css.match(/\(/g)||[]).length,(css.match(/\)/g)||[]).length);}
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
 get parentElement(){return this.parent||null;}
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
let diagOverride=null,currentOverride=null,planRows=[],newPlanEvidence=false;const calls=[],store=new Map(),stash={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v),removeItem:k=>store.delete(k)};
const supabase={createClient(){return {auth:{onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),getSession:async()=>({data:{session:null}}),getUser:async()=>({data:{user:null}})},rpc:async(name,args)=>{
 calls.push({name,args});if(name==='academy_directory')return {data:role==='master'?roster:roster.filter(r=>['p1','p2'].includes(r.id)),error:null};
 if(name==='academy_diag_report_v2')return diagOverride||{data:diag,error:null};
 if(name==='academy_staff_current_v1')return {data:currentOverride||[],error:null};
 if(name==='academy_coaching_plan_list_v1'){
  if(newPlanEvidence)for(const p of planRows)if(p.status==='done'){p.status='verified';p.verified_score=82;p.verified_at='2026-12-31T12:00:00Z';}
  return {data:planRows.map(p=>({...p})),error:null};
 }
 if(name==='academy_coaching_plan_action_v1'){
  let p=planRows.find(p=>p.uid===args.p_uid&&p.area===args.p_area);
  if(args.p_action==='create'){p={id:'synthetic-plan',uid:args.p_uid,area:args.p_area,status:'pending',baseline:35,due_at:'2027-01-07T12:00:00Z'};planRows.push(p);}
  else if(args.p_action==='start')p.status='in_progress';
  else if(args.p_action==='complete')p.status='done';
  return {data:{...p},error:null};
 }
 if(name==='academy_cr_staff_report')return {data:[{uid:'p2',questions:20,correct:11,rounds:2},{uid:'p3',questions:10,correct:1},{uid:'unauthorized',questions:20,correct:0}],error:null};
 if(name==='academy_practice_report')return {data:[{id:'p2',mode:'cliente_dificil',assessed:2,attempts:2,average:56,latest_grade:56,wins:1},{id:'p1',mode:'cliente_dificil',assessed:0,attempts:2,average:0,wins:0}],error:null};
 if(name==='academy_arena_team_results')return {data:{activity:true,progress:true,rows:[{id:'p2',name:'Promotor grupo alto',played:1,total:4,correct:0,practice:{total:5,correct:3}},{id:'p3',name:'Promotor externo bajo',played:2,total:20,correct:2},{id:'unauthorized',name:'Cuenta ajena',total:20,correct:0}]},error:null};
 if(name==='academy_engine_staff_scope')return {data:{count:2,started:1,finished:0,rows:[{uid:'p2',steps:4,started_at:'2026-12-01'}]},error:null};
 if(name==='academy_arena_supervisor_stats')return {data:[{id:'leader',name:'Supervisor ensayo',matches:2,pending:1,finished:1,active:true,enabled:true}],error:null};
 if(name==='academy_arena_rank')return {data:{rows:[]},error:null};
 if(name==='academy_available_promoters')return {data:[],error:null};
 if(name==='oli_master_summary')return {data:{consultas:0,usuarios:0,valoraciones:0,mejorar:0,utiles:0,ia:0,local:0,por_usuario:[],preguntas:[]},error:null};
 if(name==='academy_path_sync')return {data:{imported_categories:0},error:null};
 return {data:[],error:null};
 },from(){const q={select(){return q},eq(){return q},in(){return q},gte(){return q},order(){return q},range(){return q},ilike(){return q},then(a,b){return Promise.resolve({data:[],count:0,error:null}).then(a,b)}};return q}}}};
const ctx={document:doc,navigator:{onLine:true},location:{href:'https://urbipower.github.io/App-oppo/'},history:{replaceState(){},pushState(){}},localStorage:stash,sessionStorage:stash,URL,URLSearchParams,Date,Math,console,performance,crypto:require('node:crypto').webcrypto,screen:{width:390,height:844},setInterval:()=>100,clearInterval(){},setTimeout,clearTimeout,requestAnimationFrame:()=>100,cancelAnimationFrame(){},addEventListener(){},matchMedia:()=>({matches:false,addEventListener(){}}),academyBootReady(){},supabase,confirm:()=>true};ctx.window=ctx;vm.createContext(ctx);const run=x=>vm.runInContext(x,ctx);run(js);
const flush=()=>new Promise(r=>setTimeout(r,15));
const panel=()=>doc.getElementById('academyAdmin');
async function login(r,view='Inicio'){role=r;run("state.user=defaultUserData({name:'Test',store:'Demo',email:'test@example.invalid',starterOllie:'rana'});academyEpoch++;academyVerifiedAccess={id:'leader',email:state.user.email,epoch:academyEpoch,role:"+JSON.stringify(r)+"}");await run("academyPanel("+JSON.stringify(r)+","+JSON.stringify(view)+")");await flush();}
const byKey=(p,key)=>p.querySelector('[data-staff-focus-key="'+key+'"]');
function checkLayout(p){
 const root=p.querySelector('.am-body'),children=root.children;
 const ordered=['am-dashboard-attention','am-dashboard-overview','am-dashboard-charts','am-dashboard-workbench'];
 const indices=ordered.map(c=>children.findIndex(x=>x.classList.contains(c)));
 assert.ok(indices.every((n,i)=>n>=0&&(!i||n>indices[i-1])));
 assert.equal(p.querySelector('.am-dashboard-overview').querySelectorAll('.am-mini-stat').length,4);
 const tiles=p.querySelector('.am-dashboard-modules').querySelectorAll('.am-summary-tile');
 assert.equal(tiles.length,5);
 assert.deepEqual(tiles.map(x=>x.querySelector('strong').textContent).sort(),['Arena','Camino del Máster','Contrarreloj','Diagnóstico','Simulaciones'].sort());
 assert.ok(tiles.every(x=>x.getAttribute('aria-label')&&x.querySelector('.am-summary-info')));
 assert.ok(p.querySelector('.am-dashboard-workbench').contains(p.querySelector('.am-team-summary-section')));
 const chart=p.querySelector('.am-dashboard-charts');assert.equal(chart.querySelectorAll('.am-visual-card').length,2);
 const attention=p.querySelector('.am-dashboard-attention');assert.match(attention.textContent,/Promotores que necesitan atención/);assert.ok(attention.querySelector('.am-attention-list'));assert.ok(attention.querySelector('.am-attention-focus'));assert.doesNotMatch(attention.textContent,/unauthorized/);

}

// Ranking is one leaderboard: role is neither a filter nor a grouping.
const rankCode=js.slice(js.indexOf('function arenaRankRows('),js.indexOf('async function arenaHistory('));
assert.doesNotMatch(rankCode,/Filtrar por perfil|Todos los perfiles|role\.value|role\.onchange/);
assert.match(rankCode,/r\.detail_allowed/);
assert.match(rankCode,/Buscar participante/);
assert.match(rankCode,/r\.position/);
(async()=>{
 await login('master');let p=panel();assert.equal(p.dataset.role,'master');checkLayout(p);
 assert.equal(p.querySelector('.am-nav').querySelectorAll('button').length,4);
 let coaching=p.querySelector('.am-attention-list');assert.equal(coaching.querySelectorAll('.am-attention-person').length,3);
 const masterRows=coaching.querySelectorAll('.am-attention-person');
 assert.match(masterRows[0].textContent,/Promotor externo bajo/i);assert.match(masterRows[1].textContent,/Promotor grupo bajo/i);assert.match(masterRows[2].textContent,/Promotor grupo alto/i);
 assert.match(masterRows[2].textContent,/Contrarreloj 55%/);assert.match(masterRows[2].textContent,/Simulaciones 56%/);assert.doesNotMatch(masterRows[2].textContent,/Arena/);
 assert.doesNotMatch(masterRows[1].textContent,/Simulaciones 0%/);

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
 coaching=p.querySelector('.am-attention-list');assert.equal(coaching.querySelectorAll('.am-attention-person').length,2);assert.doesNotMatch(coaching.textContent,/Promotor externo/i);
 const area=byKey(p,'attention-area');area.value='contrarreloj';area.onchange();coaching=p.querySelector('.am-attention-list');assert.equal(coaching.querySelectorAll('.am-attention-person').length,1);assert.match(coaching.textContent,/Promotor grupo alto/i);area.value='all';area.onchange();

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
 assert.equal(p.dataset.activeView,'Exportar');assert.equal(mounted.role,'supervisor');assert.equal(mounted.id,'leader');assert.ok(mounted.isCurrent());assert.ok(mounted.host.classList.contains('am-staff-export-block'));
 p.querySelector('.am-nav').querySelector('[aria-label="Resumen"]').onclick();assert.equal(closed,1);assert.equal(mounted.isCurrent(),false);
 await login('master');p=panel();exportControl=p.querySelectorAll('button').find(b=>b.textContent==='↓ Reportes Excel');assert.ok(exportControl&&!exportControl.disabled&&!exportControl.hidden);exportControl.onclick();
 assert.equal(mounted.role,'master');assert.equal(p.dataset.activeView,'Exportar');

 // Open every main staff route and the commonly used drill-downs under the verified role.
 function assertWorkspace(expected){const root=panel().querySelector('.am-staff-workspace');assert.ok(root);assert.equal(root.dataset.staffView,expected);assert.doesNotMatch(root.textContent,/No se pudo mostrar esta vista/);return root;}
 const clickLabel=(root,label)=>{const b=root.querySelectorAll('button').find(x=>x.textContent.trim()===label);assert.ok(b,'Missing '+label);b.onclick();};
 for(const r of ['master','supervisor']){
  await login(r,'Rendimiento');let view=assertWorkspace('Rendimiento');assert.ok(view.querySelector('.am-staff-record-grid'));const cards=view.querySelectorAll('.am-staff-result-person');assert.equal(cards.length,r==='master'?3:2);assert.equal(cards[0].querySelectorAll('.am-staff-metric-button').length,5);assert.match(cards[0].textContent,/Prioridad alta/);
  if(r==='supervisor')assert.doesNotMatch(view.textContent,/Promotor externo bajo/i);
  const filter=byKey(panel(),'staff-performance-severity');filter.value='medium';filter.onchange();assert.equal(view.querySelectorAll('.am-staff-result-person').length,1);assert.match(view.textContent,/Promotor grupo alto/i);
  byKey(panel(),'staff-result:p2').onclick();await flush();view=assertWorkspace('Expediente');assert.match(view.textContent,/Prioridad de reforzamiento/);assert.match(view.textContent,/Contrarreloj 55%/);
  await login(r,'Pruebas');view=assertWorkspace('Pruebas');assert.ok(view.querySelector('.am-staff-priority-block'));clickLabel(view,'Contrarreloj');await flush();assert.match(view.textContent,/Promotores que necesitan refuerzo/);if(r==='supervisor')assert.doesNotMatch(view.textContent,/Promotor externo bajo/i);
  clickLabel(view,'Camino del Máster');await flush();assert.match(view.textContent,/Seguimiento de misiones/);
  clickLabel(view,'Simulaciones');await flush();assert.match(view.textContent,/Prioridad de acompañamiento/);assert.match(view.textContent,/Promotor grupo alto/i);
  clickLabel(view,'Arena · Conquista');await flush();view=assertWorkspace('ArenaResultados');assert.match(view.textContent,/Resultados individuales/);if(r==='supervisor')assert.doesNotMatch(view.textContent,/Cuenta ajena|Promotor externo bajo/i);
  await login(r,'Directorio');view=assertWorkspace('Directorio');assert.ok(view.querySelector('.am-staff-filter-block'));assert.ok(view.querySelector('.am-staff-record-block'));if(r==='supervisor')assert.doesNotMatch(view.textContent,/Promotor externo bajo|Supervisor ensayo/i);
  clickLabel(view,'Sin asignar');await flush();view=assertWorkspace('Disponibles');assert.ok(view.querySelector('.am-staff-filter-block'));assert.ok(view.querySelector('.am-staff-record-block'));
 }
 await login('master','Gestión');let view=assertWorkspace('Gestión');assert.match(view.textContent,/Supervisores y sus equipos/);clickLabel(view,'Supervisor Ensayo');await flush();view=assertWorkspace('Equipo');assert.match(view.textContent,/Promotores que necesitan atención/);assert.doesNotMatch(view.textContent,/Promotor externo bajo/i);
 clickLabel(view,'Editar equipo');await flush();view=assertWorkspace('EditarEquipo');assert.match(view.textContent,/Supervisor y permisos/);assert.match(view.textContent,/Miembros actuales/);assert.match(view.textContent,/Guardar equipo/);
 await login('master','Directorio');view=assertWorkspace('Directorio');const manage=view.querySelectorAll('button').find(b=>b.textContent==='Gestionar'&&b.parent?.textContent.includes('Promotor'));assert.ok(manage);manage.onclick();view=assertWorkspace('GestionarPersona');assert.match(view.textContent,/Cuenta y permisos/);clickLabel(view,'Editar perfil');view=assertWorkspace('EditarPerfil');assert.match(view.textContent,/Ubicación y tienda/);assert.match(view.textContent,/Guardar cambios/);
 await login('master','Herramientas');view=assertWorkspace('Herramientas');assert.equal(view.querySelectorAll('.am-staff-tool').length,3);
 await login('master','Evaluación');view=assertWorkspace('Evaluación');assert.match(view.textContent,/Vista previa del diagnóstico aplicado/);
 await login('master','Ollie');view=assertWorkspace('Ollie');assert.match(view.textContent,/Necesitan mejorar/);assert.ok(view.querySelector('.am-staff-inline-filters'));
 await login('master','Supervisores');view=assertWorkspace('Supervisores');assert.match(view.textContent,/Retos pendientes de seguimiento/);
 await login('master','Mejoras');view=assertWorkspace('Mejoras');assert.match(view.textContent,/Sin revisar/);assert.match(view.textContent,/Bandeja de comentarios/);clickLabel(view,'Revisados');await flush();assert.ok(view.querySelector('[aria-pressed="true"]'));
 // A weak historical average must not trump two recent good attempts. A different low
 // activity can still require coaching, and scope cannot be broadened by a snapshot.
 currentOverride=[
  {uid:'p1',general:{score:79,baseline:27,delta:52,coverage:5},metrics:{},topics:{Venta:{score:80,baseline:25,delta:55,total:10,baseline_total:4},Equipos:{score:80,baseline:27,delta:53,total:10,baseline_total:11}},bonus_xp:500},
  {uid:'p2',general:{score:55,baseline:87,delta:-32,coverage:5},metrics:{cr:{correct:70,total:100,score:35,n:2,delta:-50},cliente_dificil:{correct:170,total:200,n:3,score:85,recovered:true}},topics:{Venta:{score:43,baseline:100,delta:-57,total:10,baseline_total:4}}},
  {uid:'p3',metrics:{cr:{correct:1,total:10}},topics:{}}
 ];
 await login('supervisor');p=panel();coaching=p.querySelector('.am-attention-list');
 assert.match(coaching.textContent,/Promotor grupo alto/i);assert.match(coaching.textContent,/Contrarreloj 35%/);
 assert.doesNotMatch(coaching.textContent,/Simulaciones 56%|Promotor grupo bajo|Promotor externo/i);
 assert.match(p.querySelector('.am-attention-counts').textContent,/Con mejora reciente/);
 assert.match(coaching.textContent,/Venta 43%/);assert.match(p.querySelector('.am-attention-counts').textContent,/Con descenso/);
 currentOverride=null;
 // 300 synthetic promoters: the visible coaching list stays bounded, missing diagnostics are separate.
 for(let i=0;i<297;i++){const id='scale-'+i;roster.push({id,role:'promoter',name:'Promotor prueba '+i,region:'R9B',active:true});if(i<290)diag.push({id,score:4,total:15,categories:{Venta:{correct:1,total:4}}});}
 await login('master');p=panel();const attention=p.querySelector('.am-dashboard-attention');
 assert.equal(attention.querySelector('.am-attention-total').textContent,'293');
 assert.equal(attention.querySelector('.am-attention-list').querySelectorAll('.am-attention-person').length,4);
 assert.match(attention.querySelector('.am-attention-counts').textContent,/7Sin diagnóstico/);
 const next=attention.querySelector('[aria-label="Página siguiente"]');assert.ok(next&&!next.disabled);next.onclick();
 assert.match(attention.querySelector('.am-page-info').textContent,/5–8 de 293/);
 const severity=byKey(p,'attention-severity');severity.value='medium';severity.onchange();
 assert.equal(attention.querySelector('.am-attention-list').querySelectorAll('.am-attention-person').length,1);
 assert.match(attention.querySelector('.am-attention-list').textContent,/Promotor grupo alto/i);



 // Scoped coaching workflow: actionable steps, group recommendation and persistent transitions.
 const a='10000000-0000-4000-8000-000000000001',b='10000000-0000-4000-8000-000000000002';
 roster.splice(0,roster.length,{id:a,role:'promoter',name:'Coaching Uno',active:true},{id:b,role:'promoter',name:'Coaching Dos',active:true});
 diag.splice(0,diag.length);
 currentOverride=[a,b].map(uid=>({uid,general:{score:35,coverage:3},topics:{Venta:{score:35,total:10,baseline_total:5}},metrics:{}}));
 planRows=[{id:'outsider',uid:'10000000-0000-4000-8000-000000000099',area:'Venta',status:'pending',baseline:5}];
 await login('master');p=panel();assert.match(p.textContent,/Capacitación grupal sugerida · 2 promotores/);
 assert.ok(p.querySelector('.am-coaching-overview'));assert.doesNotMatch(p.textContent,/outsider/);
 byKey(p,'plan:'+a).onclick();await flush();
 assert.match(p.textContent,/Plan de acompañamiento inteligente/);assert.match(p.textContent,/Cómo trabajarlo/);
 const getAction=()=>byKey(panel(),'coaching:'+a+':Venta');
 assert.equal(getAction().textContent,'Registrar plan');assert.equal(getAction().disabled,false);
 getAction().onclick();await flush();assert.equal(getAction().textContent,'Iniciar acompañamiento');
 getAction().onclick();await flush();assert.equal(getAction().textContent,'Marcar actividad realizada');
 getAction().onclick();await flush();assert.match(panel().textContent,/Esperando nueva evidencia/);
 assert.equal(planRows.find(p=>p.uid===a).status,'done');
 newPlanEvidence=true;currentOverride=[{uid:a,general:{score:82,coverage:3},topics:{Venta:{score:82,total:10,baseline_total:5}},metrics:{}},currentOverride[1]];
 await login('master','Rendimiento');p=panel();byKey(p,'staff-result:'+a).onclick();await flush();
 assert.match(panel().textContent,/Mejoras comprobadas/);assert.match(panel().textContent,/35% → 82%/);
 assert.equal(planRows.find(p=>p.uid===a).status,'verified');

 console.log('PASS: all staff tabs, priority and metric cards, search and filters, nested editors, scope, Excel mount and cleanup, focus, report redraw, 300 synthetic profiles.');
})().catch(e=>{console.error(e);process.exit(1)});
