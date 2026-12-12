-- Brisa · Carga los nombres de la guardia de cada día en todos los cronogramas
do $$
declare t record; r int; c int; s jsonb;
  nm text[] := array['GUARDIA · FLOR, MATÍAS, MARY Y MARTINA','GUARDIA · NOELIA, JOAQUÍN Y SONIA',
                     'GUARDIA · ENZO, PILI, OSO Y MALLA','GUARDIA · ESTEFI, FRANCO, SAMUEL Y ROMI','GUARDIA · PABLO, MAR E INDI'];
begin
  for t in select id, sheet from public.templates where sheet->>'kind' = 'cron' loop
    s := t.sheet;
    for r in 1..greatest(coalesce((s->>'R')::int, 0) - 1, 0) loop
      for c in 1..5 loop
        if upper(coalesce(s->'cells'->>(r || ',' || c), '')) like 'GUARDIA%' then
          s := jsonb_set(s, array['cells', r || ',' || c], to_jsonb(nm[c]));
        end if;
      end loop;
    end loop;
    update public.templates set sheet = s where id = t.id;
  end loop;
end $$;
