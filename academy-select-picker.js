/* OPPO Academy: universal single-select picker. Native controls remain form sources. */
(function installAcademySelectPicker(){
 'use strict';
 const doc=document;
 let active=null, press=null, timer=null;
 const keys=new Set(['Enter',' ','Spacebar','ArrowDown','ArrowUp','F4']);
 const fold=s=>String(s||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLocaleLowerCase('es-MX').trim();
 const pickable=s=>!!(s&&s.tagName==='SELECT'&&!s.multiple&&s.size<=1&&!s.disabled&&!s.matches(':disabled')&&s.isConnected);
 const target=e=>e.target?.closest?.('select');
 const optionGroup=o=>o.parentElement?.tagName==='OPTGROUP'?o.parentElement:null;
 const available=o=>!o.hidden&&!o.closest('[hidden]');
 const caption=(s)=>{
  const labelled=s.getAttribute('aria-labelledby');
  const names=labelled?.split(/\s+/).map(id=>doc.getElementById(id)?.textContent?.trim()).filter(Boolean);
  const text=s.getAttribute('aria-label')||names?.join(' ')||s.labels?.[0]?.textContent?.trim()||s.title;
  if(text)return text.slice(0,110);
  const placeholder=s.options[0];
  if(placeholder&&!placeholder.value&&placeholder.label.trim())return placeholder.label.trim().slice(0,110);
  return 'Seleccionar opción';
 };
 function make(tag,cls,text){
  const node=doc.createElement(tag);if(cls)node.className=cls;if(text!==undefined)node.textContent=text;return node;
 }
 function focus(node){try{node?.focus({preventScroll:true});}catch(_){node?.focus();}}
 function close(restore=true){
  const a=active;if(!a)return;active=null;a.observer?.disconnect();
  doc.removeEventListener('keydown',a.keyboard,true);
  if(a.panel.open&&typeof a.panel.close==='function')a.panel.close();
  a.panel.remove();a.shade?.remove();
  if(restore&&pickable(a.select))focus(a.select);
 }
 function choose(a,option){
  if(active!==a||!pickable(a.select)||!available(option)||option.disabled||optionGroup(option)?.disabled)return;
  const selected=Array.from(a.select.options).indexOf(option);
  if(selected<0){close(false);return;}
  const s=a.select,changed=s.selectedIndex!==selected;
  if(changed)s.selectedIndex=selected;
  close(true);
  if(changed){s.dispatchEvent(new Event('input',{bubbles:true}));s.dispatchEvent(new Event('change',{bubbles:true}));}
 }
 function open(s){
  if(!pickable(s))return;
  if(active?.select===s)return;
  close(false);
  const panel=make('dialog','academy-choice-dialog');
  panel.setAttribute('aria-labelledby','academyChoiceTitle');
  panel.dataset.theme=s.closest('#academyAdmin,#academyArena')||doc.documentElement.classList.contains('dark')||doc.documentElement.dataset.theme==='dark'?'dark':'light';
  const grip=make('span','ac-choice-grip');grip.setAttribute('aria-hidden','true');panel.append(grip);
  const header=make('header','ac-choice-header'),title=make('h2','ac-choice-title',caption(s));title.id='academyChoiceTitle';
  const x=make('button','ac-choice-close','×');x.type='button';x.setAttribute('aria-label','Cerrar selección');x.onclick=()=>close();header.append(title,x);panel.append(header);
  const search=make('input','ac-choice-search');search.type='search';search.placeholder='Buscar…';search.setAttribute('aria-label','Buscar opción');search.autocomplete='off';
  if(s.options.length>=7)panel.append(search);
  const list=make('div','ac-choice-list');list.setAttribute('role','group');list.setAttribute('aria-label','Opciones disponibles');panel.append(list);
  const a={select:s,panel,search,list,shade:null,observer:null,keyboard:null};active=a;
  function draw(){
   if(active!==a)return;
   const q=fold(search.value),fragment=doc.createDocumentFragment();let lastGroup=null,count=0,selected=null;
   for(const [index,o] of Array.from(s.options).entries()){
    if(!available(o))continue;
    const group=optionGroup(o);
    if(q&&!fold(o.label+' '+(group?.label||'')).includes(q))continue;
    if(group!==lastGroup&&group){fragment.append(make('p','ac-choice-group',group.label));}
    lastGroup=group;
    const b=make('button','ac-choice-option');b.type='button';b.disabled=o.disabled||!!group?.disabled;
    const on=index===s.selectedIndex;b.setAttribute('aria-pressed',String(on));
    const label=make('span','ac-choice-label',o.label),check=make('span','ac-choice-mark',on?'✓':'');check.setAttribute('aria-hidden','true');b.append(label,check);
    b.onclick=()=>choose(a,o);fragment.append(b);count++;if(on&&!b.disabled)selected=b;
   }
   if(!count)fragment.append(make('p','ac-choice-empty','No se encontraron opciones.'));
   list.replaceChildren(fragment);
   if(!q&&selected)list.scrollTop=Math.max(0,selected.offsetTop-list.offsetTop-list.clientHeight/3);
  }
  search.oninput=draw;
  a.keyboard=e=>{
   if(active!==a)return;
   if(e.key==='Escape'){e.preventDefault();e.stopImmediatePropagation();close();return;}
   const buttons=Array.from(list.querySelectorAll('button:not(:disabled)'));
   if(['ArrowDown','ArrowUp','Home','End'].includes(e.key)&&(list.contains(doc.activeElement)||doc.activeElement===search)){
    if(!buttons.length)return;
    if(doc.activeElement===search&&['Home','End'].includes(e.key))return;
    e.preventDefault();let i=buttons.indexOf(doc.activeElement);
    i=e.key==='Home'?0:e.key==='End'?buttons.length-1:e.key==='ArrowDown'?Math.min(buttons.length-1,i+1):i<0?buttons.length-1:Math.max(0,i-1);
    buttons[i].focus();return;
   }
   if(e.key==='Tab'&&a.shade){
    const tabs=[x,...(search.isConnected?[search]:[]),...buttons],i=tabs.indexOf(doc.activeElement);
    if((e.shiftKey&&i<=0)||(!e.shiftKey&&(i<0||i===tabs.length-1))){e.preventDefault();focus(e.shiftKey?tabs[tabs.length-1]:tabs[0]);}
   }
  };
  panel.addEventListener('cancel',e=>{e.preventDefault();close();});
  panel.addEventListener('close',()=>{if(active===a)close();});
  panel.addEventListener('click',e=>{if(e.target===panel){const rect=panel.getBoundingClientRect();if(e.clientX<rect.left||e.clientX>rect.right||e.clientY<rect.top||e.clientY>rect.bottom)close();}});
  doc.body.append(panel);
  try{panel.showModal();}catch(_){const shade=make('div','academy-choice-shade');shade.onclick=()=>close();doc.body.insertBefore(shade,panel);a.shade=shade;panel.setAttribute('open','');panel.setAttribute('role','dialog');panel.setAttribute('aria-modal','true');}
  draw();doc.addEventListener('keydown',a.keyboard,true);
  focus(list.querySelector('button[aria-pressed="true"]:not(:disabled)')||x);
  // Never let a choice act on an obsolete control after an async rerender.
  if(typeof MutationObserver==='function'){
   a.observer=new MutationObserver(records=>{
    if(active!==a)return;
    if(!pickable(s)){close(false);return;}
    if(records.some(r=>r.target===s||s.contains(r.target)))draw();
   });
   a.observer.observe(doc.body,{childList:true,subtree:true});
   a.observer.observe(s,{childList:true,subtree:true,attributes:true,characterData:true});
  }
 }
 const cancel=e=>{if(e.cancelable)e.preventDefault();e.stopImmediatePropagation();};
 function down(e){
  const s=target(e);if(!pickable(s)||e.button>0)return;
  cancel(e);clearTimeout(timer);press={select:s,x:e.clientX,y:e.clientY,id:e.pointerId,moved:false};
 }
 function move(e){if(press&&e.pointerId===press.id&&Math.hypot(e.clientX-press.x,e.clientY-press.y)>12)press.moved=true;}
 function up(e){
  if(!press||e.pointerId!==press.id)return;const p=press;move(e);
  if(p.moved){timer=setTimeout(()=>{if(press===p)press=null;},350);return;}
  if(target(e)===p.select){cancel(e);timer=setTimeout(()=>{if(press===p){press=null;open(p.select);}},0);}
  else press=null;
 }
 function click(e){
  const s=target(e);if(!pickable(s))return;
  cancel(e);clearTimeout(timer);const moved=press?.select===s&&press.moved;press=null;if(!moved)open(s);
 }
 doc.addEventListener('pointerdown',down,true);
 doc.addEventListener('pointermove',move,true);
 doc.addEventListener('pointerup',up,true);
 doc.addEventListener('pointercancel',()=>{press=null;clearTimeout(timer);},true);
 // Mouse-only browsers and assistive-technology/label generated clicks.
 doc.addEventListener('mousedown',e=>{if(pickable(target(e))&&e.button===0)cancel(e);},true);
 doc.addEventListener('click',click,true);
 doc.addEventListener('keydown',e=>{
  const s=target(e);if(!pickable(s)||!keys.has(e.key))return;
  cancel(e);open(s);
 },true);
 // Native dialog handles Back/Escape; if a fallback is used, dismiss before navigation.
 window.addEventListener('popstate',e=>{if(active){e.stopImmediatePropagation();close();if(typeof academyBackReady==='function'&&academyBackReady()&&!history.state?.academyBackGuard)academyBackArm();}},true);
})();
