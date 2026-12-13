-- Brisa · Elegir la contraseña de una cuenta al crearla o al resetearla
-- Ejecutar UNA vez en Supabase > SQL Editor. Se puede volver a ejecutar sin problema.
-- Solo pueden usarla quienes administran cuentas, sobre los roles que les corresponden.
-- La cuenta "genadev" no se puede modificar y nadie puede cambiar la suya desde acá.

create extension if not exists pgcrypto with schema extensions;

create or replace function public.set_user_password(p_user uuid, p_password text, p_must_change boolean default false)
returns void language plpgsql security definer set search_path = public, extensions, auth as $$
declare me text; t record;
begin
  select role into me from public.profiles where id = auth.uid() and active;
  if me is null or me not in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA') then
    raise exception 'Sin permiso para cambiar contraseñas.';
  end if;
  select id, role, username into t from public.profiles where id = p_user;
  if t.id is null then raise exception 'La cuenta no existe.'; end if;
  if t.id = auth.uid() then raise exception 'Tu propia contraseña cambiala desde tu cuenta.'; end if;
  if lower(coalesce(t.username, '')) = 'genadev' then raise exception 'La cuenta Genadev está protegida.'; end if;
  if not (
       me = 'DEV'
    or (me = 'COORD_GENERAL' and t.role in ('COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'))
    or (me = 'COORD_ESCUELA' and t.role in ('PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'))
  ) then raise exception 'Sin permiso para administrar esta cuenta.'; end if;
  if length(coalesce(p_password, '')) < 8 then raise exception 'La contraseña debe tener al menos 8 caracteres.'; end if;

  update auth.users set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')), updated_at = now()
  where id = p_user;
  update public.profiles set must_change = coalesce(p_must_change, false) where id = p_user;
end $$;

revoke all on function public.set_user_password(uuid, text, boolean) from public, anon;
grant execute on function public.set_user_password(uuid, text, boolean) to authenticated;
