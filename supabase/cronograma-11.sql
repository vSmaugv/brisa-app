-- Brisa · Cronograma propio del Grupo 11 años (16/12)
-- Arma el cronograma del Grupo 11 años sin chocar con lo que hacen los otros grupos en el mismo horario
-- (solo la pileta se comparte) y sin repetir actividades en la semana. La guardia queda igual.
-- Solo cambia las actividades de 10:00–10:45 y 11:15–12:00 del cronograma del Grupo 11 años.
-- No toca ningún otro cronograma ni borra datos. Se puede ejecutar más de una vez.

-- 1) Si todavía no existe el cronograma del Grupo 11 años, lo crea (copia del de 10 y 11 años)
insert into public.templates (name, descr, fields, sheet)
select 'Cronograma · Grupo 11 años · Prof. Pablo', t.descr, t.fields,
       jsonb_set(t.sheet::jsonb, '{name}', to_jsonb('Cronograma · Grupo 11 años · Prof. Pablo'::text))
from public.templates t
where (t.name like 'Cronograma · Grupo 10 y 11 años%' or t.name like 'Cronograma · Grupo 10 años%')
  and not exists (select 1 from public.templates where name like 'Cronograma · Grupo 11 años%')
order by (t.name like 'Cronograma · Grupo 10 y 11 años%') desc, t.created_at
limit 1;

-- 2) Carga las actividades nuevas
update public.templates
set sheet = jsonb_set(sheet::jsonb, '{cells}', coalesce(sheet::jsonb->'cells', '{}'::jsonb) || '{"3,1": "INICIACIÓN HOCKEY", "3,2": "INICIACIÓN BÁSQUET", "3,3": "TELA", "3,4": "DANZA", "3,5": "PATÍN", "5,1": "TEATRO", "5,2": "TALLER DE COCINA", "5,3": "INICIACIÓN FÚTBOL", "5,4": "INICIACIÓN VÓLEY", "5,5": "JUEGOS RECREATIVOS"}'::jsonb)
where name like 'Cronograma · Grupo 11 años%';

-- Para revisar
select name, sheet->'cells'->>'3,1' as lunes_10hs, sheet->'cells'->>'5,1' as lunes_11_15hs
from public.templates where name like 'Cronograma · Grupo 11 años%';
