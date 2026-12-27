const assert=require('node:assert/strict'),fs=require('node:fs'),R=require('../academy-report-export.js');
const peep=(id,name,extra={})=>({id,role:'promoter',name,employee_id:'00'+id,site:'Tienda',store:'Sucursal '+id,region:id==='out'?'R9B':'R9A',chain:'Suburbia',email:id+'@example.invalid',...extra});
const own=[peep('a','Ana =SUM(1+2)',{xp:75,courses:['Reno'], store:'=1+1',last_active:'2026-12-20',password:'PRIVATE_SECRET_DO_NOT_EXPORT'}),peep('b','Beto & <Equipo>'),peep('c','Carla sin evaluación')],out=peep('out','EXTERNAL_PERSON_SHOULD_NOT_EXPORT');
const categories=(values)=>Object.fromEntries(R.CATEGORIES.map((k,i)=>[k,{correct:values[i],total:4}]));
const dg=[{id:'a',score:17,total:20,bank_version:1,finished:'2026-12-01',categories:categories([4,4,3,3,3])},{id:'a',score:9,total:20,bank_version:2,finished:'2026-12-20',categories:categories([1,2,3,2,1])},{id:'b',score:17,total:20,bank_version:2,finished:'2026-12-20',categories:categories([4,3,4,3,3])},{id:'out',score:20,total:20,bank_version:2,finished:'2026-12-20',categories:categories([4,4,4,4,4])}];
const source={
 academy_cr_staff_report:[{uid:'a',rounds:2,questions:10,correct:6,wrong:3,unanswered:1,focus:'ColorOS',topics:[{category:'ColorOS',answered:9,wrong:3,unanswered:1}]},{uid:'out',questions:9,correct:9}],
 academy_quest_staff_report:[{uid:'a',accepted:3,basic:1,advanced:1,extreme:0},{uid:'out',accepted:99}],
 academy_engine_staff_brief:[{uid:'a',steps:8,started_at:'2026-12-01',finished:false,answers:11,correct:8},{uid:'out',steps:20,started_at:'2026-12-01'}],
 academy_practice_report:[{id:'a',mode:'cliente_dificil',attempts:2,assessed:2,wins:1,average:90},{id:'a',mode:'cliente_ia',attempts:1,assessed:1,wins:0,average:30},{id:'out',assessed:1,average:100}],
 academy_arena_team_results:{activity:true,progress:true,rows:[{id:'a',played:3,wins:1,losses:2,draws:0,total:10,correct:5,topics:[{category:'Venta',total:4,correct:1}],practice:{played:4,wins:3,total:10,correct:9}},{id:'out',played:777,total:10,correct:10,practice:{played:777}}]}
};
function apiFor(role='supervisor',opts={}){let reads=0,actors=0;return {actor:async()=>({id:'staff',role:opts.actorRole?.(++actors)||role}),directory:async()=>{reads++;const list=role==='master'?[...own,out,{id:'s1',role:'supervisor',name:'Jefe ficticio',assigned:['a','b','c']}]:own;return opts.dir?.(reads,list)||list;},diagnostic:async()=>{if(opts.diagError)throw Object.assign(Error('privado'),{code:'42501'});return dg;},rpc:async(name,args)=>{if(name==='academy_engine_staff_brief')assert.deepEqual(args.p_ids,role==='master'?['a','b','c','out']:['a','b','c']);return opts.rpc?.(name,source[name])??source[name];}};}
async function snapshot(role='supervisor',opts={}){return R.loadSnapshot(apiFor(role,opts),{id:'staff',role});}
class E{
 constructor(tag){this.tagName=tag;this.children=[];this._text='';this.isConnected=true;this.attributes={};this.disabled=false;this.hidden=false;this.value='';this.className='';}
 get textContent(){return this._text+this.children.map(x=>x.textContent).join('');}set textContent(v){this.children=[];this._text=String(v??'');}
 append(...xs){for(const x of xs){this.children.push(x);x.parent=this;x.isConnected=this.isConnected;}}
 replaceChildren(...xs){this.children.forEach(x=>x.isConnected=false);this.children=[];this._text='';this.append(...xs);}
 setAttribute(k,v){this.attributes[k]=v;}
 get options(){return this.children.filter(c=>c.tagName==='option');}
}
const flatten=e=>[e,...e.children.flatMap(flatten)];
const wait=async(fn)=>{for(let i=0;i<60;i++){const v=fn();if(v)return v;await new Promise(r=>setTimeout(r,10));}throw Error('Timed out waiting for test DOM');};
(async()=>{
 const s=await snapshot();assert.equal(s.rows.length,3);assert.deepEqual(s.rows.map(r=>r.person.id),['a','b','c']);
 assert.equal(s.rows[0].diag.bank_version,2);assert.equal(s.rows[0].scores.general,45);assert.equal(s.rows[0].scores.Venta,25);assert.equal(s.rows[0].scores.cr,60);assert.equal(s.rows[0].scores.engine,40);assert.equal(s.rows[0].scores.practice,70);assert.equal(s.rows[0].scores.arena,50);assert.equal(s.rows[2].scores.general,null);
 assert.deepEqual(R.selectRows(s,{metric:'Venta',band:'red'}).map(r=>r.person.id),['a']);
 assert.deepEqual(R.selectRows(s,{metric:'Tecnología',band:'amber'}).map(r=>r.person.id),['a']);
 assert.deepEqual(R.selectRows(s,{metric:'Competencia',band:'missing'}).map(r=>r.person.id),['c']);
 assert.deepEqual(R.selectRows(s,{metric:'general',band:'priority'}).map(r=>r.person.id),['a']);
 assert.deepEqual(R.selectRows(s,{metric:'practice',band:'amber'}).map(r=>r.person.id),['a']);
 assert.deepEqual(R.selectRows(s,{metric:'general',sort:'high'}).map(r=>r.person.id),['b','a','c']);
 assert.deepEqual(R.selectRows(s,{query:'beto equipo',region:'R9A'}).map(r=>r.person.id),['b']);
 const master=await snapshot('master');assert.equal(master.rows.length,4);assert.deepEqual(R.selectRows(master,{owner:'s1'}).map(r=>r.person.id),['a','b','c']);assert.deepEqual(R.selectRows(master,{owner:'__none__'}).map(r=>r.person.id),['out']);
 await assert.rejects(snapshot('supervisor',{dir:(n,list)=>n===2?list.slice(1):list}),/equipo o directorio cambió/);
 await assert.rejects(snapshot('supervisor',{actorRole:n=>n===2?'promoter':'supervisor'}),/sesión o tus permisos cambiaron/);
 const restricted=await snapshot('supervisor',{rpc:(name,value)=>name==='academy_arena_team_results'?{...value,progress:false,activity:false}:value});
 assert.equal(restricted.rows[0].scores.general,null);assert.equal(restricted.rows[0].person.xp,null);assert.equal(restricted.rows[0].person.last_active,null);assert.equal(restricted.results.diag,'restricted');assert.equal(restricted.rows[0].arena,null);
 const activityOnly=await snapshot('supervisor',{rpc:(name,value)=>name==='academy_arena_team_results'?{...value,progress:false}:value});
 assert.equal(activityOnly.rows[0].scores.arena,null);assert.equal(activityOnly.rows[0].arena.played,3);assert.equal(activityOnly.rows[0].arena.total,null);
 const partial=await snapshot('supervisor',{diagError:true});assert.equal(partial.results.diag,'restricted');assert.equal(partial.rows[0].scores.general,null);assert.equal(partial.rows[0].scores.cr,60);
 const filters={metric:'Venta',band:'red',sort:'low'},chosen=R.selectRows(s,filters),sheets=R.workbookSheets(s,chosen,filters);
 assert.equal(sheets.length,15);assert.equal(sheets.find(v=>v.name==='Historial diagnóstico').rows.length,3);for(const name of R.CATEGORIES)assert.equal(sheets.find(v=>v.name===name).rows.length,2);
 assert.match(JSON.stringify(sheets),/Ana =SUM/);assert.doesNotMatch(JSON.stringify(sheets),/EXTERNAL_PERSON|PRIVATE_SECRET|example.invalid.*out@/);
 const bytes=R.createWorkbook(sheets);assert.equal(Buffer.from(bytes).subarray(0,4).toString('hex'),'504b0304');
 if(process.argv[2])fs.writeFileSync(process.argv[2],bytes);
 // Test the first preparation, native link, actual blob contents, filter invalidation and cleanup.
 const host=new E('div');global.document={createElement:t=>new E(t)};let isCurrent=true;
 const cleanup=R.mount({host,role:'supervisor',id:'staff',api:apiFor(),isCurrent:()=>isCurrent});
 const button=t=>flatten(host).find(n=>n.tagName==='button'&&n.textContent===t);
 await wait(()=>button('Preparar Excel (.xlsx)')&&!button('Preparar Excel (.xlsx)').disabled);
 button('Preparar Excel (.xlsx)').onclick();
 const link=await wait(()=>flatten(host).find(n=>n.tagName==='a'&&n.download?.endsWith('.xlsx')));
 assert.ok(link.href.startsWith('blob:'));assert.equal(link.download.startsWith('OPPO-Academy-mi-equipo'),true);
 const download=await fetch(link.href);assert.equal(download.headers.get('content-type'),R.MIME);const downloaded=Buffer.from(await download.arrayBuffer());assert.equal(downloaded.subarray(0,4).toString('hex'),'504b0304');assert.doesNotMatch(downloaded.toString('utf8'),/EXTERNAL_PERSON|PRIVATE_SECRET/);
 let prevented=false;link.onclick({preventDefault(){prevented=true;}});assert.equal(prevented,false);
 const colorSelect=flatten(host).find(n=>n.tagName==='select'&&n.options.some(o=>o.value==='red'));colorSelect.value='red';colorSelect.onchange();
 assert.ok(!flatten(host).some(n=>n.tagName==='a'&&n.download));await assert.rejects(fetch(link.href));
 button('Preparar Excel (.xlsx)').onclick();
 const nextLink=await wait(()=>flatten(host).find(n=>n.tagName==='a'&&n.download?.endsWith('.xlsx')));assert.doesNotMatch(Buffer.from(await (await fetch(nextLink.href)).arrayBuffer()).toString('utf8'),/Beto &amp;|Carla sin evaluación|EXTERNAL_PERSON/);
 isCurrent=false;nextLink.onclick({preventDefault(){prevented=true;}});assert.ok(prevented);cleanup();await assert.rejects(fetch(nextLink.href));
 delete global.document;
 // Android/web build must copy both deferred JS modules despite cache-busting query strings.
 const os=require('node:os'),path=require('node:path'),cp=require('node:child_process'),fixture=fs.mkdtempSync(path.join(os.tmpdir(),'academy-report-bundle-'));
 try{
  for(const f of ['index.html','academy-v1652.js','academy-report-export.js','scripts/build-web.cjs']){const dst=path.join(fixture,f);fs.mkdirSync(path.dirname(dst),{recursive:true});fs.copyFileSync(f,dst);}
  const refs=new Set(['index.html','academy-v1652.js','academy-report-export.js'].map(f=>fs.readFileSync(f,'utf8')).join('\n').match(/assets\/v\d+\/[a-z0-9-]+\.webp/g)||[]);
  for(const f of refs){const dst=path.join(fixture,f);fs.mkdirSync(path.dirname(dst),{recursive:true});fs.writeFileSync(dst,'synthetic asset fixture');}
  cp.execFileSync(process.execPath,[path.join(fixture,'scripts/build-web.cjs')]);
  for(const f of ['index.html','academy-v1652.js','academy-report-export.js'])assert.equal(fs.readFileSync(path.join(fixture,'www',f),'utf8'),fs.readFileSync(f,'utf8'));
 }finally{fs.rmSync(fixture,{recursive:true,force:true});}
 console.log('PASS: live-style scope checks, fresh role/membership, all five categories, latest diagnostic, filters, module metrics, missing vs zero, formula-safe XLSX, real Blob download/link lifecycle.');
})().catch(e=>{console.error(e);process.exit(1);});
