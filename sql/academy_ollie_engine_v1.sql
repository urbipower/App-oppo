
-- Ollie Engine V1: adaptive learning. Additive; legacy records and RPCs unchanged.
create schema if not exists academy_engine_private;
revoke all on schema academy_engine_private from public, anon, authenticated;
grant usage on schema academy_engine_private to authenticated;
create table academy_engine_private.journey (
 id uuid primary key default gen_random_uuid(), uid uuid not null references auth.users(id) on delete cascade,
 started_at timestamptz not null default now(), completed_at timestamptz,
 steps_done integer not null default 0 check(steps_done between 0 and 20)
);
create unique index engine_one_active_journey on academy_engine_private.journey(uid) where completed_at is null;
create index engine_journey_uid_recent on academy_engine_private.journey(uid,started_at desc);
create table academy_engine_private.mission (
 id uuid primary key default gen_random_uuid(), journey_id uuid not null references academy_engine_private.journey(id) on delete cascade,
 step integer not null check(step between 1 and 20), topic text not null, subtopic text not null default '',
 bank_key text not null, difficulty integer not null check(difficulty between 1 and 5),
 question text not null, options jsonb not null check(jsonb_typeof(options)='array' and jsonb_array_length(options)>=2),
 correct integer not null check(correct>=0 and correct<jsonb_array_length(options)), hint text not null, feedback text not null,
 created_at timestamptz not null default now(), answered_at timestamptz, choice integer, passed boolean
);
create unique index engine_one_pending on academy_engine_private.mission(journey_id) where answered_at is null;
create index engine_mission_recent on academy_engine_private.mission(journey_id,answered_at desc);
create index engine_mission_bank on academy_engine_private.mission(journey_id,bank_key);
create table academy_engine_private.collective_cache(
 topic text primary key, participants integer not null, mastery numeric, refreshed_at timestamptz not null
);
alter table academy_engine_private.journey enable row level security;
alter table academy_engine_private.mission enable row level security;
alter table academy_engine_private.collective_cache enable row level security;
revoke all on all tables in schema academy_engine_private from public,anon,authenticated;

create function academy_engine_private.evidence(p_uid uuid,p_since timestamptz,p_until timestamptz)
returns table(uid uuid,topic text,subtopic text,source text,happened timestamptz,good numeric,total numeric,weight numeric)
language sql stable set search_path=pg_catalog as $$
 select a.user_id,c.key,''::text,'diagnóstico',a.finished_at,
 least((c.value->>'total')::numeric,greatest(0,(c.value->>'correct')::numeric)),(c.value->>'total')::numeric,0.65::numeric
 from public.academy_diag_attempt a cross join lateral jsonb_each(case when jsonb_typeof(a.categories)='object' then a.categories else '{}'::jsonb end) c
 where (p_uid is null or a.user_id=p_uid) and a.finished_at>=p_since and a.finished_at<p_until
 and jsonb_typeof(c.value->'correct')='number' and jsonb_typeof(c.value->'total')='number' and (c.value->>'total')::numeric>0
 union all
 select r.uid,coalesce(q.topic,b.category),coalesce(b.quest_id,''),'contrarreloj',r.saved_at,(i.choice=b.correct)::int::numeric,1,1
 from academy_path_private.cr_round r join academy_path_private.cr_item i on i.round_id=r.id
 join academy_path_private.cr_bank b on b.id=i.bank_id left join academy_path_private.quest_bank q on q.id=b.quest_id
 where (p_uid is null or r.uid=p_uid) and r.saved_at>=p_since and r.saved_at<p_until and i.choice is not null
 union all
 select a.uid,a.topic,''::text,'seguimiento',a.completed_at,least(10,greatest(0,a.score)),10,1.15
 from academy_path_private.attempt a where (p_uid is null or a.uid=p_uid) and a.completed_at>=p_since and a.completed_at<p_until and a.score is not null
 union all
 select a.user_id,k.topic,k.subtopic,'simulación',a.recorded_at,least(k.maxval,greatest(0,(a.rubric->>k.key)::numeric))/k.maxval,1,1.25
 from public.academy_practice_attempt a cross join (values
 ('need','Venta','sale-needs',15::numeric),('benefits','Venta','sale-battery',25),('pillars','Equipos','',20),
 ('objections','Venta','sale-brand',20),('trust','Venta','sale-brand',10),('closing','Venta','sale-close',10)
 ) k(key,topic,subtopic,maxval)
 where (p_uid is null or a.user_id=p_uid) and a.recorded_at>=p_since and a.recorded_at<p_until and a.turns>0 and a.grade is not null and jsonb_typeof(a.rubric->k.key)='number'
 union all
 select j.uid,m.topic,m.subtopic,'camino',m.answered_at,m.passed::int::numeric,1,0.85
 from academy_engine_private.journey j join academy_engine_private.mission m on m.journey_id=j.id
 where (p_uid is null or j.uid=p_uid) and m.answered_at>=p_since and m.answered_at<p_until and m.passed is not null;
