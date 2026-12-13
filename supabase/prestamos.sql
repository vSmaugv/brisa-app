-- Brisa · Préstamos de materiales: quién usa cada cosa, quién la pidió, para qué grupo y cuándo vuelve
-- Ejecutar UNA vez en Supabase > SQL Editor. Se puede volver a ejecutar sin problema.

create table if not exists public.loans (
  id           uuid primary key default gen_random_uuid(),
  item_id      text,
  item_name    text not null,
  qty          int  not null check (qty > 0),
  returned     int  not null default 0 check (returned >= 0),
  borrower     text not null,
  requested_by text,
  grp          text,
  purpose      text,
  out_by       text,
  out_by_id    uuid default auth.uid(),
  created_at   timestamptz not null default now(),
  returned_at  timestamptz,
  closed       boolean not null default false
);
create index if not exists loans_open_idx on public.loans (closed, created_at desc);

alter table public.loans enable row level security;
drop policy if exists loans_read on public.loans;
create policy loans_read on public.loans for select to authenticated using (true);
drop policy if exists loans_insert on public.loans;
create policy loans_insert on public.loans for insert to authenticated with check (true);
drop policy if exists loans_update on public.loans;
create policy loans_update on public.loans for update to authenticated using (true) with check (true);
drop policy if exists loans_delete on public.loans;
create policy loans_delete on public.loans for delete to authenticated
  using (exists (select 1 from public.profiles where id = auth.uid() and role in ('DEV', 'COORD_GENERAL')));
grant select, insert, update, delete on public.loans to authenticated;

-- Que los cambios lleguen al instante a todos los dispositivos
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'loans') then
    alter publication supabase_realtime add table public.loans;
  end if;
end $$;
