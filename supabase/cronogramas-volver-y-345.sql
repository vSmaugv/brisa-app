-- Brisa · Volver los cronogramas a como estaban + Grupo 3, 4 y 5 con merienda a las 10:00 (21/12)
-- · Todos los grupos vuelven EXACTAMENTE a como estaban antes de los cambios de hoy.
-- · SOLO el Grupo 3, 4 y 5 cambia: Actividad 1 (09:15–10:00) → MERIENDA (10:00–10:30) → Actividad 2 (10:30–11:15)
--   → PILETA (11:15–12:00) → Actividad 3 (12:00–12:45) → CIERRE DE LA JORNADA (12:45–13:00).
--   Ej. lunes: Tela → Merienda → Iniciación deportiva → Pileta → Campamentismo → Cierre de la jornada.
-- · La fila de la GUARDIA (08:00–09:00) de cada grupo queda exactamente como está en la base.
-- · Antes de cambiar nada guarda una copia de TODOS los cronogramas en cronogramas_respaldo.
-- · No crea ni borra cronogramas. Se puede ejecutar más de una vez sin problema.

create table if not exists public.cronogramas_respaldo (
  id       uuid primary key default gen_random_uuid(),
  saved_at timestamptz not null default now(),
  motivo   text,
  name     text,
  sheet    jsonb
);
alter table public.cronogramas_respaldo enable row level security;

insert into public.cronogramas_respaldo (motivo, name, sheet)
select 'antes de volver cronogramas (21/12 10:59)', t.name, t.sheet::jsonb
from public.templates t
where t.name ilike 'Cronograma%'
  and not exists (select 1 from public.cronogramas_respaldo r where r.motivo = 'antes de volver cronogramas (21/12 10:59)' and r.name = t.name);

create or replace function pg_temp.poner(p_match text, p_regex boolean, p_cells jsonb, p_r int)
returns int language plpgsql as $$
declare t record; n int := 0;
begin
  for t in select id, name, sheet::jsonb as sh from public.templates
           where name ilike 'Cronograma%' and (case when p_regex then name ~* p_match else name ilike '%' || p_match || '%' end) loop
    update public.templates
       set sheet = jsonb_set(jsonb_set(t.sh, '{cells}',
                     p_cells || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(t.sh -> 'cells') e where e.key like '1,%'), '{}'::jsonb)),
                   '{R}', to_jsonb(p_r))
     where id = t.id;
    raise notice 'Listo: %', t.name;
    n := n + 1;
  end loop;
  if n = 0 then raise notice 'No encontré el cronograma de %', p_match; end if;
  return n;
end $$;