$$;
create function academy_engine_private.refresh_collective()
returns void language plpgsql set search_path=pg_catalog as $$
begin
 if exists(select 1 from academy_engine_private.collective_cache where refreshed_at>now()-interval '24 hours') then return; end if;
 if not pg_try_advisory_xact_lock(hashtext('ollie_engine_collective'),1) then return; end if;
 if exists(select 1 from academy_engine_private.collective_cache where refreshed_at>now()-interval '24 hours') then return; end if;
 insert into academy_engine_private.collective_cache(topic,participants,mastery,refreshed_at)
 with per_person as (
  select e.uid,e.topic,sum(e.good*e.weight)/nullif(sum(e.total*e.weight),0) mastery
  from academy_engine_private.evidence(null,now()-interval '90 days',now()) e
  where exists(select 1 from auth.users u where u.id=e.uid)
  and not exists(select 1 from public.academy_staff s where s.user_id=e.uid and s.active)
  group by e.uid,e.topic having sum(e.total)>=3
 ), topics(topic) as (values ('Venta'),('Equipos'),('Tecnología'),('ColorOS'),('Competencia'))
 select t.topic,count(p.uid)::integer,case when count(p.uid)>=5 then round(avg(p.mastery),4) end,now()
 from topics t left join per_person p on p.topic=t.topic group by t.topic
 on conflict(topic) do update set participants=excluded.participants,mastery=excluded.mastery,refreshed_at=excluded.refreshed_at;
end $$;
create function academy_engine_private.focus(p_uid uuid)
returns table(topic text,subtopic text,mastery numeric,observations numeric,priority numeric)
language sql stable set search_path=pg_catalog as $$
 with e as materialized (
 select *,weight*case when happened>=now()-interval '14 days' then 1.6 when happened>=now()-interval '45 days' then 1 else 0.5 end w
 from academy_engine_private.evidence(p_uid,now()-interval '180 days',now())
 ), scores as (
 select e.topic,sum(e.good*e.w) good,sum(e.total*e.w) n,sum(e.total) cnt from e group by e.topic
 ), sub as (
 select e.topic,e.subtopic,sum(e.good*e.w) good,sum(e.total*e.w) n
 from e where e.subtopic<>'' group by e.topic,e.subtopic
 ), recent as (
 select m.topic,count(*) cnt from (
 select x.topic from academy_engine_private.mission x join academy_engine_private.journey j on j.id=x.journey_id
 where j.uid=p_uid and x.passed order by x.answered_at desc limit 4
 ) m group by m.topic
 ), ts(topic) as (values ('Venta'),('Equipos'),('Tecnología'),('ColorOS'),('Competencia'))
 select ts.topic,coalesce((select s.subtopic from sub s where s.topic=ts.topic order by (s.good+1)/(s.n+2),s.n desc limit 1),''),
 case when coalesce(sc.cnt,0)>=3 then round(sc.good/nullif(sc.n,0),4) end,coalesce(sc.cnt,0),
 1-(coalesce(sc.good,0)+2)/(coalesce(sc.n,0)+4)
 +coalesce((0.5-c.mastery)*0.10,0)-0.22*coalesce(r.cnt,0)
 from ts left join scores sc on sc.topic=ts.topic left join recent r on r.topic=ts.topic
 left join academy_engine_private.collective_cache c on c.topic=ts.topic
 order by 5 desc,md5(p_uid::text||ts.topic);
