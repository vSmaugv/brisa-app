-- Brisa · Pedidos de material (21/12)
-- Botón "Pedir material": un profe pide qué material necesita, cuántos, dónde, para cuándo y para qué profe.
-- Al enviarlo les suena el celular a los Encargados de material y a los desarrolladores (como "Llamar a los profes"),
-- y el pedido queda anotado en la pestaña "Pedidos de material" (Pendiente → En camino → Entregado).
-- Requisito: haber ejecutado llamar-profes.sql y llamar-doctora.sql. Solo AGREGA cosas, no borra nada.
-- Se puede ejecutar más de una vez sin problema.

create table if not exists public.material_requests (
  id           uuid primary key default gen_random_uuid(),
  created_at   timestamptz not null default now(),
  by_id        uuid references auth.users(id) on delete set null,
  by_name      text,
  teacher      text,
  item_id      text,
  item_name    text not null,
  qty          integer not null default 1,
  place        text,
  needed       text,
  note         text,
  status       text not null default 'Pendiente',
  handled_by   uuid,
  handled_name text,
  handled_at   timestamptz,
  done_at      timestamptz,
  moved        boolean not null default false,
  ping_id      uuid
);
create index if not exists material_requests_created on public.material_requests (created_at desc);

alter table public.material_requests enable row level security;
drop policy if exists material_requests_select on public.material_requests;
create policy material_requests_select on public.material_requests for select to authenticated using (true);
-- Nadie escribe directo: todo pasa por las funciones de abajo.

-- Tiempo real (para que la lista se actualice sola)
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'material_requests') then
    execute 'alter publication supabase_realtime add table public.material_requests';
  end if;
end $$;

-- ¿Puede atender pedidos de material?
create or replace function public.brisa_can_mat()
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_role text; v_ok boolean;
begin
  select role into v_role from public.profiles where id = auth.uid() and coalesce(active, true);
  if v_role is null then return false; end if;
  if v_role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA', 'ENCARGADO_MATERIAL') then return true; end if;
  if to_regprocedure('public.has_perm(text)') is not null then
    execute 'select public.has_perm($1)' into v_ok using 'gestionar_materiales';
    return coalesce(v_ok, false);
  end if;
  return false;
end $$;

-- Pedir material: anota el pedido y hace sonar a los encargados de material y a los desarrolladores
create or replace function public.request_material(p_item_id text, p_item_name text, p_qty integer, p_place text, p_needed text, p_teacher text, p_note text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_name text; v_id uuid; v_ping uuid; v_msg text; v_item text; v_place text; v_needed text; v_teacher text;
begin
  select name into v_name from public.profiles where id = auth.uid() and coalesce(active, true);
  if not found then raise exception 'No autorizado'; end if;
  v_item := left(trim(coalesce(p_item_name, '')), 80);
  v_place := left(trim(coalesce(p_place, '')), 80);
  v_needed := coalesce(nullif(left(trim(coalesce(p_needed, '')), 60), ''), 'Ahora');
  v_teacher := coalesce(nullif(left(trim(coalesce(p_teacher, '')), 60), ''), v_name);
  if v_item = '' then raise exception 'Escribí qué material necesitás.'; end if;
  if v_place = '' then raise exception 'Escribí dónde lo necesitás.'; end if;
  if p_qty is null or p_qty < 1 or p_qty > 999 then raise exception 'La cantidad tiene que ser entre 1 y 999.'; end if;
  if exists (select 1 from public.material_requests where by_id = auth.uid() and created_at > now() - interval '8 seconds') then
    raise exception 'Esperá unos segundos antes de volver a pedir.';
  end if;
  insert into public.material_requests (by_id, by_name, teacher, item_id, item_name, qty, place, needed, note)
  values (auth.uid(), v_name, v_teacher, nullif(trim(coalesce(p_item_id, '')), ''), v_item, p_qty, v_place, v_needed,
          nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  v_msg := p_qty || ' × ' || v_item || E'\n📍 ' || v_place || E'\n⏰ ' || v_needed || E'\n👤 ' || v_teacher
           || coalesce(E'\n📝 ' || nullif(left(trim(coalesce(p_note, '')), 300), ''), '');
  insert into public.pings (by_id, by_name, roles, message, kind)
  values (auth.uid(), v_name, array['ENCARGADO_MATERIAL', 'DEV'], v_msg, 'material')
  returning id into v_ping;
  update public.material_requests set ping_id = v_ping where id = v_id;
  return v_id;
end $$;

-- Cambiar el estado de un pedido.
-- Encargados (y coordinación/desarrollo): 'En camino', 'Entregado', 'No hay', 'Cancelado'. Quien pidió: solo 'Cancelado' mientras esté Pendiente.
create or replace function public.material_request_step(p_id uuid, p_status text, p_moved boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare r public.material_requests; v_name text; v_mat boolean;
begin
  select name into v_name from public.profiles where id = auth.uid() and coalesce(active, true);
  if not found then raise exception 'No autorizado'; end if;
  select * into r from public.material_requests where id = p_id for update;
  if not found then raise exception 'Ese pedido ya no existe.'; end if;
  v_mat := public.brisa_can_mat();
  if p_status not in ('En camino', 'Entregado', 'No hay', 'Cancelado') then raise exception 'Estado inválido'; end if;
  if r.status in ('Entregado', 'Cancelado', 'No hay') then raise exception 'Ese pedido ya está cerrado (%).', r.status; end if;
  if not v_mat then
    if not (p_status = 'Cancelado' and r.by_id = auth.uid() and r.status = 'Pendiente') then
      raise exception 'Solo los encargados de material pueden cambiar el pedido.';
    end if;
  end if;
  if p_status = 'En camino' and r.status = 'En camino' and r.handled_by is distinct from auth.uid() then
    raise exception 'Ya lo está llevando %.', coalesce(r.handled_name, 'otra persona');
  end if;
  update public.material_requests set
    status = p_status,
    handled_by = case when p_status = 'Cancelado' and not v_mat then handled_by else coalesce(case when p_status = 'En camino' then auth.uid() end, handled_by, auth.uid()) end,
    handled_name = case when p_status = 'Cancelado' and not v_mat then handled_name else coalesce(case when p_status = 'En camino' then v_name end, handled_name, v_name) end,
    handled_at = coalesce(handled_at, now()),
    done_at = case when p_status in ('Entregado', 'No hay', 'Cancelado') then now() else done_at end,
    moved = moved or coalesce(p_moved, false)
  where id = p_id;
end $$;

revoke all on function public.brisa_can_mat() from public, anon;
revoke all on function public.request_material(text, text, integer, text, text, text, text) from public, anon;
revoke all on function public.material_request_step(uuid, text, boolean) from public, anon;
grant execute on function public.brisa_can_mat() to authenticated;
grant execute on function public.request_material(text, text, integer, text, text, text, text) to authenticated;
grant execute on function public.material_request_step(uuid, text, boolean) to authenticated;
