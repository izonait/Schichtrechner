-- Schichtrechner: Tabelle + Zugriffsschutz
-- In Supabase: SQL Editor -> New query -> alles einfügen -> Run

create table if not exists public.schichtdaten (
  user_id    uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- Row Level Security: jeder kommt nur an seine eigene Zeile
alter table public.schichtdaten enable row level security;

drop policy if exists "eigene Daten lesen"   on public.schichtdaten;
drop policy if exists "eigene Daten anlegen" on public.schichtdaten;
drop policy if exists "eigene Daten ändern"  on public.schichtdaten;
drop policy if exists "eigene Daten löschen" on public.schichtdaten;

create policy "eigene Daten lesen"   on public.schichtdaten for select to authenticated using (auth.uid() = user_id);
create policy "eigene Daten anlegen" on public.schichtdaten for insert to authenticated with check (auth.uid() = user_id);
create policy "eigene Daten ändern"  on public.schichtdaten for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "eigene Daten löschen" on public.schichtdaten for delete to authenticated using (auth.uid() = user_id);

-- Nicht angemeldete Besucher bekommen gar keinen Zugriff
revoke all on public.schichtdaten from anon;
grant select, insert, update, delete on public.schichtdaten to authenticated;

-- ===== Fotos von Stundenzetteln (Speicher) =====
insert into storage.buckets (id, name, public) values ('stundenzettel', 'stundenzettel', false)
on conflict (id) do nothing;

drop policy if exists "Zettel lesen"   on storage.objects;
drop policy if exists "Zettel anlegen" on storage.objects;
drop policy if exists "Zettel löschen" on storage.objects;

-- Jeder Nutzer darf nur in seinen eigenen Ordner (<user-id>/...)
create policy "Zettel lesen"   on storage.objects for select to authenticated using (bucket_id = 'stundenzettel' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "Zettel anlegen" on storage.objects for insert to authenticated with check (bucket_id = 'stundenzettel' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "Zettel löschen" on storage.objects for delete to authenticated using (bucket_id = 'stundenzettel' and (storage.foldername(name))[1] = auth.uid()::text);