$$;
create function academy_engine_private.pool()
returns table(bank_key text,topic text,subtopic text,difficulty integer,question text,options jsonb,correct integer,hint text,feedback text)
language sql stable set search_path=pg_catalog as $$
 select 'follow:'||b.id,b.topic,''::text,case b.difficulty when 'Básica' then 1 when 'Intermedia' then 2 else 3 end,
 b.question,b.options,b.correct,'Piensa en el beneficio concreto para el cliente.','Comprueba la opción correcta y aplícala en una situación real.'
 from academy_path_private.bank b
 union all
 select 'quest:'||q.id||':1:'||e.ord,q.topic,q.id,1,e.val->>'question',e.val->'options',(e.val->>'correct')::integer,
 coalesce(e.val->>'hint',q.body->>'summary',''),coalesce(e.val->>'feedback',q.body->>'summary','')
 from academy_path_private.quest_bank q cross join lateral jsonb_array_elements(q.body->'exercises') with ordinality e(val,ord)
 union all
 select 'quest:'||q.id||':'||l.level||':'||e.ord,q.topic,q.id,
 case when l.level=2 then case when e.ord<=2 then 2 else 3 end else case when e.ord<=2 then 4 else 5 end end,
 e.val->>'question',e.val->'options',(e.val->>'correct')::integer,coalesce(e.val->>'hint',q.body->>'summary',''),coalesce(e.val->>'feedback',q.body->>'summary','')
 from academy_path_private.quest_level_bank l join academy_path_private.quest_bank q on q.id=l.quest_id
 cross join lateral jsonb_array_elements(l.body->'exercises') with ordinality e(val,ord)
 union all
 select v.* from (values
 ('mix:color:1','ColorOS','color-privacy',5,'Una clienta comparte su móvil con su hijo y recibe mensajes de trabajo. ¿Cómo demostrarías valor sin prometer funciones que quizá no están disponibles?', '["Verificar el modelo y versión de ColorOS, demostrar las opciones compatibles de privacidad con su permiso y confirmar si cubren su necesidad.","Afirmar que todos los modelos aíslan cualquier aplicación sin revisar la versión.","Mostrar únicamente la capacidad de memoria y dejar la privacidad para después."]'::jsonb,0,'Combina privacidad, verificación y detección de necesidades.','Una demostración verificada traduce la privacidad a un beneficio real sin comprometer la confianza.'),
 ('mix:color:2','ColorOS','color-transfer',5,'Un cliente quiere cambiar de marca, teme perder sus chats y tiene poco espacio. ¿Qué propuesta reduce mejor el riesgo antes del cierre?','["Asegurar que cualquier aplicación y chat se copiarán automáticamente.","Verificar almacenamiento, permisos y métodos oficiales de migración de cada app; acordar una prueba y respaldo antes de transferir.","Vender la capacidad más grande y pedir que borre su teléfono anterior."]'::jsonb,1,'La transferencia depende de compatibilidad, permisos y respaldo.','Verifica el método de cada aplicación y protege los datos antes de recomendar un cambio.'),
 ('mix:venta:1','Venta','sale-price',5,'Una persona tiene presupuesto fijo, compara dos equipos y prioriza batería. ¿Qué argumento tiene más valor?','["Ofrecer el modelo más caro por tener más características.","Decir que la competencia tiene peor batería sin verificarlo.","Confirmar presupuesto y uso, comparar datos verificables relevantes y proponer una opción que resuelva su necesidad."]'::jsonb,2,'El cierre empieza por la necesidad, no por el producto.','El argumento se basa en su uso y presupuesto; la comparación debe ser comprobable.'),
 ('mix:venta:2','Venta','sale-close',5,'El cliente valora la cámara pero duda por el precio y aún no ha probado el equipo. ¿Qué harías antes de pedir el cierre?','["Validar la objeción, realizar una prueba de cámara relevante, explicar la diferencia de valor y preguntar si resuelve su duda.","Presionar con una oferta que no has confirmado.","Repetir los megapíxeles y solicitar inmediatamente el pago."]'::jsonb,0,'Integra demostración, objeción y cierre oportuno.','Una demostración conectada a la necesidad permite pedir el cierre sin presionar.'),
 ('mix:tech:1','Tecnología','tech-charge',5,'Una repartidora quiere cargar rápido entre pedidos y usa un cargador de otro fabricante. ¿Qué explicación es responsable?','["Prometer la máxima potencia de carga con cualquier cargador.","Verificar compatibilidad de equipo, cable y cargador; explicar que la potencia real depende también de las condiciones de uso.","Comparar únicamente el número de vatios y asegurar que siempre será igual."]'::jsonb,1,'Las condiciones de carga afectan el resultado.','El beneficio depende de accesorios compatibles y condiciones reales, no solo de una cifra.'),
 ('mix:tech:2','Tecnología','tech-connect',5,'Un cliente trabaja donde no siempre hay señal y compara dos teléfonos. ¿Cuál es la mejor demostración?','["Prometer cobertura incluso donde no hay red.","Afirmar que la conectividad depende solo del procesador.","Explorar su zona y operador, verificar compatibilidad y explicar límites de la conectividad antes de demostrar las funciones disponibles."]'::jsonb,2,'Distingue características del dispositivo y disponibilidad de red.','La cobertura depende también de la red y ubicación; explica qué puede y no puede mejorar el equipo.'),
 ('mix:eq:1','Equipos','eq-camera',5,'Un comprador fotografía niños en movimiento en interiores. ¿Cómo eliges el equipo y explicas su valor?','["Comparar capacidades verificadas de cámara, probar movimiento con luz semejante y relacionar los resultados con sus fotos.","Seleccionar exclusivamente por megapíxeles.","Afirmar que cualquier foto quedará nítida sin importar iluminación o movimiento."]'::jsonb,0,'La cámara se evalúa según la escena, no una única cifra.','Una prueba realista y la explicación de límites ayudan a elegir el equipo adecuado.'),
 ('mix:eq:2','Equipos','eq-resistance',5,'Una persona trabaja en exteriores y pregunta si puede sumergir el equipo diariamente. ¿Cómo respondes?','["Asegurar que una certificación IP garantiza cualquier exposición al agua.","Verificar certificación y condiciones oficiales del modelo, explicar límites y recomendar protección según su actividad.","Decir que toda resistencia al polvo implica protección ilimitada al agua."]'::jsonb,1,'La resistencia tiene condiciones de prueba y límites.','No conviertas una certificación en una garantía de uso ilimitado o de cobertura de daños.'),
 ('mix:comp:1','Competencia','comp-compare',5,'Un cliente muestra una comparativa en redes donde un rival aparentemente gana en rendimiento. ¿Cuál es la mejor respuesta?','["Descalificar el rival y recomendar el modelo más caro.","Ignorar la comparación y hablar solo del diseño.","Verificar versiones y fuentes, preguntar qué uso le importa y comparar beneficios relevantes con una prueba equivalente."]'::jsonb,2,'La comparación debe ser justa y relevante.','Verifica los datos y demuestra fortalezas que respondan al uso real.'),
 ('mix:comp:2','Competencia','comp-verify',5,'Un comprador te pide prometer que OPPO supera a otro modelo en todas las aplicaciones. ¿Cómo defiendes tu propuesta?','["Explicar diferencias verificadas, reconocer lo que no has comprobado y demostrar las ventajas concretas para su uso.","Confirmar que OPPO siempre gana para evitar perder la venta.","Usar una prueba de otro modelo como si fuera del equipo ofrecido."]'::jsonb,0,'Diferencia argumentación comercial de afirmaciones absolutas.','Defender la marca no exige inventar ventajas; usa beneficios comprobables y pertinentes.')
 ) v(bank_key,topic,subtopic,difficulty,question,options,correct,hint,feedback);
