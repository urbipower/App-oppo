const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync('index.html','utf8'),js=fs.readFileSync('academy-v1652.js','utf8');
const nav=html.match(/<nav aria-label="Navegación principal"[\s\S]*?<\/nav>/)?.[0];
assert.ok(nav);
const tabs=['home','learn','ollie','practice','profile'];
const buttons=Array.from(nav.matchAll(/<button\b([^>]+)>[\s\S]*?<\/button>/g),m=>({attrs:m[1],tab:m[1].match(/data-mainnav="([^"]+)"/)?.[1],current:m[1].match(/aria-current="([^"]+)"/)?.[1],className:m[1].match(/class="([^"]+)"/)?.[1]||'',click:m[1].match(/onclick="([^"]+)"/)?.[1],getAttribute(k){return k==='data-mainnav'?this.tab:null},setAttribute(k,v){if(k==='aria-current')this.current=v;}}));
assert.deepEqual(buttons.map(b=>b.tab),tabs);
assert.deepEqual(buttons.filter(b=>b.current==='page').map(b=>b.tab),['home']);
for(const b of buttons){assert.ok(b.attrs.includes('aria-label="'));assert.equal(b.click,`switchMainTab('${b.tab}')`);assert.ok(b.tab==='ollie'||b.className.includes('main-nav-btn'));}
assert.ok(nav.includes('id="navOllieMini"'));assert.ok(fs.existsSync('assets/v1649/ollie-clasico.webp'));
assert.ok(html.includes('grid-template-columns:repeat(5,minmax(0,1fr))'));
assert.ok(html.includes('bottom:calc(10px + env(safe-area-inset-bottom,0px))'));
assert.ok(html.includes('html.dark .academy-main-nav'));assert.ok(html.includes('prefers-reduced-motion:reduce'));
for(const [i,t] of tabs.entries())if(i)assert.ok(html.includes(`:has([data-mainnav="${t}"][aria-current="page"]){--glass-nav-index:${i}}`));
const views=tabs.map(t=>({id:'view-'+t,hidden:t!=='home',classList:{add(){views.find(v=>v.classList===this).hidden=true},remove(){views.find(v=>v.classList===this).hidden=false}}}));
const destinations=[];
const context={state:{mainTab:'home',learnTab:'coloros',practiceTab:'client'},academyClientPickerState:false,practiceNow:()=>0,practiceClockLast:0,
 document:{getElementById:id=>views.find(v=>v.id===id)||null,querySelectorAll:s=>s==='.view-section'?views:buttons.filter(b=>b.className.includes('main-nav-btn')),querySelector:s=>s.includes('ollie')?buttons[2]:null},
 shouldFlashChallenge:()=>false,
 renderHomeSection:()=>destinations.push('home'),setLearnTab:t=>destinations.push('learn:'+t),renderOllieView:()=>destinations.push('ollie'),setPracticeTab:t=>destinations.push('practice:'+t),renderProfileSection:()=>destinations.push('profile'),academyRefreshOwnIdentity:()=>Promise.resolve(),academyRefreshOpWallet:()=>Promise.resolve(),academyRefreshRewards:()=>Promise.resolve()
};
for(const n of ['academyColorDemoStop','academyCompetitionStopMotion','retoCloseResultDialog','academyBackCapture','closeAcademyClientPicker','stopRetoVibration','stopClientVoiceDictation','stopAiDuelVoiceDictation','updateChallengeFlashOverlay'])context[n]=()=>{};
vm.createContext(context);
const start=js.indexOf('  function switchMainTab(tabName) {'),end=js.indexOf('  // =========================================================================',start);
assert.ok(start>=0&&end>start);
vm.runInContext(js.slice(start,end),context);
for(const b of [...buttons,...buttons.slice().reverse()]){
 vm.runInContext(b.click,context);
 assert.equal(context.state.mainTab,b.tab);
 assert.deepEqual(buttons.filter(x=>x.current==='page').map(x=>x.tab),[b.tab]);
 assert.deepEqual(views.filter(v=>!v.hidden).map(v=>v.id),['view-'+b.tab]);
}
assert.deepEqual(destinations,['home','learn:coloros','ollie','practice:client','profile','profile','practice:client','ollie','learn:coloros','home']);
console.log('OK: 5 botones, navegación y selección ARIA en ambos sentidos, subtabs conservados, avatar y reglas de vidrio, tema y movimiento reducido.');
