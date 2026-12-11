-- Brisa · Eliminar cuentas del personal de forma definitiva
-- Pegar y ejecutar UNA vez en Supabase > SQL Editor.
-- La cuenta con usuario "genadev" queda protegida: nadie puede eliminarla.

create or replace function public.delete_user(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  me record;
  t  record;
  r  record;
begin
  -- Quién pide la eliminación
  select role, active into me from public.profiles where id = auth.uid();
  if me is null or not me.active then
    raise exception 'Sin permiso para eliminar cuentas.';
  end if;
  if p_id = auth.uid() then
    raise exception 'No podés eliminar tu propia cuenta.';
  end if;

  -- Cuenta a eliminar
  select id, username, role into t from public.profiles where id = p_id;
  if t is null then
    raise exception 'La cuenta no existe o ya fue eliminada.';
  end if;
  if lower(coalesce(t.username, '')) = 'genadev' then
    raise exception 'La cuenta Genadev está protegida y no se puede eliminar.';
  end if;

  -- Misma jerarquía que para activar/desactivar
  if not (
       me.role = 'DEV'
    or (me.role = 'COORD_GENERAL' and t.role in ('COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'))
    or (me.role = 'COORD_ESCUELA' and t.role in ('PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'))
  ) then
    raise exception 'Sin permiso para eliminar esta cuenta.';
  end if;

  -- Conserva los registros de la persona (movimientos, solicitudes, etc.):
  -- en las tablas que apuntan a su cuenta, se deja vacío el vínculo.
  for r in
    select c.conrelid::regclass as tbl, a.attname as col
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f'
      and array_length(c.conkey, 1) = 1
      and c.connamespace = 'public'::regnamespace
      and c.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass)
      and c.confdeltype in ('a', 'r')          -- sin "on delete cascade / set null"
      and c.conrelid <> 'public.profiles'::regclass
  loop
    begin
      execute format('update %s set %I = null where %I = $1', r.tbl, r.col, r.col) using p_id;
    exception when others then
      raise exception 'No se puede eliminar: la tabla % guarda registros de esta persona que no se pueden modificar (%).', r.tbl, sqlerrm;
    end;
  end loop;

  delete from public.profiles where id = p_id;
  delete from auth.users where id = p_id;   -- borra también sus sesiones e inicio de sesión
end;
$$;

revoke all on function public.delete_user(uuid) from public, anon;
grant execute on function public.delete_user(uuid) to authenticated;