$$;
create function academy_engine_private.mission_json(m academy_engine_private.mission)
returns jsonb language sql stable set search_path=pg_catalog as $$
 select jsonb_build_object('id',m.id,'step',m.step,'topic',m.topic,'difficulty',m.difficulty,'question',m.question,'options',m.options,'hint',m.hint);
$$;
create function academy_engine_private.status()
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); j academy_engine_private.journey; m academy_engine_private.mission; role text;
begin
 role:=academy_path_private.actor_role();
 if role='master' then return jsonb_build_object('preview',true,'steps',0,'completed_journeys',0); end if;
 perform academy_path_private.require_role(array['promoter']);
 select * into j from academy_engine_private.journey where uid=u order by started_at desc limit 1;
 if j.id is not null then select * into m from academy_engine_private.mission where journey_id=j.id and answered_at is null; end if;
 return jsonb_build_object('steps',coalesce(j.steps_done,0),'started',j.id is not null,'finished',j.completed_at is not null,
 'pending',m.id is not null,'completed_journeys',(select count(*) from academy_engine_private.journey where uid=u and completed_at is not null));
end $$;
create function academy_engine_private.start_mission(p_new boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); j academy_engine_private.journey; m academy_engine_private.mission; prev academy_engine_private.mission; chosen record; phase integer; focus_topic text; focus_sub text; shuffled jsonb; correct_index integer;
begin
 perform academy_path_private.require_role(array['promoter']);
 perform pg_advisory_xact_lock(hashtext('ollie_engine_user'),hashtext(u::text));
 select * into j from academy_engine_private.journey where uid=u order by started_at desc limit 1;
 if j.completed_at is not null and not coalesce(p_new,false) then return jsonb_build_object('finished',true,'steps',20); end if;
 if j.id is null or j.completed_at is not null then insert into academy_engine_private.journey(uid) values(u) returning * into j; end if;
 select * into m from academy_engine_private.mission where journey_id=j.id and answered_at is null;
 if found then return academy_engine_private.mission_json(m); end if;
 perform academy_engine_private.refresh_collective();
 phase:=1+j.steps_done/4;
 select * into prev from academy_engine_private.mission where journey_id=j.id and step=j.steps_done+1 order by answered_at desc nulls last limit 1;
 if prev.id is not null and prev.passed=false and (select count(*) from academy_engine_private.mission where journey_id=j.id and step=j.steps_done+1 and passed=false)%3<>0
 then focus_topic:=prev.topic; focus_sub:=prev.subtopic;
 else select f.topic,f.subtopic into focus_topic,focus_sub from academy_engine_private.focus(u) f
 order by f.priority - case when prev.id is not null and f.topic=prev.topic then 0.5 else 0 end desc,md5(f.topic||j.id::text) limit 1;
 end if;
 select p.* into chosen from academy_engine_private.pool() p
 where p.topic=focus_topic and p.question is not null and jsonb_typeof(p.options)='array' and p.correct>=0 and p.correct<jsonb_array_length(p.options)
 order by abs(p.difficulty-phase),case when prev.bank_key=p.bank_key then 1 else 0 end,
 (select count(*) from academy_engine_private.mission x where x.journey_id=j.id and x.bank_key=p.bank_key),
 case when p.subtopic=focus_sub and focus_sub<>'' then 0 else 1 end, random() limit 1;
 if not found then raise exception 'No hay misión disponible'; end if;
 select jsonb_agg(x.val order by x.pos),max(x.pos-1) filter(where x.ord=chosen.correct+1)
 into shuffled,correct_index from (select e.val,e.ord,row_number()over(order by random()) pos from jsonb_array_elements(chosen.options) with ordinality e(val,ord)) x;
 insert into academy_engine_private.mission(journey_id,step,topic,subtopic,bank_key,difficulty,question,options,correct,hint,feedback)
 values(j.id,j.steps_done+1,chosen.topic,chosen.subtopic,chosen.bank_key,phase,chosen.question,shuffled,correct_index,coalesce(chosen.hint,''),coalesce(chosen.feedback,'')) returning * into m;
 return academy_engine_private.mission_json(m);
