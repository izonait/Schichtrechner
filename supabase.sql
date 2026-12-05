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
-- ===== Teams (freiwillig): Admins laden den Dienstplan hoch, jeder übernimmt seine Schichten =====
create table if not exists public.teams (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  code       text unique not null,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create table if not exists public.team_members (
  team_id   uuid not null references public.teams(id) on delete cascade,
  user_id   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  role      text not null default 'member' check (role in ('admin','member')),
  plan_name text not null default '',
  joined_at timestamptz not null default now(),
  primary key (team_id, user_id)
);
create table if not exists public.team_plans (
  id            uuid primary key default gen_random_uuid(),
  team_id       uuid not null references public.teams(id) on delete cascade,
  title         text,
  uploader_name text,
  uploaded_by   uuid default auth.uid() references auth.users(id) on delete set null,
  created_at    timestamptz not null default now()
);
create table if not exists public.team_shifts (
  id         bigserial primary key,
  plan_id    uuid not null references public.team_plans(id) on delete cascade,
  team_id    uuid not null references public.teams(id) on delete cascade,
  name       text not null,
  date       date not null,
  start_time text,
  end_time   text,
  pause      int not null default 0,
  code       text
);
create index if not exists team_shifts_plan_idx on public.team_shifts(plan_id);

alter table public.teams        enable row level security;
alter table public.team_members enable row level security;
alter table public.team_plans   enable row level security;
alter table public.team_shifts  enable row level security;

-- Hilfsfunktionen (umgehen RLS gezielt, damit die Regeln sich nicht selbst blockieren)
create or replace function public.is_team_member(t uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from team_members where team_id = t and user_id = auth.uid())
$$;
create or replace function public.is_team_admin(t uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from team_members where team_id = t and user_id = auth.uid() and role = 'admin')
$$;

drop policy if exists "team lesen"            on public.teams;
drop policy if exists "mitglieder lesen"      on public.team_members;
drop policy if exists "austreten oder entfernen" on public.team_members;
drop policy if exists "plaene lesen"          on public.team_plans;
drop policy if exists "plaene anlegen"        on public.team_plans;
drop policy if exists "plaene loeschen"       on public.team_plans;
drop policy if exists "schichten lesen"       on public.team_shifts;
drop policy if exists "schichten anlegen"     on public.team_shifts;
drop policy if exists "schichten loeschen"    on public.team_shifts;

create policy "team lesen"       on public.teams        for select to authenticated using (public.is_team_member(id));
create policy "mitglieder lesen" on public.team_members for select to authenticated using (public.is_team_member(team_id));
create policy "austreten oder entfernen" on public.team_members for delete to authenticated using (user_id = auth.uid() or public.is_team_admin(team_id));
create policy "plaene lesen"     on public.team_plans   for select to authenticated using (public.is_team_member(team_id));
create policy "plaene anlegen"   on public.team_plans   for insert to authenticated with check (public.is_team_admin(team_id));
create policy "plaene loeschen"  on public.team_plans   for delete to authenticated using (public.is_team_admin(team_id));
create policy "schichten lesen"  on public.team_shifts  for select to authenticated using (public.is_team_member(team_id));
create policy "schichten anlegen" on public.team_shifts for insert to authenticated with check (public.is_team_admin(team_id));
create policy "schichten loeschen" on public.team_shifts for delete to authenticated using (public.is_team_admin(team_id));

revoke all on public.teams, public.team_members, public.team_plans, public.team_shifts from anon;
grant select on public.teams to authenticated;
grant select, delete on public.team_members to authenticated;
grant select, insert, delete on public.team_plans, public.team_shifts to authenticated;
grant usage, select on sequence public.team_shifts_id_seq to authenticated;

-- Team erstellen: Ersteller wird Admin, bekommt einen 6-stelligen Code
create or replace function public.create_team(p_name text, p_plan_name text) returns json
language plpgsql security definer set search_path = public as $$
declare t teams; c text;
begin
  if auth.uid() is null then raise exception 'nicht angemeldet'; end if;
  loop
    c := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
    exit when not exists (select 1 from teams where code = c);
  end loop;
  insert into teams(name, code, created_by) values (coalesce(nullif(trim(p_name),''),'Mein Team'), c, auth.uid()) returning * into t;
  insert into team_members(team_id, user_id, role, plan_name) values (t.id, auth.uid(), 'admin', coalesce(p_plan_name,''));
  return json_build_object('id', t.id, 'name', t.name, 'code', t.code);
end $$;

-- Mit Code beitreten
create or replace function public.join_team(p_code text, p_plan_name text) returns json
language plpgsql security definer set search_path = public as $$
declare t teams;
begin
  if auth.uid() is null then raise exception 'nicht angemeldet'; end if;
  select * into t from teams where code = upper(trim(p_code));
  if not found then raise exception 'Team-Code nicht gefunden'; end if;
  insert into team_members(team_id, user_id, role, plan_name) values (t.id, auth.uid(), 'member', coalesce(p_plan_name,''))
  on conflict (team_id, user_id) do update set plan_name = excluded.plan_name;
  return json_build_object('id', t.id, 'name', t.name, 'code', t.code);
end $$;

-- Eigenen Namen im Plan ändern
create or replace function public.set_plan_name(p_team uuid, p_name text) returns void
language sql security definer set search_path = public as $$
  update team_members set plan_name = coalesce(p_name,'') where team_id = p_team and user_id = auth.uid();
$$;

-- Admin vergibt Rollen
create or replace function public.set_team_role(p_team uuid, p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_team_admin(p_team) then raise exception 'nur Admins'; end if;
  if p_role not in ('admin','member') then raise exception 'ungültige Rolle'; end if;
  update team_members set role = p_role where team_id = p_team and user_id = p_user;
end $$;

revoke all on function public.create_team(text,text), public.join_team(text,text), public.set_plan_name(uuid,text), public.set_team_role(uuid,uuid,text) from public, anon;
grant execute on function public.create_team(text,text), public.join_team(text,text), public.set_plan_name(uuid,text), public.set_team_role(uuid,uuid,text), public.is_team_member(uuid), public.is_team_admin(uuid) to authenticated;
