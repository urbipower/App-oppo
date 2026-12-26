const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),{stripTypeScriptTypes}=require('node:module');
const url=process.env.API_URL,anon=process.env.ANON_KEY,service=process.env.SERVICE_ROLE_KEY;
assert.ok(url&&anon&&service,'local Supabase connection missing');
const endpoint=new URL(url);assert.ok(['127.0.0.1','localhost'].includes(endpoint.hostname),'refusing non-local Supabase');
const headers=(key,token=key)=>({apikey:key,Authorization:'Bearer '+token,'Content-Type':'application/json'});
async function call(path,{key=anon,token=key,method='GET',body}={}){
 const r=await fetch(url+path,{method,headers:headers(key,token),body:body===undefined?undefined:JSON.stringify(body)});
 const raw=await r.text();let data;try{data=JSON.parse(raw)}catch{data=null}
 return {status:r.status,ok:r.ok,data};
}
async function account(label){
 const email=label+'@example.invalid',password='Academy-local-test-Password!391';
 const created=await call('/auth/v1/admin/users',{key:service,method:'POST',body:{email,password,email_confirm:true}});
 assert.ok(created.ok,'local admin seed failed '+created.status);
 const id=created.data.id;
 const seed=await call('/rest/v1/asesores',{key:service,method:'POST',body:{id,email,xp:835,streak:18,progress:{ollie:'rana',medals:['oro'],path:[1,2,3]}}});
 assert.ok(seed.ok,'local data seed failed '+seed.status);
 async function login(){
  const result=await call('/auth/v1/token?grant_type=password',{method:'POST',body:{email,password}});
  assert.ok(result.ok,'local sign-in failed '+result.status);assert.equal(result.data.user.id,id);
  return result.data.access_token;
 }
 const token=await login();return {id,email,token,login};
}
function edge(name){
 const src=fs.readFileSync('supabase/functions/'+name+'/index.ts','utf8').replace(/^import .*?;\s*/,'');
 let handler,calls=0;
 const ctx={Request,Response,TextDecoder,AbortSignal,Set,JSON,console,Deno:{env:{get:k=>({SUPABASE_URL:url,SUPABASE_ANON_KEY:anon,SUPABASE_SERVICE_ROLE_KEY:service,GEMINI_API_KEY:'synthetic-no-cost-provider'})[k]}},serve:f=>handler=f,fetch:async(target,options)=>{
  const dest=new URL(target);
  if(dest.origin===endpoint.origin)return fetch(target,options);
  // Never call a third-party provider, even when a valid local user is authenticated.
  assert.equal(dest.hostname,'generativelanguage.googleapis.com');
  calls++;return Response.json({candidates:[{content:{parts:[{text:'Respuesta sintetica de ensayo'}]}}]});
 }};
 vm.createContext(ctx);vm.runInContext(stripTypeScriptTypes(src),ctx);assert.equal(typeof handler,'function');
 return {count:()=>calls,ask:async(token,origin='https://urbipower.github.io')=>handler(new Request('http://local-edge.test',{method:'POST',headers:{origin,'content-type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({question:'¿Qué es ColorOS?',mode:'ollie-coach'})}))};
}
(async()=>{
 const a=await account('academy-ci-a'),b=await account('academy-ci-b');
 for(const u of [a,b]){
  const who=await call('/auth/v1/user',{key:anon,token:u.token});assert.equal(who.data.id,u.id);
  const rows=await call('/rest/v1/asesores?select=id,email,xp,streak,progress',{key:anon,token:u.token});assert.ok(rows.ok);assert.equal(rows.data.length,1);assert.equal(rows.data[0].id,u.id);assert.equal(rows.data[0].xp,835);
  assert.deepEqual(rows.data[0].progress,{ollie:'rana',medals:['oro'],path:[1,2,3]});
 }
 const forbidden=await call('/rest/v1/rpc/academy_ai_rate_limit',{key:anon,token:a.token,method:'POST',body:{p_uid:b.id}});
 assert.ok(!forbidden.ok,'authenticated bypassed the service-only limiter');
 const ollie=edge('ollie-ai'),hyper=edge('hyper-api');
 assert.notEqual((await ollie.ask('invalid.jwt.token')).status,200);assert.equal(ollie.count(),0);
 assert.equal((await ollie.ask(a.token,'https://not-allowed.invalid')).status,403);assert.equal(ollie.count(),0);
 for(let i=0;i<24;i++){
  const fn=i%2===0?ollie:hyper,r=await fn.ask(a.token);assert.equal(r.status,200,'valid local session rejected at call '+(i+1));assert.equal((await r.json()).reply,'Respuesta sintetica de ensayo');
 }
 assert.equal((await ollie.ask(a.token)).status,429);assert.equal((await hyper.ask(a.token)).status,429);assert.equal(ollie.count()+hyper.count(),24);
 assert.equal((await hyper.ask(b.token)).status,200);assert.equal(ollie.count()+hyper.count(),25);
 const refreshed=await a.login(),rows=await call('/rest/v1/asesores?select=id,xp,progress',{key:anon,token:refreshed});
 assert.equal(rows.data[0].id,a.id);assert.equal(rows.data[0].xp,835);assert.equal(rows.data[0].progress.ollie,'rana');
 console.log('OK: local Supabase Auth, real JWT, PostgREST RLS and account separation, actual rate RPC shared between both Edge handlers, login twice with unchanged progress. Provider fully mocked; no production data or requests.');
})().catch(e=>{console.error(e.message);process.exit(1)});
