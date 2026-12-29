/* OPPO Academy: scoped Excel exports. No third-party dependencies or new database permissions. */
(function (root) {
 'use strict';
 const CATEGORIES=['Venta','Equipos','Tecnología','ColorOS','Competencia'];
 const SOURCES=[['diag','Diagnóstico'],['cr','Contrarreloj (30 días)'],['quest','Retos anteriores'],['engine','Camino del Máster'],['practice','Simulaciones'],['arena','Arena']];
 const METRICS=[['general','Diagnóstico general'],...CATEGORIES.map(c=>[c,c]),['cr','Contrarreloj'],['engine','Camino del Máster'],['practice','Simulaciones'],['arena','Arena online']];
 const BANDS=[['all','Todos'],['red','Rojo · menos de 60%'],['amber','Amarillo · 60–79%'],['green','Verde · 80–100%'],['missing','Sin resultado'],['priority','Prioridad de refuerzo']];
 const STATUS={ok:'Disponible',unavailable:'No disponible',restricted:'Sin permiso'};
 const MIME='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
 const plain=v=>v==null?'':String(v);
 const finite=v=>v===null||v===undefined||v===''||typeof v==='boolean'||!Number.isFinite(Number(v))?null:Number(v);
 const count=v=>{const n=finite(v);return Number.isInteger(n)&&n>=0?n:null;};
 function fraction(c,t){const a=count(c),b=count(t);return a===null||b===null||b<=0||a>b?null:Math.round(a*100/b);}
 function grade(v){const n=finite(v);return n===null||n<0||n>100?null:Math.round(n);}
 const band=n=>n===null||n===undefined?'missing':n<60?'red':n<80?'amber':'green';
 const diagnosticLevel=d=>{if(fraction(d?.score,d?.total)===null)return '';const n=Number(d.score)/Number(d.total);return n<=4/15?'A1':n<=7/15?'A2':n<=10/15?'A3':n<=13/15?'A4':'A5';};
 const bandText=n=>({red:'Rojo',amber:'Amarillo',green:'Verde',missing:'Sin resultado'})[band(n)];
 const fold=v=>plain(v).normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().trim();
 const textDate=v=>v&&Number.isFinite(Date.parse(v))?new Date(v).toISOString().slice(0,10):'';
 const toArray=v=>{if(typeof v==='string')v=JSON.parse(v);if(!Array.isArray(v)||v.some(x=>!x||typeof x!=='object'))throw Error('Formato de reporte no válido');return v;};
 const toObject=v=>{if(typeof v==='string')v=JSON.parse(v);if(!v||typeof v!=='object'||Array.isArray(v))throw Error('Formato de reporte no válido');return v;};
 function permittedPeople(directory){const unique=new Map();for(const r of toArray(directory))if(r.role==='promoter'&&typeof r.id==='string'&&r.id)unique.set(r.id,r);return [...unique.values()];}
 const sameIds=(a,b)=>{const ids=new Set(b.map(x=>x.id));return a.length===ids.size&&a.every(x=>ids.has(x.id));};
 function assertActor(actor,role,id){if(!actor||actor.id!==id||actor.role!==role||!['master','supervisor'].includes(role))throw Error('Tu sesión o tus permisos cambiaron. Vuelve a abrir el reporte.');}
 function validScope(isCurrent){if(!isCurrent())throw Error('El reporte ya no pertenece a la sesión activa.');}
 function partition(rows,ids,key){const byId=new Map();for(const r of rows){const id=plain(r[key]);if(!ids.has(id))continue;if(!byId.has(id))byId.set(id,[]);byId.get(id).push(r);}return byId;}
 function diagnosticHistory(rows){return (rows||[]).filter(x=>fraction(x.score,x.total)!==null).sort((a,b)=>(Date.parse(b.finished)||0)-(Date.parse(a.finished)||0)||(count(b.bank_version)||0)-(count(a.bank_version)||0));}
 function catMetric(d,c){const r=d?.categories?.[c];const correct=count(r?.correct),total=count(r?.total);return {correct,total,score:fraction(correct,total)};}
 function sumKnown(rows,key){const ns=rows.map(r=>count(r[key])).filter(n=>n!==null);return ns.length?ns.reduce((a,b)=>a+b,0):null;}
 function practiceAverage(rows){let sum=0,total=0;for(const r of rows){const n=count(r.assessed),g=finite(r.average);if(n&&g!==null&&g>=0&&g<=100){sum+=g*n;total+=n;}}return total?Math.round(sum/total):null;}
 function roleOwners(directory){const m=new Map();for(const s of directory)if(s.role==='supervisor'&&Array.isArray(s.assigned))for(const id of s.assigned)if(!m.has(String(id)))m.set(String(id),{id:s.id,name:plain(s.name||s.email||'Supervisor')});return m;}
 function makeRows(directory,results,role){
  const people=permittedPeople(directory),ids=new Set(people.map(x=>x.id)),owners=role==='master'?roleOwners(directory):new Map();
  const diag=partition(results.diag.data||[],ids,'id'),cr=partition(results.cr.data||[],ids,'uid'),quest=partition(results.quest.data||[],ids,'uid'),engine=partition(results.engine.data||[],ids,'uid'),practice=partition(results.practice.data||[],ids,'id'),arena=partition(results.arena.data?.rows||[],ids,'id');
  return people.map(original=>{
   const permissions=results.arena.data||{};
   const person=role==='supervisor'?{...original,...(permissions.progress===false?{xp:null,courses:null}:{}),...(permissions.activity===false?{last_active:null}:{})}:original;
   const evaluations=diagnosticHistory(diag.get(person.id)),d=evaluations[0]||null,c=cr.get(person.id)?.[0]||null,q=quest.get(person.id)?.[0]||null,e=engine.get(person.id)?.[0]||null,p=practice.get(person.id)||[],rawArena=arena.get(person.id)?.[0]||null;
   const a=rawArena?{...rawArena,...(permissions.activity===false?{played:null,wins:null,losses:null,draws:null,last:null}:{}),...(permissions.progress===false?{correct:null,total:null,topics:[]}:{}),practice:{...rawArena.practice,...(permissions.activity===false?{played:null,wins:null,losses:null,draws:null,abandoned:null}:{}),...(permissions.progress===false?{correct:null,total:null}:{})}}:null;
   const general=fraction(d?.score,d?.total),cats=Object.fromEntries(CATEGORIES.map(k=>[k,catMetric(d,k)])),step=count(e?.steps),avg=practiceAverage(p);
   return {person,owner:owners.get(person.id)||null,diag:d,evaluations,categories:cats,cr:c,quest:q,engine:e,practice:p,arena:a,
    scores:{general,...Object.fromEntries(CATEGORIES.map(k=>[k,cats[k].score])),cr:fraction(c?.correct,c?.questions),engine:e?.started_at&&step!==null?fraction(step,20):null,practice:avg,arena:fraction(a?.correct,a?.total)},
    priority:general!==null&&(general<=47||(cats.Venta.score!==null&&cats.Venta.score<60))};
  });
 }
 async function loadSnapshot(api,{role,id,isCurrent=()=>true}){
  validScope(isCurrent);assertActor(await api.actor(),role,id);validScope(isCurrent);
  const first=toArray(await api.directory()),people=permittedPeople(first),ids=people.map(x=>x.id);validScope(isCurrent);
  const reqs={
   diag:()=>api.diagnostic(),cr:()=>api.rpc('academy_cr_staff_report'),quest:()=>api.rpc('academy_quest_staff_report'),
   engine:()=>ids.length?api.rpc('academy_engine_staff_brief',{p_ids:ids}):[],practice:()=>api.rpc('academy_practice_report'),arena:()=>api.rpc('academy_arena_team_results',{p_supervisor:null})
  };
  const results={};
  await Promise.all(Object.entries(reqs).map(async ([key,fn])=>{
   try{const raw=await fn(),data=key==='arena'?toObject(raw):toArray(raw);if(key==='arena'){data.rows=toArray(data.rows);if(typeof data.activity!=='boolean'||typeof data.progress!=='boolean')throw Error('Permisos no disponibles');}results[key]={state:'ok',data};}
   catch(e){results[key]={state:String(e?.code||'')==='42501'?'restricted':'unavailable',data:key==='arena'?{rows:[],activity:null,progress:null}:[]};}
  }));
  validScope(isCurrent);
  const [actor,finalDir]=await Promise.all([api.actor(),api.directory()]);assertActor(actor,role,id);validScope(isCurrent);
  const final=toArray(finalDir),finalPeople=permittedPeople(final);
  if(!sameIds(people,finalPeople))throw Error('El equipo o directorio cambió durante la consulta. Actualiza los datos antes de exportar.');
  // Arena exposes the supervisor's own explicit progress/activity permissions. The other RPCs enforce them independently.
  if(role==='supervisor'&&results.arena.state==='ok'&&results.arena.data.progress===false)
   for(const key of ['diag','cr','quest','engine','practice'])results[key]={state:'restricted',data:[]};
  if(role==='supervisor'&&results.arena.state==='ok'&&results.arena.data.activity===false&&results.arena.data.progress===false)results.arena={state:'restricted',data:{rows:[],activity:false,progress:false}};
  const rows=makeRows(final,results,role);
  return {role,actorId:id,rows,results:Object.fromEntries(SOURCES.map(([k])=>[k,results[k].state])),arenaPermissions:{activity:results.arena.data.activity,progress:results.arena.data.progress},generated:new Date().toISOString(),ids:finalPeople.map(x=>x.id)};
 }
 function selectRows(snapshot,filters={}){
  const metric=METRICS.some(([k])=>k===filters.metric)?filters.metric:'general',wanted=filters.band||'all',q=fold(filters.query);
  const matches=snapshot.rows.filter(r=>{
   const p=r.person,v=r.scores[metric];
   if(filters.chain&&plain(p.chain)!==filters.chain||filters.region&&plain(p.region)!==filters.region||filters.owner&&(r.owner?.id||'__none__')!==filters.owner)return false;
   if(q&&!q.split(/\s+/).every(w=>fold([p.name,p.email,p.employee_id,p.store,p.chain,p.region,r.owner?.name].join(' ')).includes(w)))return false;
   if(wanted==='priority')return r.priority;
   return wanted==='all'||band(v)===wanted;
  });
  const name=r=>plain(r.person.name||r.person.email);
  const sort=filters.sort||'low';
  return matches.sort((a,b)=>{
   const x=a.scores[metric],y=b.scores[metric];
   if(sort!=='name'){
    if(x===null&&y!==null)return 1;if(y===null&&x!==null)return -1;
    if(x!==null&&y!==null&&x!==y)return sort==='high'?y-x:x-y;
   }
   return name(a).localeCompare(name(b),'es-MX')||a.person.id.localeCompare(b.person.id);
  });
 }
 const metricCell=n=>n==null?null:{value:n/100,style:band(n)==='red'?3:band(n)==='amber'?4:5};
 const colorCell=n=>({value:bandText(n),style:band(n)==='red'?6:band(n)==='amber'?7:band(n)==='green'?8:9});
 const percentCell=(a,b)=>metricCell(fraction(a,b));
 const stateLabel=(snapshot,key,hasData)=>snapshot.results[key]!=='ok'?STATUS[snapshot.results[key]]:hasData?'Registrado':'Sin registro';
 function workbookSheets(snapshot,rows,filters={}){
  const metric=METRICS.find(([k])=>k===filters.metric)?.[1]||'Diagnóstico general',filterBand=BANDS.find(([k])=>k===filters.band)?.[1]||'Todos';
  const who=r=>[r.person.id,plain(r.person.name||r.person.email),plain(r.person.employee_id),plain(r.person.region),plain(r.person.chain),plain(r.person.store),snapshot.role==='master'?(r.owner?.name||'Sin asignar'):'Mi equipo'];
  const identity=['ID cuenta','Nombre completo','ID empleado','Región','Cadena','Tienda','Supervisor'];
  const generalHeader=[...identity,'Correo registrado','Tipo de promotor','OP históricos','Cursos completados','Última actividad','Diagnóstico %','Color diagnóstico','Nivel diagnóstico',...CATEGORIES.map(k=>k+' %'),'Contrarreloj % (30 días)','Camino completado %','Simulación %','Arena online %','Prioridad de refuerzo'];
  const summary=[generalHeader,...rows.map(r=>[...who(r),plain(r.person.email),plain(r.person.promoter_type),count(r.person.xp),Array.isArray(r.person.courses)?r.person.courses.length:null,plain(r.person.last_active),metricCell(r.scores.general),colorCell(r.scores.general),diagnosticLevel(r.diag),...CATEGORIES.map(k=>metricCell(r.categories[k].score)),...['cr','engine','practice','arena'].map(k=>metricCell(r.scores[k])),r.scores.general===null?'Sin diagnóstico':r.priority?'Sí':'No'])];
  const diagnostic=[[...identity,'Banco','Fecha de evaluación','Aciertos','Total','Diagnóstico %','Color','Nivel',...CATEGORIES.flatMap(k=>[k+' aciertos',k+' total',k+' %',k+' color']),'Estado'],
   ...rows.map(r=>[...who(r),r.diag?(count(r.diag.bank_version)===2?'Aplicado':count(r.diag.bank_version)===1?'Original':'No especificado'):'',textDate(r.diag?.finished),count(r.diag?.score),count(r.diag?.total),metricCell(r.scores.general),colorCell(r.scores.general),diagnosticLevel(r.diag),...CATEGORIES.flatMap(k=>{const c=r.categories[k];return [c.correct,c.total,metricCell(c.score),colorCell(c.score)];}),stateLabel(snapshot,'diag',!!r.diag)])];
  const history=[[...identity,'Fecha evaluación','Banco','Aciertos','Total','Diagnóstico %','Color','Nivel',...CATEGORIES.flatMap(k=>[k+' aciertos',k+' total',k+' %',k+' color'])],
   ...rows.flatMap(r=>r.evaluations.map(d=>[...who(r),textDate(d.finished),count(d.bank_version)===2?'Aplicado':count(d.bank_version)===1?'Original':'No especificado',count(d.score),count(d.total),percentCell(d.score,d.total),colorCell(fraction(d.score,d.total)),diagnosticLevel(d),...CATEGORIES.flatMap(k=>{const c=catMetric(d,k);return [c.correct,c.total,metricCell(c.score),colorCell(c.score)];})]))];
  const catSheets=CATEGORIES.map(k=>({name:k,rows:[[...identity,'Aciertos','Preguntas','Resultado %','Color','Fecha evaluación','Estado'],...rows.map(r=>{const c=r.categories[k];return [...who(r),c.correct,c.total,metricCell(c.score),colorCell(c.score),textDate(r.diag?.finished),stateLabel(snapshot,'diag',c.score!==null)];})]}));
  const cr=[[...identity,'Partidas (30 días)','Preguntas','Aciertos','Errores','Sin responder','Precisión %','Color','Tema de refuerzo','Estado'],...rows.map(r=>{const c=r.cr;return [...who(r),count(c?.rounds),count(c?.questions),count(c?.correct),count(c?.wrong),count(c?.unanswered),metricCell(r.scores.cr),colorCell(r.scores.cr),plain(c?.focus),stateLabel(snapshot,'cr',!!c)];})];
  const path=[[...identity,'Misiones completadas (de 20)','Avance %','Color','Inicio','Completado','Respuestas','Aciertos','Retos anteriores aceptados','Básico','Avanzado','Extremo','Estado Camino','Estado retos anteriores'],...rows.map(r=>{const e=r.engine,q=r.quest;return [...who(r),e?.started_at?count(e.steps):null,metricCell(r.scores.engine),colorCell(r.scores.engine),textDate(e?.started_at),e?.started_at?(e.finished?'Sí':'No'):'',count(e?.answers),count(e?.correct),count(q?.accepted),count(q?.basic),count(q?.advanced),count(q?.extreme),stateLabel(snapshot,'engine',!!e?.started_at),stateLabel(snapshot,'quest',!!q)];})];
  const sim=[[...identity,'Modalidad','Intentos','Evaluados','Cierres','Calificación %','Color','Primera calificación /100','Última calificación /100','Primer registro','Último registro','Estado'],...rows.flatMap(r=>r.practice.length?r.practice.map(v=>[...who(r),v.mode==='cliente_ia'?'Cliente IA':v.mode==='cliente_dificil'?'Cliente Difícil':plain(v.mode),count(v.attempts),count(v.assessed),count(v.wins),metricCell(grade(v.average)),colorCell(grade(v.average)),grade(v.first_grade),grade(v.latest_grade),textDate(v.first_at),textDate(v.latest_at),stateLabel(snapshot,'practice',true)]):[[...who(r),'',null,null,null,null,colorCell(null),null,null,'','',stateLabel(snapshot,'practice',false)]])];
  const arena=[[...identity,'Online jugadas','Online ganadas','Online perdidas','Online empates','Online aciertos','Online respuestas','Online precisión %','Color online','IA jugadas','IA ganadas','IA perdidas','IA empates','IA abandonadas','IA aciertos','IA respuestas','IA precisión %','Última partida online','Estado'],...rows.map(r=>{const a=r.arena,p=a?.practice;return [...who(r),count(a?.played),count(a?.wins),count(a?.losses),count(a?.draws),count(a?.correct),count(a?.total),metricCell(r.scores.arena),colorCell(r.scores.arena),count(p?.played),count(p?.wins),count(p?.losses),count(p?.draws),count(p?.abandoned),count(p?.correct),count(p?.total),percentCell(p?.correct,p?.total),textDate(a?.last),stateLabel(snapshot,'arena',!!a)];})];
  const crTopics=[[...identity,'Categoría','Respondidas','Errores','Sin responder'],...rows.flatMap(r=>Array.isArray(r.cr?.topics)?r.cr.topics.map(t=>[...who(r),plain(t.category),count(t.answered),count(t.wrong),count(t.unanswered)]):[])];
  const arenaTopics=[[...identity,'Categoría','Aciertos','Total','Precisión %','Color'],...rows.flatMap(r=>Array.isArray(r.arena?.topics)?r.arena.topics.map(t=>[...who(r),plain(t.category),count(t.correct),count(t.total),percentCell(t.correct,t.total),colorCell(fraction(t.correct,t.total))]):[])];
  const notes=[['Campo','Detalle'],['Fecha de consulta (UTC)',snapshot.generated],['Alcance',snapshot.role==='master'?'Promotores autorizados · Máster':'Solo promotores asignados al supervisor autenticado'],['Promotores exportados',rows.length],['Filtro de medición',metric],['Filtro de color',filterBand],['Búsqueda',plain(filters.query)||'Todas'],['Cadena',plain(filters.chain)||'Todas'],['Región',plain(filters.region)||'Todas'],['Supervisor',filters.owner?snapshot.rows.find(r=>(r.owner?.id||'__none__')===filters.owner)?.owner?.name||'Sin asignar':'Todos los autorizados'],['Orden',filters.sort==='high'?'Mayor resultado':filters.sort==='name'?'Nombre':'Menor resultado'],['Semáforo','Rojo: menos de 60%; amarillo: 60–79%; verde: 80–100%. Se redondea el porcentaje.'],['Prioridad de refuerzo','Diagnóstico general de 47% o menos, o Venta menor de 60% (regla vigente).'],['Diagnóstico','Última evaluación terminada disponible. La hoja Historial diagnóstico contiene todas las evaluaciones válidas devueltas por el servidor. Los bancos tienen distinta dificultad; no equivalen a ventas reales.'],['Contrarreloj','Últimos 30 días según el reporte del servidor.'],['Camino','Avance de la ruta de 20 misiones; no es equivalente a precisión de respuestas.'],['Simulaciones','Media de calificaciones ponderada por intentos evaluados; el desglose por modalidad está en su hoja.'],['Arena','Precisión online y práctica IA se mantienen separadas; algunos resultados dependen de permisos.'],['Datos ausentes','Celdas vacías: no hay un dato autorizado o registrado; no representan cero. Revise el estado de cada fuente.'],...SOURCES.map(([k,label])=>[label,STATUS[snapshot.results[k]]||'No disponible'])];
  return [{name:'Resumen',rows:summary},{name:'Diagnóstico',rows:diagnostic},...catSheets,{name:'Historial diagnóstico',rows:history},{name:'Contrarreloj',rows:cr},{name:'Contrarreloj temas',rows:crTopics},{name:'Camino del Máster',rows:path},{name:'Simulaciones',rows:sim},{name:'Arena',rows:arena},{name:'Arena temas',rows:arenaTopics},{name:'Guía y filtros',rows:notes}];
 }
 // Minimal Office Open XML writer: typed inline text (never formulas), numeric percentages, filters and fixed headers.
 const xml=v=>plain(v).replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g,'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&apos;'}[c]));
 const doc=s=>'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'+s;
 const ns='http://schemas.openxmlformats.org/spreadsheetml/2006/main',rels='http://schemas.openxmlformats.org/officeDocument/2006/relationships',pkg='http://schemas.openxmlformats.org/package/2006/relationships';
 function col(n){let s='';for(n++;n>0;n=Math.floor((n-1)/26))s=String.fromCharCode(65+(n-1)%26)+s;return s;}
 function sheetXml(rows){
  const cols=Math.max(1,rows[0]?.length||1),last=col(cols-1)+Math.max(1,rows.length),widths=(rows[0]||['']).map((v,i)=>{const special={'ID cuenta':38,'Nombre completo':32,'Correo registrado':34,'Tienda':26,'Supervisor':26,'Campo':31,'Detalle':80};const width=special[v]||Math.max(12,Math.min(42,plain(v).length+4));return '<col min="'+(i+1)+'" max="'+(i+1)+'" width="'+width+'" customWidth="1"/>';}).join('');
  const lines=rows.map((r,i)=>'<row r="'+(i+1)+'"'+(i===0?' ht="30" customHeight="1"':'')+'>'+r.map((raw,j)=>{if(raw===null||raw===undefined||raw==='')return '';const wrapped=typeof raw==='object'&&'value' in raw;const value=wrapped?raw.value:raw,s=i===0?1:wrapped?raw.style||0:0,ref=col(j)+(i+1),attr=' r="'+ref+'"'+(s?' s="'+s+'"':'');
    return typeof value==='number'&&Number.isFinite(value)?'<c'+attr+'><v>'+value+'</v></c>':'<c'+attr+' t="inlineStr"><is><t xml:space="preserve">'+xml(value)+'</t></is></c>';}).join('')+'</row>').join('');
  return doc('<worksheet xmlns="'+ns+'"><dimension ref="A1:'+last+'"/><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/><selection pane="bottomLeft" activeCell="A2" sqref="A2"/></sheetView></sheetViews><sheetFormatPr defaultRowHeight="18"/><cols>'+widths+'</cols><sheetData>'+lines+'</sheetData><autoFilter ref="A1:'+last+'"/></worksheet>');
 }
 function stylesXml(){
  const fill=(c)=>'<fill><patternFill patternType="solid"><fgColor rgb="FF'+c+'"/><bgColor indexed="64"/></patternFill></fill>';
  const xf=(num,fillId,fontId=0)=>'<xf numFmtId="'+num+'" fontId="'+fontId+'" fillId="'+fillId+'" borderId="0" xfId="0" applyNumberFormat="1" applyFill="1" applyFont="1"/>';
  return doc('<styleSheet xmlns="'+ns+'"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts><fills count="7"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'+['086542','FAD9D6','F9E6AE','D8F2E2','E8EBED'].map(fill).join('')+'</fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="10">'+xf(0,0)+xf(0,2,1)+xf(9,0)+xf(9,3)+xf(9,4)+xf(9,5)+xf(0,3)+xf(0,4)+xf(0,5)+xf(0,6)+'</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>');
 }
 const encoder=new TextEncoder();
 const crcTable=Uint32Array.from({length:256},(_,n)=>{let c=n;for(let k=0;k<8;k++)c=c&1?0xEDB88320^(c>>>1):c>>>1;return c>>>0;});
 function crc32(bytes){let c=0xFFFFFFFF;for(const b of bytes)c=crcTable[(c^b)&255]^(c>>>8);return (c^0xFFFFFFFF)>>>0;}
 function zipStore(entries){
  const chunks=[],central=[];let offset=0,centralSize=0;
  const header=(len)=>{const u=new Uint8Array(len),d=new DataView(u.buffer);return {u,w16:(i,v)=>d.setUint16(i,v,true),w32:(i,v)=>d.setUint32(i,v,true)};};
  for(const [name,content] of entries){const n=encoder.encode(name),b=encoder.encode(content),crc=crc32(b),h=header(30),c=header(46);
   h.w32(0,0x04034b50);h.w16(4,20);h.w16(6,0x800);h.w16(12,0x21);h.w32(14,crc);h.w32(18,b.length);h.w32(22,b.length);h.w16(26,n.length);
   c.w32(0,0x02014b50);c.w16(4,20);c.w16(6,20);c.w16(8,0x800);c.w16(14,0x21);c.w32(16,crc);c.w32(20,b.length);c.w32(24,b.length);c.w16(28,n.length);c.w32(42,offset);
   chunks.push(h.u,n,b);central.push(c.u,n);offset+=h.u.length+n.length+b.length;centralSize+=c.u.length+n.length;
  }
  const end=header(22);end.w32(0,0x06054b50);end.w16(8,entries.length);end.w16(10,entries.length);end.w32(12,centralSize);end.w32(16,offset);
  const out=new Uint8Array(offset+centralSize+22);let pos=0;for(const x of [...chunks,...central,end.u]){out.set(x,pos);pos+=x.length;}return out;
 }
 function createWorkbook(sheets){
  const entries=[
   ['[Content_Types].xml',doc('<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'+sheets.map((_,i)=>'<Override PartName="/xl/worksheets/sheet'+(i+1)+'.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>').join('')+'</Types>')],
   ['_rels/.rels',doc('<Relationships xmlns="'+pkg+'"><Relationship Id="rId1" Type="'+rels+'/officeDocument" Target="xl/workbook.xml"/></Relationships>')],
   ['xl/workbook.xml',doc('<workbook xmlns="'+ns+'" xmlns:r="'+rels+'"><bookViews><workbookView activeTab="0"/></bookViews><sheets>'+sheets.map((s,i)=>'<sheet name="'+xml(s.name)+'" sheetId="'+(i+1)+'" r:id="rId'+(i+1)+'"/>').join('')+'</sheets></workbook>')],
   ['xl/_rels/workbook.xml.rels',doc('<Relationships xmlns="'+pkg+'">'+sheets.map((_,i)=>'<Relationship Id="rId'+(i+1)+'" Type="'+rels+'/worksheet" Target="worksheets/sheet'+(i+1)+'.xml"/>').join('')+'<Relationship Id="rId'+(sheets.length+1)+'" Type="'+rels+'/styles" Target="styles.xml"/></Relationships>')],
   ['xl/styles.xml',stylesXml()],...sheets.map((s,i)=>['xl/worksheets/sheet'+(i+1)+'.xml',sheetXml(s.rows)])
  ];
  return zipStore(entries);
 }
 function mount({host,role,id,api,isCurrent,initialFilters={}}){
  if(!['master','supervisor'].includes(role)||!id)return ()=>{};
  let disposed=false,token=0,snapshot=null,filtered=[],objectUrl=null,file=null,expiry=0,expiresAt=0,observer=null,page=0;
  const active=()=>!disposed&&host.isConnected&&isCurrent();
  const el=(tag,text,parent=host,cls='')=>{const node=document.createElement(tag);node.textContent=text;if(cls)node.className=cls;parent.append(node);return node;};
  const btn=(t,parent,fn,cls='am-button')=>{const b=el('button',t,parent,cls);b.type='button';b.onclick=fn;return b;};
  const root=el('section','',host,'am-excel-report');
  el('p',role==='master'?'Alcance: promotores de toda la organización.':'Alcance: exclusivamente tu equipo asignado.',root,'am-excel-scope');
  const filters={metric:'general',band:'all',sort:'low',query:'',chain:'',region:'',owner:'',...initialFilters};
  if(role!=='master')filters.owner='';
  const selections=el('div','',root,'am-excel-filters');
  function select(label,key,opts){const l=el('label',label,selections,'am-filter-label');const s=el('select','',l,'am-sort');setOptions(s,opts,filters[key]);s.onchange=()=>{filters[key]=s.value;changed();};return s;}
  function setOptions(s,options,value){const opts=[...options];if(value&&!opts.some(([k])=>k===value)){const previous=Array.from(s.options||[]).find(o=>o.value===value)?.textContent||value;opts.push([value,previous.replace(/ \(sin coincidencias\)$/,'')+' (sin coincidencias)']);}s.replaceChildren();for(const [k,t] of opts){const o=el('option',t,s);o.value=k;}s.value=opts.some(([k])=>k===value)?value:opts[0][0];}
  const metricSelect=select('Medir por','metric',METRICS),bandSelect=select('Desempeño / color','band',BANDS),sortSelect=select('Orden','sort',[['low','Menor resultado primero'],['high','Mayor resultado primero'],['name','Nombre A–Z']]);
  const chainSelect=select('Cadena','chain',[['','Todas']]),regionSelect=select('Región','region',[['','Todas']]),ownerSelect=role==='master'?select('Supervisor','owner',[['','Todos']]):null;
  const searchLabel=el('label','Buscar promotor',root,'am-filter-label'),search=el('input','',searchLabel,'am-team-input');search.type='search';search.placeholder='Nombre, ID o tienda';search.value=filters.query;search.oninput=()=>{filters.query=search.value;changed();};
  const actions=el('div','',root,'am-excel-actions'),refresh=btn('Actualizar datos',actions,()=>void load(false)),prepare=btn('Preparar Excel (.xlsx)',actions,()=>void load(true),'am-button am-main-action');prepare.disabled=true;
  const status=el('p','Consultando resultados…',root,'am-excel-status');status.setAttribute('role','status');status.setAttribute('aria-live','polite');
  const downloadBox=el('div','',root,'am-excel-download');downloadBox.hidden=true;
  const reportNote=el('p','',root,'am-muted'),tableHost=el('div','',root,'am-excel-table-host');
  function release(){clearTimeout(expiry);if(objectUrl){URL.revokeObjectURL(objectUrl);objectUrl=null;}file=null;expiresAt=0;downloadBox.replaceChildren();downloadBox.hidden=true;}
  function dispose(){if(disposed)return;disposed=true;token++;release();observer?.disconnect();}
  function changed(){page=0;release();if(snapshot)draw();status.textContent=snapshot?(filtered.length?'Filtros actualizados. Prepara un archivo con esta selección.':'No hay promotores con estos filtros. Cambia la selección.'):'Consultando resultados…';}
  function setFilterOptions(){const unique=(k)=>[...new Set(snapshot.rows.map(r=>plain(r.person[k])).filter(Boolean))].sort((a,b)=>a.localeCompare(b,'es-MX')).map(x=>[x,x]);setOptions(chainSelect,[['','Todas'],...unique('chain')],filters.chain);filters.chain=chainSelect.value;setOptions(regionSelect,[['','Todas'],...unique('region')],filters.region);filters.region=regionSelect.value;if(ownerSelect){const owners=new Map(snapshot.rows.filter(r=>r.owner).map(r=>[r.owner.id,r.owner.name]));const opts=[['','Todos'],...Array.from(owners.entries()).sort((a,b)=>a[1].localeCompare(b[1],'es-MX'))];if(snapshot.rows.some(r=>!r.owner))opts.push(['__none__','Sin asignar']);setOptions(ownerSelect,opts,filters.owner);filters.owner=ownerSelect.value;}}
  function draw(){
   if(!snapshot||!active())return;filtered=selectRows(snapshot,filters);prepare.disabled=filtered.length===0||refresh.disabled;page=Math.min(page,Math.max(0,Math.ceil(filtered.length/20)-1));tableHost.replaceChildren();
   const counts={red:0,amber:0,green:0,missing:0};for(const r of filtered)counts[band(r.scores[filters.metric])]++;
   const badges=el('div','',tableHost,'am-excel-bands');for(const [key,label] of [['red','Rojo'],['amber','Amarillo'],['green','Verde'],['missing','Sin resultado']])el('span',label+' '+counts[key],badges,'am-export-band band-'+key);
   el('p',filtered.length+' de '+snapshot.rows.length+' promotores',tableHost,'am-result-count');
   const missing=SOURCES.filter(([k])=>snapshot.results[k]!=='ok').map(([k,label])=>label+' ('+STATUS[snapshot.results[k]]+')');
   reportNote.textContent=(missing.length?'Fuentes con datos no disponibles: '+missing.join(' · ')+'. ':'')+'Los valores vacíos no son cero. El Excel incluye todas las categorías de los promotores filtrados.';
   if(!filtered.length){el('p','No hay promotores que coincidan con estos filtros.',tableHost,'am-muted');return;}
   const scroller=el('div','',tableHost,'am-excel-table-scroll');scroller.tabIndex=0;scroller.setAttribute('aria-label','Resultados filtrados, desplázate horizontalmente para ver las categorías.');
   const table=el('table','',scroller,'am-excel-table'),head=el('tr','',el('thead','',table));for(const label of ['Promotor','Medición elegida','Diagnóstico',...CATEGORIES]){const th=el('th',label,head);th.scope='col';}
   const tb=el('tbody','',table);for(const r of filtered.slice(page*20,page*20+20)){const tr=el('tr','',tb),person=el('td','',tr);el('strong',plain(r.person.name||r.person.email),person);el('small',[r.person.store,r.person.region].filter(Boolean).join(' · '),person);for(const val of [r.scores[filters.metric],r.scores.general,...CATEGORIES.map(k=>r.categories[k].score)])el('td',val===null?'—':val+'%',tr,'am-excel-number band-'+band(val));}
   if(filtered.length>20){const nav=el('div','',tableHost,'am-page-nav'),back=btn('‹ Anterior',nav,()=>{page--;draw();});back.disabled=page===0;el('span',(page*20+1)+'–'+Math.min((page+1)*20,filtered.length)+' de '+filtered.length,nav,'am-page-info');const next=btn('Siguiente ›',nav,()=>{page++;draw();});next.disabled=(page+1)*20>=filtered.length;}
  }
  function showFile(bytes){
   release();if(!active())return;const filename='OPPO-Academy-'+(role==='master'?'general':'mi-equipo')+'-'+snapshot.generated.slice(0,10)+'.xlsx';
   const blob=new Blob([bytes],{type:MIME});file=typeof File==='function'?new File([blob],filename,{type:MIME}):blob;objectUrl=URL.createObjectURL(file);expiresAt=Date.now()+120000;
   downloadBox.hidden=false;const link=el('a','↓ Descargar Excel (.xlsx)',downloadBox,'am-button am-main-action am-excel-link');link.href=objectUrl;link.download=filename;
   link.onclick=e=>{if(!active()||!file||Date.now()>=expiresAt){e.preventDefault();release();status.textContent='El archivo expiró. Prepáralo nuevamente.';}else status.textContent='Descarga solicitada. Revisa tus archivos o usa Compartir si tu navegador lo permite.';};
   try{if(typeof File==='function'&&navigator.canShare?.({files:[file]})){btn('Compartir / guardar archivo',downloadBox,async()=>{if(!active()||!file||Date.now()>=expiresAt){release();status.textContent='El archivo expiró. Prepáralo nuevamente.';return;}try{await navigator.share({files:[file],title:'Reporte OPPO Academy'});}catch(e){if(e?.name!=='AbortError')status.textContent='No se pudo compartir. Usa el enlace de descarga.';}});}}catch(_){}
   expiry=setTimeout(()=>{release();if(active())status.textContent='El enlace expiró por seguridad. Prepara otro archivo si lo necesitas.';},120000);
   status.textContent='Archivo listo: '+filtered.length+' promotores. Toca Descargar Excel para guardarlo.';
  }
  async function load(forExport){
   if(!active())return;const current=++token;release();refresh.disabled=true;prepare.disabled=true;for(const control of [metricSelect,bandSelect,sortSelect,chainSelect,regionSelect,ownerSelect,search].filter(Boolean))control.disabled=true;
   status.textContent=forExport?'Verificando sesión, equipo y resultados para el Excel…':'Consultando datos autorizados…';
   try{
    const next=await loadSnapshot(api,{role,id,isCurrent:()=>active()&&current===token});
    if(!active()||current!==token)return;
    snapshot=next;setFilterOptions();page=0;
    refresh.disabled=false;draw();
    if(forExport){if(!filtered.length){status.textContent='No hay promotores para exportar con estos filtros.';return;}try{showFile(createWorkbook(workbookSheets(snapshot,filtered,{...filters})));}catch(_){release();status.textContent='No se pudo preparar el archivo Excel en este navegador. Vuelve a intentarlo.';}}
    else status.textContent='Datos actualizados. Selecciona los filtros y prepara el Excel.';
   }catch(e){if(active()&&current===token){snapshot=null;filtered=[];tableHost.replaceChildren();reportNote.textContent='';status.textContent=/^(Tu sesión|El reporte|El equipo)/.test(plain(e?.message))?e.message:'No se pudieron consultar los datos autorizados. Actualiza para reintentar.';}}
   finally{if(active()&&current===token){refresh.disabled=false;prepare.disabled=!snapshot||!filtered.length;for(const control of [metricSelect,bandSelect,sortSelect,chainSelect,regionSelect,ownerSelect,search].filter(Boolean))control.disabled=false;}}
  }
  if(typeof MutationObserver==='function'){const panel=host.closest('#academyAdmin');if(panel?.parentNode){observer=new MutationObserver(()=>{if(!active())dispose();});observer.observe(panel.parentNode,{childList:true});}}
  void load(false);
  return dispose;
 }
 const api={CATEGORIES,METRICS,BANDS,MIME,band,fraction,loadSnapshot,selectRows,workbookSheets,createWorkbook,mount};
 if(typeof module==='object'&&module.exports)module.exports=api;else root.AcademyReports=api;
})(typeof globalThis!=='undefined'?globalThis:this);