end $$;
create function academy_engine_private.answer_mission(p_id uuid,p_choice integer)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); j academy_engine_private.journey; m academy_engine_private.mission; ok boolean;
begin
 perform academy_path_private.require_role(array['promoter']);
 perform pg_advisory_xact_lock(hashtext('ollie_engine_user'),hashtext(u::text));
 select x.* into m from academy_engine_private.mission x join academy_engine_private.journey y on y.id=x.journey_id where x.id=p_id and y.uid=u;
 if not found then raise exception 'Misión no disponible' using errcode='42501'; end if;
 select * into j from academy_engine_private.journey where id=m.journey_id;
 if m.answered_at is null then
  if p_choice is null or p_choice<0 or p_choice>=jsonb_array_length(m.options) then raise exception 'Respuesta inválida' using errcode='22023'; end if;
  if j.completed_at is not null or j.steps_done+1<>m.step then raise exception 'Misión no vigente'; end if;
  ok:=p_choice=m.correct;
  update academy_engine_private.mission set choice=p_choice,passed=ok,answered_at=now() where id=m.id returning * into m;
  if ok then update academy_engine_private.journey set steps_done=steps_done+1,completed_at=case when steps_done=19 then now() end where id=j.id returning * into j; end if;
 end if;
 return jsonb_build_object('passed',m.passed,'explanation',m.feedback,'correct_option',m.options->m.correct,'steps',j.steps_done,'finished',j.completed_at is not null);
