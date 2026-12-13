-- Brisa · Notificación al personal cuando empieza y cuando termina el modo guardia
-- Ejecutar UNA vez en Supabase > SQL Editor (después de push.sql). Se puede volver a ejecutar sin problema.
-- Reutiliza la clave secreta que ya está configurada en push.sql: no hace falta copiar ninguna clave.
-- No borra ni modifica datos.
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
    create or replace function public.push_hook_guardia()
    returns trigger language plpgsql security definer set search_path = public as $b$
    begin
      if new.kind is distinct from 'guardia' then return new; end if;
      if tg_op = 'INSERT' and not coalesce(new.active, false) then return new; end if;
      if tg_op = 'UPDATE' and coalesce(old.active, false) = coalesce(new.active, false) then return new; end if;
      perform net.http_post(
        url     := 'https://dadowiuwtdkrgjhxvtvz.supabase.co/functions/v1/send-push',
        body    := jsonb_build_object('type', 'guardia'),
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', %L)
      );
      return new;
    exception when others then
      return new; -- un fallo del aviso nunca impide activar o desactivar la guardia
    end $b$;
  $f$, secret);
end $$;

drop trigger if exists push_guardia on public.site_alerts;
create trigger push_guardia after insert or update on public.site_alerts
  for each row execute function public.push_hook_guardia();
