-- Brisa · Notificaciones push (avisos con la app cerrada)
-- Ejecutar UNA vez en Supabase > SQL Editor, DESPUÉS de reemplazar CLAVE_SECRETA_DEL_AVISO
-- por el valor de PUSH_HOOK_SECRET (te lo pasa quien configura el sistema; no lo subas a GitHub).

create extension if not exists pg_net;

-- Celulares suscriptos a los avisos
create table if not exists public.push_subs (
  endpoint   text primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       text,
  p256dh     text not null,
  auth       text not null,
  created_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;
-- Sin políticas: nadie la lee desde la página; solo las funciones de abajo y el servidor.

create or replace function public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'No autenticado'; end if;
  insert into push_subs (endpoint, user_id, role, p256dh, auth)
  values (p_endpoint, auth.uid(), (select role from profiles where id = auth.uid()), p_p256dh, p_auth)
  on conflict (endpoint) do update
    set user_id = excluded.user_id, role = excluded.role, p256dh = excluded.p256dh,
        auth = excluded.auth, created_at = now();
end $$;

create or replace function public.delete_push_sub(p_endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from push_subs where endpoint = p_endpoint and user_id = auth.uid();
$$;

revoke all on function public.save_push_sub(text, text, text) from public, anon;
revoke all on function public.delete_push_sub(text) from public, anon;
grant execute on function public.save_push_sub(text, text, text) to authenticated;
grant execute on function public.delete_push_sub(text) to authenticated;

-- Llama a la función "send-push" cuando hay un pedido de ayuda o se activa el protocolo
create or replace function public.push_hook()
returns trigger language plpgsql security definer set search_path = public as $$
declare b jsonb;
begin
  if tg_table_name = 'helps' then
    b := jsonb_build_object('type', 'help', 'id', new.id);
  elsif tg_table_name = 'site_alerts' then
    if new.kind is distinct from 'protocolo' or not coalesce(new.active, false)
       or (tg_op = 'UPDATE' and coalesce(old.active, false)) then
      return new;
    end if;
    b := jsonb_build_object('type', 'protocol');
  else
    return new;
  end if;
  perform net.http_post(
    url     := 'https://dadowiuwtdkrgjhxvtvz.supabase.co/functions/v1/send-push',
    body    := b,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', 'CLAVE_SECRETA_DEL_AVISO')
  );
  return new;
exception when others then
  return new; -- un fallo del aviso nunca debe impedir que se guarde la alerta
end $$;

drop trigger if exists push_helps on public.helps;
create trigger push_helps after insert on public.helps
  for each row execute function public.push_hook();

drop trigger if exists push_site on public.site_alerts;
create trigger push_site after insert or update on public.site_alerts
  for each row execute function public.push_hook();
