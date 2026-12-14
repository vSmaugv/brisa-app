-- Brisa · Ayudas seguras (14/12)
-- Evita que dos personas que tocan "Tomar" al mismo tiempo dejen la solicitud como "Resuelta".
-- No borra ni modifica datos: solo agrega una función nueva que bloquea la fila,
-- verifica que siga en el estado esperado y recién ahí llama a la función original advance_help.
-- Se puede ejecutar más de una vez sin problema.

create or replace function public.advance_help_safe(p_id text, p_note text, p_expect text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_st text; v_id public.helps.id%type;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select id, st into v_id, v_st from public.helps where id::text = p_id for update;
  if not found then
    raise exception 'BRISA_GONE: la solicitud ya no existe';
  end if;
  if v_st is distinct from p_expect then
    raise exception 'BRISA_CHANGED: la solicitud ya está %', v_st;
  end if;
  -- advance_help sigue haciendo sus propios controles de permisos (usa el usuario que llama)
  perform public.advance_help(v_id, p_note);
end;
$$;

revoke execute on function public.advance_help_safe(text, text, text) from anon, public;
grant execute on function public.advance_help_safe(text, text, text) to authenticated;
