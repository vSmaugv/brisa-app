-- Brisa · Llamar a la doctora (15/12)
-- Botón para llamar a la doctora (Laboratorio DEV, y coordinadores desde Alertas e Inicio) con un mensaje largo (sin límite de caracteres),
-- sin tener que crear un pedido de ayuda. Usa el mismo sistema que "Llamar a los profes".
-- Requisito: haber ejecutado llamar-profes.sql. Solo AGREGA cosas, no borra ni modifica datos.
-- Se puede ejecutar más de una vez sin problema.

alter table public.pings add column if not exists kind text;

create or replace function public.send_doc_call(p_msg text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_name text; v_id uuid;
begin
  select name into v_name from public.profiles
   where id = auth.uid() and role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA') and coalesce(active, true);
  if not found then raise exception 'Solo coordinación y desarrolladores pueden llamar a la doctora.'; end if;
  if coalesce(trim(p_msg), '') = '' then raise exception 'Escribí el mensaje para la doctora.'; end if;
  if not exists (select 1 from public.profiles where role = 'MEDICO' and coalesce(active, true)) then
    raise exception 'No hay ninguna cuenta de Médico activa.';
  end if;
  if exists (select 1 from public.pings where by_id = auth.uid() and created_at > now() - interval '10 seconds') then
    raise exception 'Esperá unos segundos antes de volver a llamar.';
  end if;
  insert into public.pings (by_id, by_name, roles, message, kind)
  values (auth.uid(), v_name, array['MEDICO'], trim(p_msg), 'medico')   -- mensaje completo, sin recortar
  returning id into v_id;
  return v_id;
end $$;

revoke all on function public.send_doc_call(text) from public, anon;
grant execute on function public.send_doc_call(text) to authenticated;
