-- Brisa · Borrar una marca de asistencia (17/12)
-- Para cuando se marca algo por error: deja al alumno "sin marcar" ese día.
-- Mismas reglas que marcar: quien puede tomar asistencia, y los días anteriores solo coordinación.
-- Solo afecta la marca de ESE alumno en ESE día. Se puede ejecutar más de una vez.

create or replace function public.clear_attendance(p_student text, p_day text)
returns integer language plpgsql security definer set search_path = public as $$
declare v_role text; v_ok boolean; v_n integer;
begin
  select role into v_role from public.profiles where id = auth.uid() and coalesce(active, true);
  if not found then raise exception 'No autorizado'; end if;
  -- ¿puede tomar asistencia? (si están los permisos personalizados, se usan)
  if to_regprocedure('public.has_perm(text)') is not null then
    execute 'select public.has_perm($1)' into v_ok using 'tomar_asistencia';
  else
    v_ok := v_role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA', 'PROFESOR', 'MONITOR');
  end if;
  if not coalesce(v_ok, false) then raise exception 'No tenés permiso para modificar la asistencia.'; end if;
  -- días anteriores: solo coordinación
  if p_day::date < (now() at time zone 'America/Argentina/Mendoza')::date
     and v_role not in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA') then
    raise exception 'Solo coordinación puede modificar días anteriores.';
  end if;
  delete from public.attendance where student_id::text = p_student and day::text = p_day;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke all on function public.clear_attendance(text, text) from public, anon;
grant execute on function public.clear_attendance(text, text) to authenticated;
