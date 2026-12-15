-- Brisa · Separar el Grupo 10 y 11 años (15/12)
-- Crea los cronogramas "Grupo 10 años" y "Grupo 11 años" copiando el actual de Pablo
-- (con las guardias y todo lo que tenga cargado).
-- No borra ni modifica nada: el cronograma viejo, los alumnos y la asistencia quedan como están.
-- Los alumnos se pasan a su grupo nuevo desde la app (Asistencia).
-- Se puede ejecutar más de una vez sin problema.

insert into public.templates (name, descr, fields, sheet)
select 'Cronograma · Grupo 10 años · Prof. Pablo', t.descr, t.fields,
       jsonb_set(t.sheet::jsonb, '{name}', to_jsonb('Cronograma · Grupo 10 años · Prof. Pablo'::text))
from public.templates t
where t.name like 'Cronograma · Grupo 10 y 11 años%'
  and not exists (select 1 from public.templates where name like 'Cronograma · Grupo 10 años%')
order by t.created_at
limit 1;

insert into public.templates (name, descr, fields, sheet)
select 'Cronograma · Grupo 11 años · Prof. Pablo', t.descr, t.fields,
       jsonb_set(t.sheet::jsonb, '{name}', to_jsonb('Cronograma · Grupo 11 años · Prof. Pablo'::text))
from public.templates t
where t.name like 'Cronograma · Grupo 10 y 11 años%'
  and not exists (select 1 from public.templates where name like 'Cronograma · Grupo 11 años%')
order by t.created_at
limit 1;

-- Para revisar: deberían aparecer los dos nuevos (y el viejo, que la app ya no muestra)
select name, created_at from public.templates where name like 'Cronograma · Grupo 1%' order by name;
