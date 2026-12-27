const fs=require('fs'),vm=require('vm'),assert=require('assert/strict'),{stripTypeScriptTypes}=require('node:module');
async function test(name){
 const src=fs.readFileSync('supabase/functions/'+name+'/index.ts','utf8').replace(/^import .*?;\s*/,'');
 let handler,provider=0,auth=0,rate=0,allow=true;
 const ctx={Request,Response,TextDecoder,AbortSignal,Set,JSON,console,Deno:{env:{get:k=>({SUPABASE_URL:'https://fake.test',SUPABASE_ANON_KEY:'test-publishable',SUPABASE_SERVICE_ROLE_KEY:'test-service',GEMINI_API_KEY:'test-provider'})[k]}},serve:f=>handler=f,fetch:async(url,opts)=>{if(url.includes('/auth/v1/user')){auth++;if(opts.headers.Authorization!=='Bearer valid.test.jwt')return new Response('{}',{status:401});return Response.json({id:'f1f1f1f1-1111-4111-8111-111111111111'})}if(url.includes('/rpc/academy_ai_rate_limit')){rate++;return Response.json(allow)}provider++;return Response.json({candidates:[{content:{parts:[{text:'Respuesta de prueba'}]}}]})}};
 vm.createContext(ctx);vm.runInContext(stripTypeScriptTypes(src),ctx);assert.equal(typeof handler,'function');
 const req=(over={})=>new Request('https://edge.test',{method:'POST',headers:{origin:'https://urbipower.github.io','content-type':'application/json',authorization:'Bearer valid.test.jwt',...over.headers},body:over.body??JSON.stringify({question:'Qué es ColorOS?',mode:'ollie-coach'}),...Object.fromEntries(Object.entries(over).filter(([k])=>!['headers','body'].includes(k)))});
 assert.equal((await handler(req({headers:{authorization:''}}))).status,401);
 assert.equal((await handler(req({headers:{authorization:'Bearer invalid'}}))).status,401);
 assert.equal((await handler(req({headers:{origin:'https://bad.test'}}))).status,403);
 assert.equal((await handler(req({headers:{'content-type':'text/plain'}}))).status,415);
 assert.equal((await handler(req({body:'{bad'}))).status,400);
 assert.equal((await handler(req({body:JSON.stringify({question:'x'.repeat(6001)})}))).status,400);
 assert.equal((await handler(req({body:JSON.stringify({question:'a',history:'x'.repeat(263000)})}))).status,413);
 assert.equal((await handler(req({body:JSON.stringify({question:'a',mode:{bad:true}})}))).status,400);
 assert.equal((await handler(req({body:JSON.stringify({question:'a',history:[{role:'admin',text:'x'}]})}))).status,400);
 assert.equal((await handler(req({body:JSON.stringify({question:'a',phase:'bad'})}))).status,400);
 assert.equal((await handler(req({body:JSON.stringify({question:'a',focusedModel:23})}))).status,400);
 assert.equal(provider,0);
 const pre=await handler(new Request('https://edge.test',{method:'OPTIONS',headers:{origin:'https://urbipower.github.io'}}));assert.equal(pre.status,204);assert.equal(pre.headers.get('access-control-allow-origin'),'https://urbipower.github.io');
 allow=false;const limit=await handler(req());assert.equal(limit.status,429);assert.equal(limit.headers.get('retry-after'),'60');assert.equal(provider,0);
 allow=true;const ok=await handler(req());assert.equal(ok.status,200);assert.equal((await ok.json()).reply,'Respuesta de prueba');assert.equal(provider,1);
 return {name,checks:14,auth,rate,provider};
}
(async()=>console.log(JSON.stringify(await Promise.all(['ollie-ai','hyper-api'].map(test)),null,2)))().catch(e=>{console.error(e);process.exit(1)});
