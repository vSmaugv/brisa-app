-- Brisa · SOLO Grupo 3, 4 y 5: primero PILETA y después MERIENDA (21/12, versión 2)
-- Toca ÚNICAMENTE el cronograma del grupo 3, 4 y 5. Los demás grupos NO se modifican.
-- Busca el cronograma del 3 a 5 aunque el nombre o los horarios sean un poco distintos.
-- En cada día donde haya MERIENDA y justo abajo PILETA, las da vuelta (la pileta mantiene su duración, la merienda la suya).
-- Antes guarda una copia en cronogramas_respaldo. Se puede ejecutar más de una vez sin problema.

create table if not exists public.cronogramas_respaldo (
  id       uuid primary key default gen_random_uuid(),
  saved_at timestamptz not null default now(),
  motivo   text,
  name     text,
  sheet    jsonb
);
alter table public.cronogramas_respaldo enable row level security;

-- 1) Copia de seguridad SOLO del grupo 3, 4 y 5 (y una foto de cómo están todos ahora, sin tocarlos)
insert into public.cronogramas_respaldo (motivo, name, sheet)
select 'foto de todos los grupos antes del arreglo 3-4-5 (21/12 v2)', t.name, t.sheet::jsonb
from public.templates t
where t.name ilike 'Cronograma%'
  and not exists (select 1 from public.cronogramas_respaldo r where r.motivo = 'foto de todos los grupos antes del arreglo 3-4-5 (21/12 v2)' and r.name = t.name);

-- 2) Cambiar SOLO el grupo 3, 4 y 5
do $$
declare t record; c jsonb; rr int; d int; n int := 0; nt int := 0;
        a text; b text; s1 int; e1 int; s2 int; e2 int; m text;
begin
  for t in
    select id, name, sheet::jsonb as sh from public.templates
    where name ilike 'Cronograma%'
      and name ~* 'grupo\s*3\s*,?\s*4\s*y\s*5'          -- "Grupo 3, 4 y 5" (con o sin coma/espacios)
  loop
    nt := nt + 1;
    c := t.sh -> 'cells';
    for rr in 1..((t.sh ->> 'R')::int - 2) loop
      -- ¿alguna columna (día) tiene MERIENDA en esta fila y PILETA en la de abajo?
      if exists (select 1 from generate_series(1, 5) d2
                 where upper(trim(coalesce(c ->> (rr || ',' || d2), ''))) = 'MERIENDA'
                   and upper(trim(coalesce(c ->> ((rr + 1) || ',' || d2), ''))) = 'PILETA') then
        for d in 1..5 loop
          if upper(trim(coalesce(c ->> (rr || ',' || d), ''))) = 'MERIENDA'
             and upper(trim(coalesce(c ->> ((rr + 1) || ',' || d), ''))) = 'PILETA' then
            c := c || jsonb_build_object(rr || ',' || d, c -> ((rr + 1) || ',' || d), (rr + 1) || ',' || d, c -> (rr || ',' || d));
            n := n + 1;
          end if;
        end loop;
        -- Horarios de esas dos filas: la pileta ocupa su duración primero, después la merienda
        a := c ->> (rr || ',0'); b := c ->> ((rr + 1) || ',0');
        if a ~ '^\d{1,2}:\d{2}\s*[–-]\s*\d{1,2}:\d{2}$' and b ~ '^\d{1,2}:\d{2}\s*[–-]\s*\d{1,2}:\d{2}$' then
          s1 := split_part(substring(a from '^(\d{1,2}:\d{2})'), ':', 1)::int * 60 + split_part(substring(a from '^(\d{1,2}:\d{2})'), ':', 2)::int;
          e1 := split_part(substring(a from '(\d{1,2}:\d{2})$'), ':', 1)::int * 60 + split_part(substring(a from '(\d{1,2}:\d{2})$'), ':', 2)::int;
          s2 := split_part(substring(b from '^(\d{1,2}:\d{2})'), ':', 1)::int * 60 + split_part(substring(b from '^(\d{1,2}:\d{2})'), ':', 2)::int;
          e2 := split_part(substring(b from '(\d{1,2}:\d{2})$'), ':', 1)::int * 60 + split_part(substring(b from '(\d{1,2}:\d{2})$'), ':', 2)::int;
          m := lpad(((s1 + (e2 - s2)) / 60)::text, 2, '0') || ':' || lpad(((s1 + (e2 - s2)) % 60)::text, 2, '0');
          c := c || jsonb_build_object(rr || ',0', substring(a from '^(\d{1,2}:\d{2})') || '–' || m,
                                       (rr + 1) || ',0', m || '–' || substring(b from '(\d{1,2}:\d{2})$'));
        end if;
      end if;
    end loop;
    update public.templates set sheet = jsonb_set(t.sh, '{cells}', c) where id = t.id;
    raise notice 'Cambiado: %', t.name;
  end loop;
  raise notice 'Cronogramas del grupo 3, 4 y 5 encontrados: % · días dados vuelta: %', nt, n;
end $$;

-- 3) Para revisar (no cambia nada): dónde está la PILETA y la MERIENDA en cada grupo, día por día
select t.name as cronograma,
       (e.key::text) as celda,
       t.sheet::jsonb -> 'cells' ->> (split_part(e.key, ',', 1) || ',0') as horario,
       case split_part(e.key, ',', 2) when '1' then 'Lunes' when '2' then 'Martes' when '3' then 'Miércoles' when '4' then 'Jueves' when '5' then 'Viernes' end as dia,
       e.value #>> '{}' as actividad
from public.templates t, jsonb_each(t.sheet::jsonb -> 'cells') e
where t.name ilike 'Cronograma%' and upper(e.value #>> '{}') in ('PILETA', 'MERIENDA')
order by t.name, split_part(e.key, ',', 2)::int, split_part(e.key, ',', 1)::int;
