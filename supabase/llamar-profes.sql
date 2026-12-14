-- Brisa · Llamar a los profes (14/12)
-- Botón del Laboratorio DEV que hace sonar el teléfono de los profes para que miren la app.
-- Solo AGREGA cosas (tablas, funciones y un aviso push nuevo). No borra ni modifica datos.
-- Se puede ejecutar más de una vez sin problema.
-- Requisito: haber ejecutado antes push.sql (las notificaciones ya funcionan).

create table if not exists public.pings (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  by_id      uuid default auth.uid(),
  by_name    text,
  roles      text[] not null,
  message    text
);

create table if not exists public.ping_acks (
  ping_id uuid not null references public.pings(id) on delete cascade,
  user_id uuid not null,
  name    text,
  role    text,
  at      timestamptz not null default now(),
  primary key (ping_id, user_id)
);

-- Llamado a una sola persona (14/12)
alter table public.pings add column if not exists to_user uuid;
alter table public.pings add column if not exists to_name text;

alter table public.pings enable row level security;
alter table public.ping_acks enable row level security;

drop policy if exists pings_select on public.pings;
create policy pings_select on public.pings for select to authenticated using (true);
drop policy if exists ping_acks_select on public.ping_acks;
create policy ping_acks_select on public.ping_acks for select to authenticated using (true);
-- No hay políticas de insert/update/delete: todo pasa por las funciones de abajo.

grant select on public.pings, public.ping_acks to authenticated;

-- Enviar un llamado (solo desarrolladores)
create or replace function public.send_ping(p_roles text[], p_msg text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_name text; v_id uuid;
begin
  select name into v_name from public.profiles
   where id = auth.uid() and role = 'DEV' and coalesce(active, true);
  if not found then raise exception 'Solo los desarrolladores pueden llamar a los profes.'; end if;
  if p_roles is null or cardinality(p_roles) = 0 then raise exception 'Elegí a quién llamar.'; end if;
  if exists (select 1 from public.pings where by_id = auth.uid() and created_at > now() - interval '10 seconds') then
    raise exception 'Esperá unos segundos antes de volver a llamar.';
  end if;
  insert into public.pings (by_id, by_name, roles, message)
  values (auth.uid(), v_name, p_roles, nullif(left(trim(coalesce(p_msg, '')), 160), ''))
  returning id into v_id;
  return v_id;
end $$;

-- Llamar a una sola persona (solo desarrolladores)
create or replace function public.send_ping_to(p_user uuid, p_msg text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_name text; v_to record; v_id uuid;
begin
  select name into v_name from public.profiles
   where id = auth.uid() and role = 'DEV' and coalesce(active, true);
  if not found then raise exception 'Solo los desarrolladores pueden llamar a los profes.'; end if;
  select id, name, role into v_to from public.profiles where id = p_user and coalesce(active, true);
  if not found then raise exception 'Esa persona no existe o está desactivada.'; end if;
  if exists (select 1 from public.pings where by_id = auth.uid() and created_at > now() - interval '10 seconds') then
    raise exception 'Esperá unos segundos antes de volver a llamar.';
  end if;
  insert into public.pings (by_id, by_name, roles, message, to_user, to_name)
  values (auth.uid(), v_name, array[v_to.role], nullif(left(trim(coalesce(p_msg, '')), 160), ''), v_to.id, v_to.name)
  returning id into v_id;
  return v_id;
end $$;

-- "Ya la miré"
create or replace function public.ack_ping(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_name text; v_role text;
begin
  select name, role into v_name, v_role from public.profiles where id = auth.uid();
  if not found then raise exception 'No autorizado'; end if;
  insert into public.ping_acks (ping_id, user_id, name, role)
  values (p_id, auth.uid(), v_name, v_role)
  on conflict (ping_id, user_id) do nothing;
end $$;

revoke all on function public.send_ping(text[], text) from public, anon;
revoke all on function public.ack_ping(uuid) from public, anon;
revoke all on function public.send_ping_to(uuid, text) from public, anon;
grant execute on function public.send_ping_to(uuid, text) to authenticated;
grant execute on function public.send_ping(text[], text) to authenticated;
grant execute on function public.ack_ping(uuid) to authenticated;

-- Tiempo real (para que la app lo vea al instante)
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'pings') then
      execute 'alter publication supabase_realtime add table public.pings';
    end if;
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ping_acks') then
      execute 'alter publication supabase_realtime add table public.ping_acks';
    end if;
  end if;
end $$;

-- Aviso push (llega aunque la app esté cerrada). Usa la misma clave que push.sql.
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
    create or replace function public.push_hook_ping()
    returns trigger language plpgsql security definer set search_path = public as $b$
    begin
      perform net.http_post(
        url     := 'https://dadowiuwtdkrgjhxvtvz.supabase.co/functions/v1/send-push',
        body    := jsonb_build_object('type', 'ping', 'id', new.id),
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', %L)
      );
      return new;
    exception when others then
      return new; -- un fallo del aviso nunca impide guardar el llamado
    end $b$;
  $f$, secret);
end $$;

drop trigger if exists push_ping on public.pings;
create trigger push_ping after insert on public.pings
  for each row execute function public.push_hook_ping();