end $$;
create function academy_engine_private.recommendation()
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid();
begin
 perform academy_path_private.require_role(array['promoter']);
 return (select jsonb_build_object('topics',jsonb_agg(f.topic),'subtopics',jsonb_agg(f.subtopic)) from (select * from academy_engine_private.focus(u) order by priority desc limit 2) f);
end $$;
create function academy_engine_private.daily_tip()
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); today date:=(now() at time zone 'America/Mexico_City')::date; focus_topic text; selected_tip jsonb;
begin
 perform academy_path_private.require_role(array['promoter','master','supervisor']);
 perform pg_advisory_xact_lock(hashtext('academy_daily_tip'),hashtext(u::text));
 select d.tip into selected_tip from academy_path_private.daily_tip d where d.uid=u and d.tip_day=today;
 if found then return jsonb_build_array(selected_tip); end if;
 if academy_path_private.actor_role()='promoter' then select f.topic into focus_topic from academy_engine_private.focus(u) f order by f.priority desc limit 1; end if;
 select k.academy_tip into selected_tip from public.oli_knowledge k
 left join lateral (select max(d.tip_day) last_seen from academy_path_private.daily_tip d where d.uid=u and d.tip_id=k.academy_tip->>'id') seen on true
 where k.approved and k.academy_tip is not null and nullif(k.academy_tip->>'id','') is not null
 order by (seen.last_seen is not null),case when seen.last_seen is null and k.academy_tip->>'topic'=focus_topic then 0 else 1 end,seen.last_seen asc nulls first,md5(u::text||today::text||(k.academy_tip->>'id')) limit 1;
 if selected_tip is null then return '[]'::jsonb; end if;
 insert into academy_path_private.daily_tip(uid,tip_day,tip_id,tip) values(u,today,selected_tip->>'id',selected_tip);
 return jsonb_build_array(selected_tip);
end $$;
create function academy_engine_private.staff_detail(p_uid uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); r text:=academy_path_private.actor_role();
begin
 if r not in ('master','supervisor') or not exists(select 1 from public.academy_staff s where s.user_id=u and s.active and (s.role='master' or s.can_progress))
 or (r='supervisor' and not exists(select 1 from public.academy_team t where t.supervisor_id=u and t.advisor_id=p_uid))
 or exists(select 1 from public.academy_staff s where s.user_id=p_uid and s.active)
 then raise exception 'Acceso denegado' using errcode='42501'; end if;
 return jsonb_build_object('topics',(select jsonb_agg(jsonb_build_object('topic',f.topic,'mastery',case when f.mastery is not null then round(f.mastery*100) end,'observations',f.observations,'focus',f.subtopic) order by f.priority desc) from academy_engine_private.focus(p_uid) f),
 'journeys',(select count(*) from academy_engine_private.journey where uid=p_uid and completed_at is not null),
 'steps',coalesce((select j.steps_done from academy_engine_private.journey j where j.uid=p_uid order by j.started_at desc limit 1),0),
 'months',(select coalesce(jsonb_agg(to_jsonb(a) order by a.month_key desc,a.topic),'[]'::jsonb) from (
 select to_char(date_trunc('month',e.happened at time zone 'America/Mexico_City'),'YYYY-MM') as month_key,e.topic,
 round(sum(e.good*e.weight)/nullif(sum(e.total*e.weight),0)*100) mastery,sum(e.total) observations
 from academy_engine_private.evidence(p_uid,now()-interval '100 days',now()) e group by 1,2 having sum(e.total)>=3 order by 1 desc,2 limit 20 ) a),
 'sources',(select coalesce(jsonb_agg(to_jsonb(a)),'[]'::jsonb) from (select e.source,sum(e.total) observations from academy_engine_private.evidence(p_uid,now()-interval '90 days',now()) e group by e.source) a));
