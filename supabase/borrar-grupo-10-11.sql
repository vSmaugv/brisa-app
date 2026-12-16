-- Brisa · Borrar el Grupo 10 y 11 años (16/12)
-- Deja SOLO los grupos separados: "Grupo 10 años" y "Grupo 11 años".
-- 1) Si falta alguno de los dos cronogramas separados, lo crea (el de 11 con su cronograma propio).
-- 2) Recién ahí borra el cronograma viejo "Grupo 10 y 11 años".
-- No toca alumnos, asistencia ni ningún otro cronograma (los alumnos viejos del grupo junto quedan guardados; la app los ignora). Se puede ejecutar más de una vez.

do $$
declare v_old record; v_cells jsonb := '{"3,1": "INICIACIÓN HOCKEY", "3,2": "INICIACIÓN BÁSQUET", "3,3": "TELA", "3,4": "DANZA", "3,5": "PATÍN", "5,1": "TEATRO", "5,2": "TALLER DE COCINA", "5,3": "INICIACIÓN FÚTBOL", "5,4": "INICIACIÓN VÓLEY", "5,5": "JUEGOS RECREATIVOS"}'::jsonb; v_n int;
begin
  select * into v_old from public.templates where name like 'Cronograma · Grupo 10 y 11 años%' order by created_at limit 1;

  if v_old.id is not null and not exists (select 1 from public.templates where name like 'Cronograma · Grupo 10 años%') then
    insert into public.templates (name, descr, fields, sheet)
    values ('Cronograma · Grupo 10 años · Prof. Pablo', v_old.descr, v_old.fields,
            jsonb_set(v_old.sheet::jsonb, '{name}', to_jsonb('Cronograma · Grupo 10 años · Prof. Pablo'::text)));
    raise notice 'Se creó el cronograma del Grupo 10 años.';
  end if;

  if v_old.id is not null and not exists (select 1 from public.templates where name like 'Cronograma · Grupo 11 años%') then
    insert into public.templates (name, descr, fields, sheet)
    values ('Cronograma · Grupo 11 años · Prof. Pablo', v_old.descr, v_old.fields,
            jsonb_set(jsonb_set(v_old.sheet::jsonb, '{name}', to_jsonb('Cronograma · Grupo 11 años · Prof. Pablo'::text)),
                      '{cells}', coalesce(v_old.sheet::jsonb->'cells', '{}'::jsonb) || v_cells));
    raise notice 'Se creó el cronograma del Grupo 11 años (con su cronograma propio).';
  end if;

  if exists (select 1 from public.templates where name like 'Cronograma · Grupo 10 años%')
     and exists (select 1 from public.templates where name like 'Cronograma · Grupo 11 años%') then
    delete from public.templates where name like 'Cronograma · Grupo 10 y 11 años%';
    get diagnostics v_n = row_count;
    raise notice 'Cronogramas viejos de 10 y 11 borrados: %', v_n;
  else
    raise notice 'No se borró nada: faltan los cronogramas separados.';
  end if;

  select count(*) into v_n from public.students where grp = 'Grupo 10 y 11 años';
  if v_n > 0 then
    raise notice 'Quedan % alumno(s) viejos del grupo eliminado (%). Son duplicados: la app no los muestra ni los cuenta, y quedan guardados.',
      v_n, (select string_agg(name, ', ' order by name) from public.students where grp = 'Grupo 10 y 11 años');
  end if;
end $$;

-- Para revisar: tienen que aparecer solo "Grupo 10 años" y "Grupo 11 años"
select name from public.templates where name like 'Cronograma · Grupo 1%' order by name;
