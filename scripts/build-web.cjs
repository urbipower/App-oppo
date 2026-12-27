const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');
const html=fs.readFileSync(path.join(root,'index.html'),'utf8');
// Deferred local JS can include a cache-busting query. Package all such scripts, in the same order as the HTML.
const scripts=[...new Set(Array.from(html.matchAll(/<script\s+defer\s+src="\.\/([a-zA-Z0-9_-]+\.js)(?:\?[^"]*)?"\s*>/g),m=>m[1]))];
const entry=scripts.find(f=>/^academy-v\d+\.js$/.test(f));
assert.ok(entry,'Cannot find the versioned Academy JS entry in index.html');
assert.ok(!html.includes('academy-report-export.js')||scripts.includes('academy-report-export.js'),'Excel module missing from deferred entry list');
const www=path.join(root,'www');
fs.mkdirSync(www,{recursive:true});
for(const f of ['index.html',...scripts])fs.copyFileSync(path.join(root,f),path.join(www,f));
const assets=path.join(root,'assets');
assert.ok(fs.existsSync(assets),'Academy assets are missing');
fs.cpSync(assets,path.join(www,'assets'),{recursive:true});
const js=scripts.map(f=>fs.readFileSync(path.join(www,f),'utf8')).join('\n');
const required=new Set((html+'\n'+js).match(/assets\/v\d+\/[a-z0-9-]+\.webp/g)||[]);
assert.ok(required.size>0,'No versioned assets found');
for(const f of required)assert.ok(fs.existsSync(path.join(www,f)),'Missing packaged asset: '+f);
console.log('OK Android/web bundle: HTML, '+scripts.join(', ')+', '+required.size+' referenced WebP files.');
