-- Brisa · Momentos (16/12)
-- Coordinación y desarrolladores activan un "Momento" (por ejemplo ¡MOMENTO PILETA!):
-- a todos les aparece una animación con música, y queda marcado dónde está todo el club.
-- Solo AGREGA cosas (tabla, funciones y un aviso push). No borra ni modifica datos.
-- Se puede ejecutar más de una vez. Requisito: haber ejecutado push.sql.

create table if not exists public.moments (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  by_id      uuid default auth.uid(),
  by_name    text,
  kind       text,
  title      text not null,
  emoji      text,
  place      text,
  message    text,
  active     boolean not null default true,
  ended_at   timestamptz,
  ended_by   text
);
create index if not exists moments_created_idx on public.moments (created_at desc);

alter table public.moments enable row level security;
drop policy if exists moments_select on public.moments;
create policy moments_select on public.moments for select to authenticated using (true);
grant select on public.moments to authenticated;
-- Sin insert/update/delete directos: todo pasa por las funciones de abajo.

create or replace function public.brisa_can_moment() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and coalesce(active, true)
                   and role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA'));
$$;

create or replace function public.start_moment(p_kind text, p_title text, p_emoji text, p_place text, p_msg text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_name text; v_id uuid;
begin
  if not public.brisa_can_moment() then raise exception 'Solo coordinación y desarrolladores pueden activar un momento.'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Poné un nombre para el momento.'; end if;
  if exists (select 1 from public.moments where created_at > now() - interval '15 seconds') then
    raise exception 'Esperá unos segundos antes de activar otro momento.';
  end if;
  select name into v_name from public.profiles where id = auth.uid();
  update public.moments set active = false, ended_at = now(), ended_by = v_name where active;
  insert into public.moments (by_id, by_name, kind, title, emoji, place, message)
  values (auth.uid(), v_name, left(coalesce(p_kind, 'otro'), 30), left(trim(p_title), 60), left(coalesce(p_emoji, '🎉'), 8),
          nullif(left(trim(coalesce(p_place, '')), 80), ''), nullif(left(trim(coalesce(p_msg, '')), 200), ''))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.end_moment()
returns void language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  if not public.brisa_can_moment() then raise exception 'Solo coordinación y desarrolladores pueden terminar un momento.'; end if;
  select name into v_name from public.profiles where id = auth.uid();
  update public.moments set active = false, ended_at = now(), ended_by = v_name where active;
end $$;

revoke all on function public.start_moment(text, text, text, text, text) from public, anon;
revoke all on function public.end_moment() from public, anon;
grant execute on function public.start_moment(text, text, text, text, text) to authenticated;
grant execute on function public.end_moment() to authenticated;
grant execute on function public.brisa_can_moment() to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'moments') then
    execute 'alter publication supabase_realtime add table public.moments';
  end if;
end $$;

-- Aviso push al empezar un momento (llega aunque la app esté cerrada)
do $$
declare src text; secret text;
begin
  if to_regprocedure('public.push_hook()') is null then
    raise notice 'No está push.sql: los momentos funcionan, pero sin notificación con la app cerrada.';
    return;
  end if;
  src := pg_get_functiondef('public.push_hook()'::regprocedure);
  secret := substring(src from '''x-push-secret'',\s*''([^'']+)''');
  if secret is null or secret = 'CLAVE_SECRETA_DEL_AVISO' then
    raise notice 'No se encontró la clave de las notificaciones: los momentos funcionan, pero sin notificación con la app cerrada.';
    return;
  end if;
  execute format($f$
    create or replace function public.push_hook_moment()
    returns trigger language plpgsql security definer set search_path = public as $b$
    begin
      perform net.http_post(
        url     := 'https://dadowiuwtdkrgjhxvtvz.supabase.co/functions/v1/send-push',
        body    := jsonb_build_object('type', 'moment', 'id', new.id),
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', %L));
      return new;
    exception when others then return new;
    end $b$;
  $f$, secret);
  execute 'drop trigger if exists push_moment on public.moments';
  execute 'create trigger push_moment after insert on public.moments for each row execute function public.push_hook_moment()';
end $$;
