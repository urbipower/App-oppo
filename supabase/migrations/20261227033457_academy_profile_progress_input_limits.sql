-- Already validated on the linked Supabase project. No existing rows changed.
alter table public.asesores add constraint academy_profile_input_limits_v1 check (
char_length(email) <= 254
and (name is null or char_length(name) <= 200)
and (nombre is null or char_length(nombre) <= 200)
and (store is null or char_length(store) <= 200)
and (tienda is null or char_length(tienda) <= 200)
and xp >= 0 and racha >= 0 and (streak_days is null or streak_days >= 0)
and (starter_ollie is null or char_length(starter_ollie) <= 80)
and (active_ollie is null or char_length(active_ollie) <= 80)
and char_length(ollie_inicial) <= 80 and char_length(ollie_activo) <= 80
and jsonb_typeof(dias_activos) = 'array' and jsonb_typeof(medallas) = 'array'
and jsonb_typeof(cursos_completados) = 'array' and jsonb_typeof(clientes_convencidos) = 'array'
and jsonb_typeof(pruebas_completadas) = 'array'
and (active_days is null or jsonb_typeof(active_days) = 'array')
and (demo_unlocked_ollies is null or jsonb_typeof(demo_unlocked_ollies) = 'array')
and (completed_model_courses is null or jsonb_typeof(completed_model_courses) = 'array')
and (convinced_model_clients is null or jsonb_typeof(convinced_model_clients) = 'array')
and octet_length(jsonb_build_array(dias_activos,medallas,cursos_completados,clientes_convencidos,pruebas_completadas,active_days,demo_unlocked_ollies,completed_model_courses,convinced_model_clients)::text) <= 262144
);
alter table public.advisor_progress add constraint academy_progress_input_limits_v1 check (
char_length(advisor_key) <= 254 and char_length(advisor_name) <= 200 and char_length(store_name) <= 200
and xp >= 0 and streak >= 0 and deals_closed >= 0
and jsonb_typeof(completed_courses) = 'array' and jsonb_typeof(convinced_clients) = 'array'
and octet_length(jsonb_build_array(completed_courses,convinced_clients)::text) <= 262144
);
