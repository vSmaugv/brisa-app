-- Brisa · Roles personalizados y permisos por usuario
-- Ejecutar UNA vez en Supabase > SQL Editor. Se puede volver a ejecutar sin problema.
--
-- Cómo funciona:
--   * Cada cuenta sigue teniendo su rol base (profiles.role), que es lo que usan las reglas que ya existen.
--   * Se puede asignar un rol personalizado (custom_roles) y permisos propios (profiles.perms).
--   * Permisos que se pueden AGREGAR a cualquiera: materiales, avisos, cronogramas, alumnos, auditoría, borrar datos.
--   * Permisos que dependen del rol base (solo se pueden quitar): atender alertas, asistencia, protocolo, cuentas.
--   * Nadie puede dar un permiso que no tiene. La cuenta "genadev" no se puede modificar.

create table if not exists public.custom_roles (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique,
  base_role  text not null,
  perms      jsonb not null default '{}'::jsonb,
  created_by uuid,
  created_at timestamptz not null default now()
);
alter table public.custom_roles enable row level security;
drop policy if exists custom_roles_read on public.custom_roles;
create policy custom_roles_read on public.custom_roles for select to authenticated using (true);
grant select on public.custom_roles to authenticated;

alter table public.profiles add column if not exists custom_role_id uuid references public.custom_roles(id) on delete set null;
alter table public.profiles add column if not exists perms jsonb;

-- Permisos por defecto de cada rol del sistema
create or replace function public.brisa_base_perms(r text)
returns jsonb language sql immutable as $$
  select jsonb_build_object(
    'atender_alertas',      r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA','MEDICO','GUARDAVIDAS']),
    'tomar_asistencia',     r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR']),
    'activar_protocolo',    r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'gestionar_equipo',     r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'gestionar_materiales', r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA','ENCARGADO_MATERIAL']),
    'publicar_avisos',      r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'editar_cronogramas',   r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'editar_alumnos',       r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'ver_auditoria',        r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'borrar_datos',         r = any (array['DEV','COORD_GENERAL'])
  );
$$;

-- Qué roles puede administrar cada rol (igual que en la página)
create or replace function public.brisa_can_manage(caller text, target text)
returns boolean language sql immutable as $$
  select case caller
    when 'DEV' then target = any (array['DEV','COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'])
    when 'COORD_GENERAL' then target = any (array['COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'])
    when 'COORD_ESCUELA' then target = any (array['PROFESOR','MONITOR','MEDICO','GUARDAVIDAS','ENCARGADO_MATERIAL'])
    else false end;
$$;

