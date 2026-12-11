-- Brisa · Asegura que los avisos lleguen en tiempo real a todos los dispositivos.
-- Se puede ejecutar las veces que quieras en Supabase > SQL Editor: si ya está activo, no cambia nada.
do $$
declare t text;
begin
  foreach t in array array['helps','site_alerts','notifications','news','items','movements','attendance','reports','students','templates','activities','app_settings','protocol_presets'] loop
    if to_regclass('public.'||t) is not null
       and not exists (select 1 from pg_publication_tables
                       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
      raise notice 'Tiempo real activado para %', t;
    end if;
  end loop;
end $$;

-- Para revisar: lista las tablas que ya envían cambios en tiempo real.
select tablename from pg_publication_tables
where pubname = 'supabase_realtime' and schemaname = 'public'
order by tablename;
