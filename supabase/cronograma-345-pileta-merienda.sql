-- Brisa · Grupo 3, 4 y 5: primero PILETA y después MERIENDA (21/12)
-- Antes:  10:45–11:15 MERIENDA · 11:15–12:00 PILETA
-- Ahora:  10:45–11:30 PILETA   · 11:30–12:00 MERIENDA   (la pileta sigue durando 45 min y la merienda 30 min)
-- Solo cambia el cronograma del Grupo 3, 4 y 5. Guarda antes una copia en cronogramas_respaldo.
-- Solo da vuelta los días que tengan MERIENDA y después PILETA. Se puede ejecutar más de una vez sin problema.

create table if not exists public.cronogramas_respaldo (
  id       uuid primary key default gen_random_uuid(),
  saved_at timestamptz not null default now(),
  motivo   text,
  name     text,
  sheet    jsonb
);
alter table public.cronogramas_respaldo enable row level security;

insert into public.cronogramas_respaldo (motivo, name, sheet)
select 'antes de pileta-merienda grupo 3-4-5 21/12', t.name, t.sheet::jsonb
from public.templates t
where t.name like 'Cronograma · Grupo 3, 4 y 5 ·%'
  and not exists (select 1 from public.cronogramas_respaldo r where r.motivo = 'antes de pileta-merienda grupo 3-4-5 21/12' and r.name = t.name);

do $$
declare t record; c jsonb; d int; n int := 0;
begin
  for t in select id, sheet::jsonb as sh from public.templates where name like 'Cronograma · Grupo 3, 4 y 5 ·%' loop
    c := t.sh -> 'cells';
    if c ->> '4,0' = '10:45–11:15' and c ->> '5,0' = '11:15–12:00' then
      for d in 1..5 loop
        if upper(trim(coalesce(c ->> ('4,' || d), ''))) = 'MERIENDA' and upper(trim(coalesce(c ->> ('5,' || d), ''))) = 'PILETA' then
          c := c || jsonb_build_object('4,' || d, c -> ('5,' || d), '5,' || d, c -> ('4,' || d));
          n := n + 1;
        end if;
      end loop;
      c := c || jsonb_build_object('4,0', '10:45–11:30', '5,0', '11:30–12:00');
      update public.templates set sheet = jsonb_set(t.sh, '{cells}', c) where id = t.id;
    end if;
  end loop;
  raise notice 'Grupo 3, 4 y 5: % días cambiados a PILETA y después MERIENDA.', n;
end $$;

-- Para ver cómo quedó:
select t.name,
       t.sheet::jsonb -> 'cells' ->> '4,0' as hora_1, t.sheet::jsonb -> 'cells' ->> '4,1' as lunes_1,
       t.sheet::jsonb -> 'cells' ->> '5,0' as hora_2, t.sheet::jsonb -> 'cells' ->> '5,1' as lunes_2
from public.templates t where t.name like 'Cronograma · Grupo 3, 4 y 5 ·%';
