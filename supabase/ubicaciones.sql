-- Brisa · ¿Dónde estamos? (16/12)
-- Los profes avisan en qué lugar del club están con su grupo, y todos lo ven en vivo.
-- Solo AGREGA una tabla nueva. Cada ubicación queda guardada como registro (no se borra ni se edita).
-- Se puede ejecutar más de una vez sin problema.

create table if not exists public.locations (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id    uuid default auth.uid(),
  who        text,
  role       text,
  grp        text not null,
  place      text not null,
  note       text
);

create index if not exists locations_created_idx on public.locations (created_at desc);

alter table public.locations enable row level security;

drop policy if exists locations_select on public.locations;
create policy locations_select on public.locations for select to authenticated using (true);
drop policy if exists locations_insert on public.locations;
create policy locations_insert on public.locations for insert to authenticated with check (user_id = auth.uid());
-- Sin políticas de update/delete: lo cargado queda como registro.

grant select, insert on public.locations to authenticated;

-- Quién y cuándo lo pone el servidor (no se puede cargar a nombre de otro)
create or replace function public.locations_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_name text; v_role text;
begin
  select name, role into v_name, v_role from public.profiles where id = auth.uid() and coalesce(active, true);
  if not found then raise exception 'No autorizado'; end if;
  new.user_id    := auth.uid();
  new.who        := v_name;
  new.role       := v_role;
  new.created_at := now();
  new.grp        := left(trim(coalesce(new.grp, '')), 60);
  new.place      := left(trim(coalesce(new.place, '')), 80);
  new.note       := nullif(left(trim(coalesce(new.note, '')), 200), '');
  if new.grp = '' then raise exception 'Elegí el grupo.'; end if;
  if new.place = '' then raise exception 'Escribí dónde están.'; end if;
  return new;
end $$;

drop trigger if exists locations_guard on public.locations;
create trigger locations_guard before insert on public.locations
  for each row execute function public.locations_guard();

-- Tiempo real
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'locations') then
    execute 'alter publication supabase_realtime add table public.locations';
  end if;
end $$;
