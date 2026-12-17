-- Brisa · Los profes manejan TODO lo de asistencia (17/12)
-- * Profes y monitores pueden marcar, cambiar y borrar asistencia de cualquier día (también días anteriores).
-- * Profes y monitores reciben por defecto el permiso "Editar alumnos y asistencia de días anteriores"
--   (cargar, editar, mover y dar de baja alumnos).
-- No borra nada. Se puede ejecutar más de una vez.

-- 1) Permisos por defecto: editar_alumnos ahora también para PROFESOR y MONITOR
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
    'editar_alumnos',       r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR']),
    'ver_auditoria',        r = any (array['DEV','COORD_GENERAL','COORD_ESCUELA']),
    'borrar_datos',         r = any (array['DEV','COORD_GENERAL'])
  );
$$;

-- ¿Puede tocar la asistencia? (tomar_asistencia, con o sin roles personalizados)
create or replace function public.brisa_can_att()
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_role text; v_ok boolean;
begin
  select role into v_role from public.profiles where id = auth.uid() and coalesce(active, true);
  if v_role is null then return false; end if;
  if to_regprocedure('public.has_perm(text)') is not null then
    execute 'select public.has_perm($1)' into v_ok using 'tomar_asistencia';
    return coalesce(v_ok, false);
  end if;
  return v_role in ('DEV','COORD_GENERAL','COORD_ESCUELA','PROFESOR','MONITOR');
end $$;

-- 2) Marcar la asistencia de un alumno en CUALQUIER día
create or replace function public.mark_attendance_any(p_student text, p_day text, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare c record; cols text := 'student_id, day, status'; vals text; n integer; v_name text;
begin
  if not public.brisa_can_att() then raise exception 'No tenés permiso para modificar la asistencia.'; end if;
  if p_status not in ('Presente','Ausente','Tarde','Justificado') then raise exception 'Estado inválido'; end if;
  update public.attendance set status = p_status where student_id::text = p_student and day::text = p_day;
  get diagnostics n = row_count;
  if n > 0 then return; end if;
  select coalesce(name, '') into v_name from public.profiles where id = auth.uid();
  -- valores con el tipo real de cada columna
  vals := format('%L::%s, %L::%s, %L',
    p_student, (select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'public.attendance'::regclass and attname = 'student_id'),
    p_day,     (select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'public.attendance'::regclass and attname = 'day'),
    p_status);
  -- columnas obligatorias sin valor por defecto (por ejemplo "quién marcó")
  for c in select a.attname, format_type(a.atttypid, a.atttypmod) as typ
             from pg_attribute a
            where a.attrelid = 'public.attendance'::regclass and a.attnum > 0 and not a.attisdropped
              and a.attnotnull and not a.atthasdef and a.attidentity = '' and a.attgenerated = ''
              and a.attname not in ('student_id','day','status') loop
    cols := cols || ', ' || quote_ident(c.attname);
    vals := vals || ', ' || case
      when c.typ = 'uuid' then quote_literal(auth.uid()) || '::uuid'
      when c.typ like 'timestamp%' then 'now()'
      when c.typ = 'date' then 'current_date'
      else quote_literal(v_name) || '::' || c.typ end;
  end loop;
  execute format('insert into public.attendance (%s) values (%s)', cols, vals);
end $$;

-- 3) Borrar una marca: ahora también días anteriores
create or replace function public.clear_attendance(p_student text, p_day text)
returns integer language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  if not public.brisa_can_att() then raise exception 'No tenés permiso para modificar la asistencia.'; end if;
  delete from public.attendance where student_id::text = p_student and day::text = p_day;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke all on function public.brisa_can_att() from public, anon;
revoke all on function public.mark_attendance_any(text, text, text) from public, anon;
revoke all on function public.clear_attendance(text, text) from public, anon;
grant execute on function public.brisa_can_att() to authenticated;
grant execute on function public.mark_attendance_any(text, text, text) to authenticated;
grant execute on function public.clear_attendance(text, text) to authenticated;