-- Permisos efectivos de una cuenta
create or replace function public.brisa_perms(p_uid uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare pr record; b jsonb; o jsonb; k text; res jsonb := '{}'::jsonb;
begin
  select p.role, p.active, p.perms, c.perms as cperms into pr
  from profiles p left join custom_roles c on c.id = p.custom_role_id where p.id = p_uid;
  if pr is null or not coalesce(pr.active, false) then return '{}'::jsonb; end if;
  b := brisa_base_perms(pr.role);
  o := b || coalesce(pr.cperms, '{}'::jsonb) || coalesce(pr.perms, '{}'::jsonb);
  for k in select jsonb_object_keys(b) loop
    if pr.role = 'DEV' then res := res || jsonb_build_object(k, true);
    elsif k = any (array['atender_alertas','tomar_asistencia','activar_protocolo','gestionar_equipo']) and not (b->>k)::boolean then
      res := res || jsonb_build_object(k, false);
    else res := res || jsonb_build_object(k, coalesce((o->>k)::boolean, false));
    end if;
  end loop;
  return res;
end $$;

create or replace function public.has_perm(p text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((brisa_perms(auth.uid())->>p)::boolean, false);
$$;

create or replace function public.my_access()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'perms', brisa_perms(auth.uid()),
    'custom_role', (select c.name from profiles p join custom_roles c on c.id = p.custom_role_id where p.id = auth.uid())
  );
$$;

-- Controla que nadie dé permisos que no tiene
create or replace function public.brisa_check_grant(p_perms jsonb)
returns void language plpgsql stable security definer set search_path = public as $$
declare k text;
begin
  for k in select key from jsonb_each(coalesce(p_perms, '{}'::jsonb)) where value = 'true'::jsonb loop
    if not has_perm(k) then raise exception 'No podés dar un permiso que no tenés: %', k; end if;
  end loop;
end $$;

-- Crear o editar un rol personalizado
create or replace function public.save_custom_role(p_id uuid, p_name text, p_base text, p_perms jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare me text; cur custom_roles; nid uuid;
begin
  select role into me from profiles where id = auth.uid() and active;
  if me is null or not has_perm('gestionar_equipo') then raise exception 'Sin permiso para administrar roles.'; end if;
  if not brisa_can_manage(me, p_base) then raise exception 'No podés crear roles basados en ese rol.'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Nombre inválido.'; end if;
  perform brisa_check_grant(p_perms);
  if p_id is null then
    insert into custom_roles (name, base_role, perms, created_by) values (trim(p_name), p_base, coalesce(p_perms, '{}'::jsonb), auth.uid()) returning id into nid;
  else
    select * into cur from custom_roles where id = p_id;
    if cur.id is null then raise exception 'El rol no existe.'; end if;
    if not brisa_can_manage(me, cur.base_role) then raise exception 'Sin permiso para editar este rol.'; end if;
    update custom_roles set name = trim(p_name), base_role = p_base, perms = coalesce(p_perms, '{}'::jsonb) where id = p_id returning id into nid;
    update profiles set role = p_base where custom_role_id = p_id and lower(coalesce(username, '')) <> 'genadev';
  end if;
  return nid;
end $$;

create or replace function public.delete_custom_role(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me text; cur custom_roles;
begin
  select role into me from profiles where id = auth.uid() and active;
  select * into cur from custom_roles where id = p_id;
  if cur.id is null then return; end if;
  if me is null or not has_perm('gestionar_equipo') or not brisa_can_manage(me, cur.base_role) then raise exception 'Sin permiso para eliminar este rol.'; end if;
  delete from custom_roles where id = p_id;
end $$;

-- Cambiar rol y permisos de una cuenta
create or replace function public.set_user_access(p_user uuid, p_role text, p_custom uuid, p_perms jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare me text; t record; base text := p_role;
begin
  select role into me from profiles where id = auth.uid() and active;
  if me is null or not has_perm('gestionar_equipo') then raise exception 'Sin permiso para cambiar permisos.'; end if;
  select id, role, username into t from profiles where id = p_user;
  if t.id is null then raise exception 'La cuenta no existe.'; end if;
  if t.id = auth.uid() then raise exception 'No podés cambiar tus propios permisos.'; end if;
  if lower(coalesce(t.username, '')) = 'genadev' then raise exception 'La cuenta Genadev está protegida.'; end if;
  if p_custom is not null then select base_role into base from custom_roles where id = p_custom;
    if base is null then raise exception 'El rol personalizado no existe.'; end if; end if;
  if not brisa_can_manage(me, t.role) or not brisa_can_manage(me, base) then raise exception 'Sin permiso para administrar esta cuenta.'; end if;
  perform brisa_check_grant(p_perms);
  update profiles set role = base, custom_role_id = p_custom,
    perms = case when p_perms is null or p_perms = '{}'::jsonb then null else p_perms end
  where id = p_user;
end $$;

revoke all on function public.brisa_perms(uuid) from public, anon;
revoke all on function public.save_custom_role(uuid, text, text, jsonb) from public, anon;
revoke all on function public.delete_custom_role(uuid) from public, anon;
revoke all on function public.set_user_access(uuid, text, uuid, jsonb) from public, anon;
grant execute on function public.has_perm(text) to authenticated;
grant execute on function public.my_access() to authenticated;
grant execute on function public.save_custom_role(uuid, text, text, jsonb) to authenticated;
grant execute on function public.delete_custom_role(uuid) to authenticated;
grant execute on function public.set_user_access(uuid, text, uuid, jsonb) to authenticated;

-- Reglas extra: los permisos agregados también funcionan en la base de datos
do $$
begin
  if to_regclass('public.items') is not null then
    drop policy if exists brisa_perm_items on public.items;
    create policy brisa_perm_items on public.items for all to authenticated
      using (has_perm('gestionar_materiales')) with check (has_perm('gestionar_materiales'));
  end if;
  if to_regclass('public.activities') is not null then
    drop policy if exists brisa_perm_activities on public.activities;
    create policy brisa_perm_activities on public.activities for all to authenticated
      using (has_perm('gestionar_materiales')) with check (has_perm('gestionar_materiales'));
  end if;
  if to_regclass('public.news') is not null then
    drop policy if exists brisa_perm_news_ins on public.news;
    create policy brisa_perm_news_ins on public.news for insert to authenticated with check (has_perm('publicar_avisos'));
    drop policy if exists brisa_perm_news_del on public.news;
    create policy brisa_perm_news_del on public.news for delete to authenticated using (has_perm('borrar_datos'));
  end if;
  if to_regclass('public.templates') is not null then
    drop policy if exists brisa_perm_templates on public.templates;
    create policy brisa_perm_templates on public.templates for all to authenticated
      using (has_perm('editar_cronogramas')) with check (has_perm('editar_cronogramas'));
  end if;
  if to_regclass('public.students') is not null then
    drop policy if exists brisa_perm_students on public.students;
    create policy brisa_perm_students on public.students for update to authenticated
      using (has_perm('editar_alumnos')) with check (has_perm('editar_alumnos'));
  end if;
  if to_regclass('public.helps') is not null then
    drop policy if exists brisa_perm_helps_del on public.helps;
    create policy brisa_perm_helps_del on public.helps for delete to authenticated using (has_perm('borrar_datos'));
  end if;
  if to_regclass('public.movements') is not null then
    drop policy if exists brisa_perm_movements_del on public.movements;
    create policy brisa_perm_movements_del on public.movements for delete to authenticated using (has_perm('borrar_datos'));
  end if;
  if to_regclass('public.reports') is not null then
    drop policy if exists brisa_perm_reports_del on public.reports;
    create policy brisa_perm_reports_del on public.reports for delete to authenticated using (has_perm('borrar_datos'));
  end if;
  if to_regclass('public.audit_log') is not null then
    drop policy if exists brisa_perm_audit_read on public.audit_log;
    create policy brisa_perm_audit_read on public.audit_log for select to authenticated using (has_perm('ver_auditoria'));
  end if;
end $$;
