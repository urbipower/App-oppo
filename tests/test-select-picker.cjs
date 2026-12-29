const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const source=fs.readFileSync('academy-select-picker.js','utf8'),html=fs.readFileSync('index.html','utf8');
assert.match(html,/academy-select-picker\.js\?v=1/);assert.match(html,/academy-choice-dialog\[data-theme="dark"\]/);
let doc;
class El{
 constructor(t){this.tagName=t.toUpperCase();this.children=[];this.attributes={};this.dataset={};this.className='';this.classList={contains:c=>this.className.split(' ').includes(c)};this.value='';this.label='';this.selectedIndex=0;this.size=0;this.disabled=false;this.multiple=false;this.hidden=false;this.listeners={};this.events=[];this.offsetTop=0;this.clientHeight=100;}
 get isConnected(){return this===doc.body||this===doc.documentElement||!!this.parentElement?.isConnected;}
 append(...xs){for(const x of xs){if(x.tagName==='#FRAGMENT'){this.append(...x.children);continue;}x.parentElement=this;this.children.push(x);}}
 insertBefore(x,y){x.parentElement=this;this.children.splice(this.children.indexOf(y),0,x)}
 replaceChildren(...xs){for(const x of this.children)x.parentElement=null;this.children=[];this.append(...xs)}
 remove(){if(this.parentElement){const p=this.parentElement;p.children=p.children.filter(x=>x!==this);this.parentElement=null;}}
 contains(x){return this===x||this.children.some(y=>y.contains(x))}
 setAttribute(k,v){this.attributes[k]=String(v)}
 getAttribute(k){return this.attributes[k]??null;}
 matches(sel){return sel.split(',').some(q=>{if(q.startsWith('#'))return this.id===q.slice(1);if(q==='[hidden]')return this.hidden;if(q===':disabled')return this.disabled;if(q.startsWith('.'))return this.classList.contains(q.slice(1));if(q.startsWith('button'))return this.tagName==='BUTTON'&&(!q.includes(':disabled')||!this.disabled)&&(!q.includes('aria-pressed')||this.getAttribute('aria-pressed')==='true');return q.toUpperCase()===this.tagName;})}
 closest(q){return this.matches(q)?this:this.parentElement?.closest(q)||null;}
 querySelectorAll(q){return this.children.flatMap(x=>[...(x.matches(q)?[x]:[]),...x.querySelectorAll(q)])}
 querySelector(q){return this.querySelectorAll(q)[0]||null;}
 get options(){return this.querySelectorAll('option')}
 addEventListener(k,f){(this.listeners[k]??=[]).push(f)}
 dispatchEvent(e){this.events.push(e.type);for(const f of this.listeners[e.type]||[])f(e)}
 focus(){doc.activeElement=this;} showModal(){this.open=true;} close(){this.open=false;}
}
const listeners={},windowListeners={};
doc={body:new El('body'),documentElement:new El('html'),createElement:t=>new El(t),createDocumentFragment:()=>new El('#fragment'),getElementById:id=>doc.body.querySelector('#'+id),addEventListener(k,f){(listeners[k]??=[]).push(f)},removeEventListener(k,f){listeners[k]=(listeners[k]||[]).filter(x=>x!==f)},activeElement:null};
let observers=[];
const context={document:doc,window:{addEventListener:(k,f)=>windowListeners[k]=f},Event:class{constructor(type,p){this.type=type;this.bubbles=p.bubbles}},MutationObserver:class{constructor(fn){this.fn=fn;observers.push(this)}observe(){}disconnect(){this.disconnected=true}},setTimeout,clearTimeout,console};
vm.runInNewContext(source,context);
function event(k,target,p={}){let stopped=false,prevented=false;const e={target,button:0,pointerId:1,clientX:10,clientY:10,cancelable:true,preventDefault(){prevented=true},stopImmediatePropagation(){stopped=true},...p};for(const f of (listeners[k]||[]).slice()){f(e);if(stopped)break;}return prevented;}
function addSelect(host=doc.body){const s=new El('select');s.setAttribute('aria-label','Elegir equipo');host.append(s);for(const label of ['Find X10','Find X9 Pro','Reno16 5G','Reno16 F 5G','A7 Pro 5G','A6','A6k','A6t']){const o=new El('option');o.label=label;o.value=label; s.append(o);}s.selectedIndex=3;return s;}
const panel=()=>doc.body.querySelector('.academy-choice-dialog');
const list=()=>panel().querySelector('.ac-choice-list');
let s=addSelect();
assert.ok(event('pointerdown',s));assert.ok(event('pointerup',s));assert.ok(event('click',s));assert.ok(panel().open);assert.equal(panel().dataset.theme,'light');assert.equal(list().querySelectorAll('button').length,8);assert.equal(list().querySelector('button[aria-pressed="true"]').children[0].textContent,'Reno16 F 5G');
const search=panel().querySelector('.ac-choice-search');search.value='reno';search.oninput();assert.equal(list().querySelectorAll('button').length,2);
list().querySelectorAll('button')[0].onclick();assert.equal(s.selectedIndex,2);assert.deepEqual(s.events,['input','change']);assert.equal(doc.activeElement,s);assert.ok(!panel());
event('click',s);list().querySelector('button[aria-pressed="true"]').onclick();assert.equal(s.events.length,2);
s.options[0].disabled=true;event('click',s);assert.equal(list().querySelectorAll('button')[0].disabled,true);list().querySelectorAll('button')[0].onclick();assert.equal(s.selectedIndex,2);assert.ok(panel());assert.ok(event('keydown',s,{key:'Escape'}));assert.ok(!panel());
s.disabled=true;assert.equal(event('click',s),false);s.disabled=false;s.multiple=true;assert.equal(event('click',s),false);s.multiple=false;s.size=3;assert.equal(event('click',s),false);s.size=0;
event('pointerdown',s);event('pointermove',s,{clientY:60});event('pointerup',s,{clientY:60});event('click',s);assert.ok(!panel());
const host=new El('div');host.id='academyArena';doc.body.append(host);s=addSelect(host);assert.ok(event('keydown',s,{key:'ArrowDown'}));assert.equal(panel().dataset.theme,'dark');
const stale=list().querySelectorAll('button')[1];s.remove();observers.at(-1).fn([{target:host}]);assert.ok(!panel());stale.onclick();assert.deepEqual(s.events,[]);
s=addSelect();event('click',s);const o=new El('option');o.label='<img src=x onerror=alert(1)>';o.value='x';s.append(o);observers.at(-1).fn([{target:s}]);assert.equal(list().querySelectorAll('button').at(-1).children[0].textContent,o.label);event('keydown',s,{key:'Escape'});assert.equal(s.selectedIndex,3);
console.log('Picker: selección, búsqueda, accesibilidad, temas, eventos, deshabilitados, desplazamiento y DOM dinámico verificados.');