end $$;
create function academy_engine_private.staff_page(p_offset integer,p_limit integer)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); r text:=academy_path_private.actor_role();
begin
 if r not in ('master','supervisor') or not exists(select 1 from public.academy_staff s where s.user_id=u and s.active and (s.role='master' or s.can_progress))
 then raise exception 'Acceso denegado' using errcode='42501'; end if;
 return (with allowed as materialized (
 select a.id from auth.users a where not exists(select 1 from public.academy_staff s where s.user_id=a.id and s.active)
 and (r='master' or exists(select 1 from public.academy_team t where t.supervisor_id=u and t.advisor_id=a.id))
 ), data as (
 select a.id uid,j.steps_done steps,j.completed_at is not null finished,j.started_at
 from allowed a left join lateral (select * from academy_engine_private.journey x where x.uid=a.id order by x.started_at desc limit 1) j on true
 ), page as (select * from data order by started_at desc nulls last,uid offset greatest(0,coalesce(p_offset,0)) limit least(50,greatest(1,coalesce(p_limit,20))))
 select jsonb_build_object('count',(select count(*) from data),'started',(select count(*) from data where started_at is not null),
 'finished',(select count(*) from data where finished),'rows',coalesce((select jsonb_agg(to_jsonb(p) order by p.started_at desc nulls last,p.uid) from page p),'[]'::jsonb)));
end $$;
create function academy_engine_private.collective()
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 perform academy_path_private.require_role(array['master']);
 if not exists(select 1 from public.academy_staff s where s.user_id=auth.uid() and s.active and s.role='master') then raise exception 'Acceso denegado' using errcode='42501'; end if;
 perform academy_engine_private.refresh_collective();
 return (select jsonb_agg(jsonb_build_object('topic',topic,'participants',case when participants>=5 then participants end,'mastery',case when participants>=5 then round(mastery*100) end,'refreshed_at',refreshed_at) order by mastery nulls last) from academy_engine_private.collective_cache);
