-- Brisa · Sumar personas a la guardia (16/12)
-- Martes: Agustín · Miércoles: Morena · Viernes: Paco. En la guardia de TODOS los cronogramas.
-- Suma el nombre a lo que ya está cargado (no pisa a nadie) y no lo duplica si se ejecuta otra vez.

create or replace function pg_temp.sumar_guardia(v text, nombre text) returns text language plpgsql as $$
declare base text;
begin
  if v is null or upper(v) not like 'GUARDIA%' then return v; end if;
  if position(upper(nombre) in upper(v)) > 0 then return v; end if;          -- ya está
  -- "A, B Y C" / "A, B E C"  ->  "A, B, C Y NOMBRE"
  base := regexp_replace(v, '\s+(Y|E)\s+([^,]+)$', ', \2');
  return base || ' Y ' || nombre;
end $$;

update public.templates t
set sheet = jsonb_set(jsonb_set(jsonb_set(t.sheet::jsonb,
      '{cells,"1,2"}', to_jsonb(pg_temp.sumar_guardia(t.sheet::jsonb->'cells'->>'1,2', 'AGUSTÍN')), false),
      '{cells,"1,3"}', to_jsonb(pg_temp.sumar_guardia(t.sheet::jsonb->'cells'->>'1,3', 'MORENA')), false),
      '{cells,"1,5"}', to_jsonb(pg_temp.sumar_guardia(t.sheet::jsonb->'cells'->>'1,5', 'PACO')), false)
where t.name like 'Cronograma · Grupo%'
  and t.sheet::jsonb->'cells' ? '1,2' and t.sheet::jsonb->'cells' ? '1,3' and t.sheet::jsonb->'cells' ? '1,5';

-- Para revisar
select name, sheet->'cells'->>'1,2' as martes, sheet->'cells'->>'1,3' as miercoles, sheet->'cells'->>'1,5' as viernes
from public.templates where name like 'Cronograma · Grupo%' order by name;