-- Grupo 6 años: como estaba antes
select pg_temp.poner('Grupo 6 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "4,1": "MERIENDA", "3,1": "PILETA", "6,1": "PILETA", "4,2": "MERIENDA", "3,2": "PILETA", "6,2": "PILETA", "4,3": "MERIENDA", "3,3": "PILETA", "6,3": "PILETA", "4,4": "MERIENDA", "3,4": "PILETA", "6,4": "PILETA", "4,5": "MERIENDA", "3,5": "PILETA", "6,5": "PILETA", "2,1": "DANZA (ZUMBA, ÁRABE, FOLKLORE, URBANO, CUARTETO)", "5,1": "JUEGOS MOTORES / TEATRO", "2,2": "COCINA", "5,2": "PATÍN", "2,3": "JUEGOS MOTORES", "5,3": "INICIACIÓN AL BÁSQUET", "2,4": "INICIACIÓN HOCKEY", "5,4": "INICIACIÓN FÚTBOL/VÓLEY", "2,5": "TELA", "5,5": "CIERRE RECREATIVO"}'::jsonb, 7);
-- Grupo 7 años: como estaba antes
select pg_temp.poner('Grupo 7 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "MERIENDA", "2,1": "PILETA", "6,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "MERIENDA", "2,2": "PILETA", "6,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "MERIENDA", "2,3": "PILETA", "6,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "MERIENDA", "2,4": "PILETA", "6,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "MERIENDA", "2,5": "PILETA", "6,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "3,1": "INICIACIÓN FÚTBOL/VÓLEY", "5,1": "TALLER DE COCINA", "3,2": "PATÍN", "5,2": "INICIACIÓN AL BÁSQUET", "3,3": "JUEGOS MOTORES", "5,3": "INICIACIÓN HOCKEY", "3,4": "TELA", "5,4": "TALLER ARTÍSTICO", "3,5": "ZUMBA", "5,5": "TEATRO"}'::jsonb, 8);
-- Grupo 8 años: como estaba antes
select pg_temp.poner('Grupo 8 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "MERIENDA", "3,1": "PILETA", "6,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "MERIENDA", "3,2": "PILETA", "6,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "MERIENDA", "3,3": "PILETA", "6,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "MERIENDA", "3,4": "PILETA", "6,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "MERIENDA", "3,5": "PILETA", "6,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "2,1": "HOCKEY", "5,1": "INICIACIÓN AL FÚTBOL", "2,2": "TELA", "5,2": "TALLER DE COCINA", "2,3": "DANZA", "5,3": "PATÍN", "2,4": "INICIACIÓN BÁSQUET", "5,4": "TEATRO", "2,5": "INICIACIÓN HOCKEY", "5,5": "INICIACIÓN AL VÓLEY"}'::jsonb, 8);
-- Grupo 9 años: como estaba antes
select pg_temp.poner('Grupo 9 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "MERIENDA", "2,1": "PILETA", "5,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "MERIENDA", "2,2": "PILETA", "5,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "MERIENDA", "2,3": "PILETA", "5,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "MERIENDA", "2,4": "PILETA", "5,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "MERIENDA", "2,5": "PILETA", "5,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "3,1": "TALLER DE COCINA", "6,1": "BALONMANO", "3,2": "TELA", "6,2": "PATÍN", "3,3": "INICIACIÓN FÚTBOL/VÓLEY", "6,3": "INICIACIÓN HOCKEY", "3,4": "DANZA", "6,4": "INICIACIÓN BÁSQUET", "3,5": "TEATRO", "6,5": "JUEGOS PREDEPORTIVOS"}'::jsonb, 8);
-- Grupo 10 años: como estaba antes
select pg_temp.poner('Grupo 10 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "MERIENDA", "2,1": "PILETA", "6,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "MERIENDA", "2,2": "PILETA", "6,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "MERIENDA", "2,3": "PILETA", "6,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "MERIENDA", "2,4": "PILETA", "6,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "MERIENDA", "2,5": "PILETA", "6,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "3,1": "TEATRO", "5,1": "TELA", "3,2": "TALLER DE COCINA", "5,2": "DANZA", "3,3": "JUEGOS PREDEPORTIVOS", "5,3": "INICIACIÓN FÚTBOL/VÓLEY", "3,4": "INICIACIÓN BÁSQUET", "5,4": "PATÍN", "3,5": "JUEGOS RECREATIVOS", "5,5": "HOCKEY/CÉSPED"}'::jsonb, 8);
-- Grupo 11 años: como estaba antes
select pg_temp.poner('Grupo 11 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "MERIENDA", "3,1": "PILETA", "5,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "MERIENDA", "3,2": "PILETA", "5,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "MERIENDA", "3,3": "PILETA", "5,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "MERIENDA", "3,4": "PILETA", "5,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "MERIENDA", "3,5": "PILETA", "5,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "2,1": "INICIACIÓN VÓLEY", "6,1": "DANZA", "2,2": "INICIACIÓN HOCKEY", "6,2": "JUEGOS RECREATIVOS", "2,3": "INICIACIÓN BÁSQUET", "6,3": "PATÍN", "2,4": "TALLER DE COCINA", "6,4": "TELA", "2,5": "TEATRO", "6,5": "INICIACIÓN FÚTBOL"}'::jsonb, 8);
-- Grupo 12, 13 y 14 años: como estaba antes
select pg_temp.poner('Grupo 12, 13 y 14 años', false, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:45", "4,0": "10:45–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "4,1": "MERIENDA", "3,1": "PILETA", "5,1": "PILETA", "4,2": "MERIENDA", "3,2": "PILETA", "5,2": "PILETA", "4,3": "MERIENDA", "3,3": "PILETA", "5,3": "PILETA", "4,4": "MERIENDA", "3,4": "PILETA", "5,4": "PILETA", "4,5": "MERIENDA", "3,5": "PILETA", "5,5": "PILETA", "2,1": "TEATRO", "6,1": "TALLER DE COCINA", "2,2": "PATÍN", "6,2": "INICIACIÓN HOCKEY", "2,3": "INICIACIÓN EN VÓLEY", "6,3": "INICIACIÓN BÁSQUET", "2,4": "JUEGOS PREDEPORTIVOS", "6,4": "INICIACIÓN EN FÚTBOL", "2,5": "DANZA", "6,5": "TELA"}'::jsonb, 7);
-- Grupo 3, 4 y 5: merienda a las 10:00
select pg_temp.poner('grupo\s*3\s*,?\s*4\s*y\s*5', true, '{"0,0": "HORARIO", "0,1": "LUNES", "0,2": "MARTES", "0,3": "MIÉRCOLES", "0,4": "JUEVES", "0,5": "VIERNES", "2,0": "09:15–10:00", "3,0": "10:00–10:30", "4,0": "10:30–11:15", "5,0": "11:15–12:00", "6,0": "12:00–12:45", "7,0": "12:45–13:00", "4,1": "INICIACIÓN DEPORTIVA", "5,1": "PILETA", "7,1": "CIERRE DE LA JORNADA", "4,2": "INICIACIÓN DEPORTIVA", "5,2": "PILETA", "7,2": "CIERRE DE LA JORNADA", "4,3": "CUENTOS / TEATRO", "5,3": "PILETA", "7,3": "CIERRE DE LA JORNADA", "4,4": "EXPRESIÓN CORPORAL", "5,4": "PILETA", "7,4": "CIERRE DE LA JORNADA", "4,5": "JUEGOS GRUPALES", "5,5": "PILETA", "7,5": "CIERRE DE LA JORNADA", "2,1": "TELA", "3,1": "MERIENDA", "6,1": "CAMPAMENTISMO", "2,2": "TALLER DE TEATRO", "3,2": "MERIENDA", "6,2": "TALLER DE COCINA", "2,3": "TALLER DE MANUALIDADES", "3,3": "MERIENDA", "6,3": "DANZA (ZUMBA, FOLKLORE, CUARTETO, EXPRESIÓN CORPORAL, ÁRABE, BRASILERO)", "2,4": "JUEGOS MOTORES", "3,4": "MERIENDA", "6,4": "TALLER DE MANUALIDADES", "2,5": "CIRCUITO MOTRIZ", "3,5": "MERIENDA", "6,5": "CIERRE RECREATIVO · JUEGOS"}'::jsonb, 8);

-- Para revisar cómo quedó el Grupo 3, 4 y 5 (no cambia nada):
select r.n as fila, t.sheet::jsonb -> 'cells' ->> (r.n || ',0') as horario,
       t.sheet::jsonb -> 'cells' ->> (r.n || ',1') as lunes, t.sheet::jsonb -> 'cells' ->> (r.n || ',2') as martes,
       t.sheet::jsonb -> 'cells' ->> (r.n || ',3') as miercoles, t.sheet::jsonb -> 'cells' ->> (r.n || ',4') as jueves,
       t.sheet::jsonb -> 'cells' ->> (r.n || ',5') as viernes
from public.templates t, generate_series(1, 7) r(n)
where t.name ilike 'Cronograma%' and t.name ~* 'grupo\s*3\s*,?\s*4\s*y\s*5'
order by r.n;