end $$;
revoke execute on all functions in schema academy_engine_private from public,anon,authenticated;
grant execute on function academy_engine_private.status() to authenticated;
create function public.academy_engine_status() returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.status(); $$;
revoke execute on function public.academy_engine_status() from public,anon,authenticated;
grant execute on function public.academy_engine_status() to authenticated;
grant execute on function academy_engine_private.start_mission(boolean) to authenticated;
create function public.academy_engine_start_mission(p_new boolean default false) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.start_mission(p_new); $$;
revoke execute on function public.academy_engine_start_mission(boolean) from public,anon,authenticated;
grant execute on function public.academy_engine_start_mission(boolean) to authenticated;
grant execute on function academy_engine_private.answer_mission(uuid,integer) to authenticated;
create function public.academy_engine_answer_mission(p_id uuid,p_choice integer) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.answer_mission(p_id,p_choice); $$;
revoke execute on function public.academy_engine_answer_mission(uuid,integer) from public,anon,authenticated;
grant execute on function public.academy_engine_answer_mission(uuid,integer) to authenticated;
grant execute on function academy_engine_private.recommendation() to authenticated;
create function public.academy_engine_recommendation() returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.recommendation(); $$;
revoke execute on function public.academy_engine_recommendation() from public,anon,authenticated;
grant execute on function public.academy_engine_recommendation() to authenticated;
grant execute on function academy_engine_private.daily_tip() to authenticated;
create function public.academy_engine_daily_tip() returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.daily_tip(); $$;
revoke execute on function public.academy_engine_daily_tip() from public,anon,authenticated;
grant execute on function public.academy_engine_daily_tip() to authenticated;
grant execute on function academy_engine_private.staff_detail(uuid) to authenticated;
create function public.academy_engine_staff_detail(p_uid uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.staff_detail(p_uid); $$;
revoke execute on function public.academy_engine_staff_detail(uuid) from public,anon,authenticated;
grant execute on function public.academy_engine_staff_detail(uuid) to authenticated;
grant execute on function academy_engine_private.staff_page(integer,integer) to authenticated;
create function public.academy_engine_staff_page(p_offset integer default 0,p_limit integer default 20) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.staff_page(p_offset,p_limit); $$;
revoke execute on function public.academy_engine_staff_page(integer,integer) from public,anon,authenticated;
grant execute on function public.academy_engine_staff_page(integer,integer) to authenticated;
grant execute on function academy_engine_private.collective() to authenticated;
create function public.academy_engine_collective() returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.collective(); $$;
revoke execute on function public.academy_engine_collective() from public,anon,authenticated;
grant execute on function public.academy_engine_collective() to authenticated;
notify pgrst,'reload schema';



-- Adaptive follow-up selection, scoped report and question recommendations.
create or replace function academy_engine_private.recommendation()
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid();
begin
 perform academy_path_private.require_role(array['promoter']);
 return (with top as materialized (select * from academy_engine_private.focus(u) order by priority desc limit 2)
 select jsonb_build_object('topics',(select jsonb_agg(f.topic order by f.priority desc) from top f),
 'subtopics',(select jsonb_agg(f.subtopic order by f.priority desc) from top f),
 'cr_ids',(select coalesce(jsonb_agg(b.id order by b.id),'[]'::jsonb) from academy_path_private.cr_bank b left join academy_path_private.quest_bank q on q.id=b.quest_id where coalesce(q.topic,b.category) in(select topic from top))));
end $$;
create or replace function academy_path_private.next_topic(u uuid)
returns text language sql stable security definer set search_path=pg_catalog as $$
 select topic from academy_engine_private.focus(u) order by priority desc limit 1;
$$;
revoke execute on function academy_path_private.next_topic(uuid) from public,anon,authenticated;
create function academy_engine_private.staff_scope(p_ids uuid[],p_offset integer,p_limit integer)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid(); r text:=academy_path_private.actor_role();
begin
 if r not in ('master','supervisor') or not exists(select 1 from public.academy_staff s where s.user_id=u and s.active and (s.role='master' or s.can_progress))
 then raise exception 'Acceso denegado' using errcode='42501'; end if;
 if coalesce(cardinality(p_ids),0)>10000 then raise exception 'Consulta demasiado amplia'; end if;
 return (with allowed as materialized (
 select a.id from auth.users a where a.id=any(p_ids) and not exists(select 1 from public.academy_staff s where s.user_id=a.id and s.active)
 and (r='master' or exists(select 1 from public.academy_team t where t.supervisor_id=u and t.advisor_id=a.id))
 ), data as (
 select a.id uid,j.steps_done steps,j.completed_at is not null finished,j.started_at
 from allowed a left join lateral (select * from academy_engine_private.journey x where x.uid=a.id order by x.started_at desc limit 1) j on true
 ), page as (select * from data order by started_at desc nulls last,uid offset greatest(0,coalesce(p_offset,0)) limit least(50,greatest(1,coalesce(p_limit,20))))
 select jsonb_build_object('count',(select count(*) from data),'started',(select count(*) from data where started_at is not null),
 'finished',(select count(*) from data where finished),'rows',coalesce((select jsonb_agg(to_jsonb(p) order by p.started_at desc nulls last,p.uid) from page p),'[]'::jsonb)));
end $$;
revoke execute on function academy_engine_private.staff_scope(uuid[],integer,integer) from public,anon,authenticated;
grant execute on function academy_engine_private.staff_scope(uuid[],integer,integer) to authenticated;
create function public.academy_engine_staff_scope(p_ids uuid[],p_offset integer default 0,p_limit integer default 20) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select academy_engine_private.staff_scope(p_ids,p_offset,p_limit); $$;
revoke execute on function public.academy_engine_staff_scope(uuid[],integer,integer) from public,anon,authenticated;
grant execute on function public.academy_engine_staff_scope(uuid[],integer,integer) to authenticated;
notify pgrst,'reload schema';
