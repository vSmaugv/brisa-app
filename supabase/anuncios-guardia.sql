-- Brisa · Anuncios que también se ven en la pantalla de guardia
-- Ejecutar UNA vez en Supabase > SQL Editor. Se puede volver a ejecutar sin problema.
-- Solo AGREGA una columna (los anuncios existentes quedan igual, sin mostrarse en la guardia).
alter table public.news add column if not exists show_guardia boolean not null default false;

-- Coordinación puede marcar o desmarcar un anuncio para la guardia
drop policy if exists brisa_news_guardia_upd on public.news;
create policy brisa_news_guardia_upd on public.news for update to authenticated
  using (exists (select 1 from public.profiles where id = auth.uid() and active and role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA')))
  with check (exists (select 1 from public.profiles where id = auth.uid() and active and role in ('DEV', 'COORD_GENERAL', 'COORD_ESCUELA')));
grant update on public.news to authenticated;
