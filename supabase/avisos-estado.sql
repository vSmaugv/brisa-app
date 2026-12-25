-- Brisa · Estado de los avisos (notificaciones con la app cerrada)
-- Ejecutar UNA vez en Supabase > SQL Editor, DESPUÉS de push.sql. Se puede volver a ejecutar sin problema.
-- Reutiliza la clave secreta que ya está en push.sql: no hace falta copiar ninguna clave.
-- No borra ni modifica datos existentes: solo agrega columnas y funciones nuevas.
--
-- Qué agrega:
--   * Cada celular registrado guarda qué tipo de dispositivo es y cuándo se renovó por última vez.
--   * save_push_sub2: registra/renueva el celular (la app lo llama cada vez que se abre).
--   * push_status(): lista de todo el personal con sus avisos (solo DEV y coordinación).
--   * push_test(): manda un aviso de prueba al propio celular (unos segundos después, para poder cerrar la app).

alter table public.push_subs add column if not exists platform  text;
alter table public.push_subs add column if not exists last_seen timestamptz not null default now();

create or replace function public.save_push_sub2(p_endpoint text, p_p256dh text, p_auth text, p_platform text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'No autenticado'; end if;
  if coalesce(length(p_endpoint), 0) < 10 or length(p_endpoint) > 1000 then raise exception 'Suscripción inválida'; end if;
  insert into push_subs (endpoint, user_id, role, p256dh, auth, platform, last_seen)
  values (p_endpoint, auth.uid(), (select role from profiles where id = auth.uid()), p_p256dh, p_auth, left(p_platform, 40), now())
  on conflict (endpoint) do update
    set user_id = excluded.user_id, role = excluded.role, p256dh = excluded.p256dh,
        auth = excluded.auth, platform = coalesce(excluded.platform, push_subs.platform), last_seen = now();
end $$;
revoke all on function public.save_push_sub2(text, text, text, text) from public, anon;
grant execute on function public.save_push_sub2(text, text, text, text) to authenticated;

create or replace function public.push_status()
returns table (user_id uuid, name text, username text, role text, devices int, platforms text, last_seen timestamptz)
language plpgsql security definer set search_path = public as $$
declare me text;
begin
  select p.role into me from profiles p where p.id = auth.uid() and p.active;
  if me is null or me not in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA') then
    raise exception 'Solo DEV y coordinación pueden ver el estado de los avisos';
  end if;
  return query
    select p.id, p.name::text, p.username::text, p.role::text,
           count(s.endpoint)::int,
           string_agg(distinct coalesce(s.platform, 'otro'), ', ') filter (where s.endpoint is not null),
           max(s.last_seen)
    from profiles p
    left join push_subs s on s.user_id = p.id
    where p.active
    group by p.id, p.name, p.username, p.role
    order by count(s.endpoint) = 0 desc, p.name;
end $$;
revoke all on function public.push_status() from public, anon;
grant execute on function public.push_status() to authenticated;

-- Aviso de prueba al propio celular
create table if not exists public.push_tests (user_id uuid primary key, at timestamptz not null default now());
alter table public.push_tests enable row level security;

do $$
declare src text; secret text;
begin
  if to_regprocedure('public.push_hook()') is null then
    raise exception 'Primero tenés que ejecutar push.sql (notificaciones push).';
  end if;
  src := pg_get_functiondef('public.push_hook()'::regprocedure);
  secret := substring(src from '''x-push-secret'',\s*''([^'']+)''');
  if secret is null or secret = 'CLAVE_SECRETA_DEL_AVISO' then
    raise exception 'No se encontró la clave de las notificaciones en push_hook: revisá que push.sql se haya ejecutado con la clave.';
  end if;
  execute format($f$
    create or replace function public.push_test()
    returns int language plpgsql security definer set search_path = public as $b$
    declare n int;
    begin
      if auth.uid() is null then raise exception 'No autenticado'; end if;
      if exists (select 1 from push_tests where user_id = auth.uid() and at > now() - interval '15 seconds') then
        raise exception 'Esperá unos segundos antes de volver a probar.';
      end if;
      insert into push_tests (user_id, at) values (auth.uid(), now())
        on conflict (user_id) do update set at = now();
      select count(*) into n from push_subs where user_id = auth.uid();
      if n = 0 then return 0; end if;
      perform net.http_post(
        url     := 'https://dadowiuwtdkrgjhxvtvz.supabase.co/functions/v1/send-push',
        body    := jsonb_build_object('type', 'test', 'user', auth.uid()),
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', %L)
      );
      return n;
    end $b$;
  $f$, secret);
end $$;
revoke all on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;

-- Comprobación: cuántos celulares hay registrados por rol
select role, count(*) as celulares from public.push_subs group by role order by role;
