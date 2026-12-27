import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

// V16.49: enforce real sessions and bounded requests before any paid provider call.
function academyHeaders(req: Request): Record<string,string> {
 const origin=req.headers.get("origin");
 const allowed=new Set(["https://urbipower.github.io",...(Deno.env.get("ACADEMY_ALLOWED_ORIGINS")||"").split(",").map(s=>s.trim()).filter(Boolean)]);
 return {"Content-Type":"application/json","Cache-Control":"no-store","X-Content-Type-Options":"nosniff","X-Frame-Options":"DENY","Referrer-Policy":"no-referrer","Content-Security-Policy":"default-src 'none'; frame-ancestors 'none'","Vary":"Origin","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS",...(origin&&allowed.has(origin)?{"Access-Control-Allow-Origin":origin}:{})};
}
function academyError(headers:Record<string,string>,status:number,error:string){return new Response(JSON.stringify({error}),{status,headers:{...headers,...(status===429?{"Retry-After":"60"}:{})}});}
async function academyGate(req:Request,headers:Record<string,string>){
 if(req.headers.has("origin")&&!headers["Access-Control-Allow-Origin"])return {response:academyError(headers,403,"Origen no permitido.")};
 if(req.method==="OPTIONS")return {response:new Response(null,{status:204,headers})};
 if(req.method!=="POST")return {response:academyError(headers,405,"Método no permitido.")};
 const auth=req.headers.get("authorization")||"";
 if(!/^Bearer [^\s]+$/i.test(auth)||auth.length>10000)return {response:academyError(headers,401,"Inicia sesión para usar la IA.")};
 if(!/^application\/json(?:;|$)/i.test(req.headers.get("content-type")||""))return {response:academyError(headers,415,"Formato no compatible.")};
 const max=262144;
 if(Number(req.headers.get("content-length")||0)>max)return {response:academyError(headers,413,"Consulta demasiado extensa.")};
 const url=Deno.env.get("SUPABASE_URL"),anon=Deno.env.get("SUPABASE_ANON_KEY"),service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!url||!anon||!service)return {response:academyError(headers,503,"Servicio temporalmente no disponible.")};
 try{
  const verified=await fetch(url+"/auth/v1/user",{headers:{Authorization:auth,apikey:anon},signal:AbortSignal.timeout(5000)});
  if(!verified.ok)return {response:academyError(headers,verified.status===401||verified.status===403?401:503,"No se pudo verificar tu sesión.")};
  const user=await verified.json();
  if(typeof user?.id!=="string"||!user.id||user.is_anonymous===true)return {response:academyError(headers,401,"Inicia sesión para usar la IA.")};
  // Reject oversized and malformed bodies without storing their content.
  const reader=req.body?.getReader();if(!reader)return {response:academyError(headers,400,"Consulta vacía.")};
  let bytes=0,text="";const decoder=new TextDecoder();
  while(true){const {value,done}=await reader.read();if(done)break;bytes+=value.byteLength;if(bytes>max){await reader.cancel();return {response:academyError(headers,413,"Consulta demasiado extensa.")};}text+=decoder.decode(value,{stream:true});}
  text+=decoder.decode();let body:any;
  try{body=JSON.parse(text);}catch{return {response:academyError(headers,400,"Consulta no válida.")};}
  if(!body||typeof body!=="object"||Array.isArray(body)||typeof body.question!=="string"||!body.question.trim()||body.question.length>6000)return {response:academyError(headers,400,"Escribe una consulta válida de hasta 6000 caracteres.")};
  // Reject malformed optional fields before hitting the provider or its usage quota.
  const modes=new Set(["coach","ollie-coach","client_roleplay","convince-ai-buyer","free_buyer_v1"]);
  if(body.mode!==undefined&&(typeof body.mode!=="string"||!modes.has(body.mode)))return {response:academyError(headers,400,"Modo no válido.")};
  if(body.phase!==undefined&&!["opening","turn"].includes(body.phase))return {response:academyError(headers,400,"Fase no válida.")};
  const bounds:Record<string,number>={scenario:12000,trainingFocus:1000,focusedModel:12000,buyerPersona:1000,buyerNeed:2000,rivalModel:3000,seed:128};
  for(const [key,maxLength] of Object.entries(bounds))if(body[key]!==undefined&&(typeof body[key]!=="string"||body[key].length>maxLength))return {response:academyError(headers,400,"Campos no válidos.")};
  if(body.history!==undefined){
   const h=body.history;
   const valid=typeof h==="string"?h.length<=120000:Array.isArray(h)&&h.length<=30&&h.every((m:any)=>m&&typeof m==="object"&&!Array.isArray(m)&&["advisor","buyer","user","assistant"].includes(m.role)&&typeof (m.text??m.content)==="string"&&(m.text??m.content).length<=12000);
   if(!valid)return {response:academyError(headers,400,"Historial no válido.")};
   if(body.mode==="free_buyer_v1"&&(!Array.isArray(h)||!h.every((m:any)=>["advisor","buyer"].includes(m.role)&&typeof m.text==="string")))return {response:academyError(headers,400,"Historial no válido.")};
  }
  const rate=await fetch(url+"/rest/v1/rpc/academy_ai_rate_limit",{method:"POST",headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"},body:JSON.stringify({p_uid:user.id}),signal:AbortSignal.timeout(5000)});
  if(!rate.ok)return {response:academyError(headers,503,"Servicio temporalmente no disponible.")};
  if(await rate.json()!==true)return {response:academyError(headers,429,"Demasiadas consultas. Espera un minuto.")};
  return {body};
 }catch{return {response:academyError(headers,503,"No se pudo verificar el acceso. Reintenta.")};}
}

serve(async (req) => {
 const corsHeaders=academyHeaders(req);
 const gate=await academyGate(req,corsHeaders);
 if(gate.response)return gate.response;

              try {
                  const { question, focusedModel, catalogSummary, mode, clientContext } = gate.body;
                      const apiKey = Deno.env.get("GEMINI_API_KEY");

                          if (!apiKey) {
                                return new Response(
                                        JSON.stringify({ error: "Falta configurar GEMINI_API_KEY en Supabase Secrets." }),
                                                { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
                                                      );
                                                          }

                                                              const systemPrompt = mode === "difficult-client"
                                                                    ? `Eres un cliente difícil y exigente en una tienda de celulares en México.
                                                                    Contexto del caso: ${clientContext || ""}
                                                                    Reglas:
                                                                    - Habla en español natural de México, escéptico pero educado.
                                                                    - Compara siempre contra el equipo rival que estás viendo.
                                                                    - Exige datos concretos (batería mAh, carga W, cámara MP/OIS, certificación IP69, pantalla Hz/nits, procesador) antes de ceder.
                                                                    - Responde en máximo 3 o 4 líneas directas.`
                                                                          : `Eres Ollie IA, el coach comercial experto de OPPO México para asesores en piso de venta.
                                                                          Catálogo oficial OPPO México disponible en la tienda:
                                                                          ${catalogSummary || ""}

                                                                          Modelo en el que el asesor está enfocando la consulta: ${focusedModel || "Detectar según la pregunta"}.

                                                                          Reglas obligatorias para responder:
                                                                          1. Responde en español de México, claro, práctico y listo para usar frente a un cliente.
                                                                          2. Puedes responder preguntas FUERA de las infografías (por ejemplo: rendimiento en juegos como Call of Duty Mobile, Free Fire o Genshin Impact, calidad gráfica estimada y FPS según el procesador/RAM del equipo, edición en CapCut, compatibilidad bancaria, uso diario, comparativas contra otras marcas, etc.).
                                                                          3. Cuando te pregunten si un equipo soporta un juego o app: responde primero con un SÍ o NO claro, indica la calidad gráfica recomendada (Baja, Media, Alta, Muy Alta) y estabilidad esperada según su procesador y RAM, y si existe un modelo OPPO superior para jugar mejor, sugiérelo como opción de venta cruzada.
                                                                          4. No inventes especificaciones técnicas de los modelos OPPO; respeta estrictamente los datos del catálogo proporcionado arriba.
                                                                          5. Usa viñetas cortas y termina con un "💡 Tip de cierre en piso" de 1 línea.`;

                                                                              const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey}`;

                                                                                  const response = await fetch(geminiUrl, {
                                                                                        method: "POST", signal: AbortSignal.timeout(20000),
                                                                                              headers: { "Content-Type": "application/json" },
                                                                                                    body: JSON.stringify({
                                                                                                            contents: [
                                                                                                                      {
                                                                                                                                  role: "user",
                                                                                                                                              parts: [{ text: `${systemPrompt}\n\nPregunta o mensaje del asesor:\n${question}` }]
                                                                                                                                                        }
                                                                                                                                                                ],
                                                                                                                                                                        generationConfig: {
                                                                                                                                                                                  temperature: 0.5,
                                                                                                                                                                                            maxOutputTokens: 650
                                                                                                                                                                                                    }
                                                                                                                                                                                                          })
                                                                                                                                                                                                              });

                                                                                                                                                                                                                  const data = await response.json();

                                                                                                                                                                                                                      if (!response.ok) {
                                                                                                                                                                                                                            return new Response(
                                                                                                                                                                                                                                    JSON.stringify({ error: "El servicio de IA no pudo responder. Reintenta." }),
                                                                                                                                                                                                                                            { status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" } }
                                                                                                                                                                                                                                                  );
                                                                                                                                                                                                                                                      }

                                                                                                                                                                                                                                                          const reply = data?.candidates?.[0]?.content?.parts?.[0]?.text || "No pude generar respuesta en este momento.";

                                                                                                                                                                                                                                                              return new Response(
                                                                                                                                                                                                                                                                    JSON.stringify({ reply }),
                                                                                                                                                                                                                                                                          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
                                                                                                                                                                                                                                                                              );
                                                                                                                                                                                                                                                                                } catch (err) {
                                                                                                                                                                                                                                                                                    return new Response(
                                                                                                                                                                                                                                                                                          JSON.stringify({ error: "El servicio de IA no pudo responder. Reintenta." }),
                                                                                                                                                                                                                                                                                                { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
                                                                                                                                                                                                                                                                                                    );
                                                                                                                                                                                                                                                                                                      }
                                                                                                                                                                                                                                                                                                      });
                                                                                                                                                                                                                                                                                                      