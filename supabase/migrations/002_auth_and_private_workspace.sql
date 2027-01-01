create table public.testbek_profiles (
 id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
 display_name text not null default 'Foydalanuvchi' check (char_length(display_name) between 1 and 80),
 role text not null default 'student' check(role in ('student','teacher','admin')),
 created_at timestamptz not null default now()
);
create table public.testbek_workspaces (
 owner_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
 data jsonb not null default '{"tests":[],"results":[]}'::jsonb check (jsonb_typeof(data)='object' and jsonb_typeof(data->'tests')='array' and jsonb_typeof(data->'results')='array'),
 revision bigint not null default 1 check(revision>=1),
 updated_at timestamptz not null default now()
);
alter table public.testbek_profiles enable row level security;
alter table public.testbek_workspaces enable row level security;
revoke all on public.testbek_profiles, public.testbek_workspaces from public, anon, authenticated;
grant select on public.testbek_profiles to authenticated;
grant insert(id,display_name), update(display_name) on public.testbek_profiles to authenticated;
grant select,insert,update on public.testbek_workspaces to authenticated;
create policy "profile read own" on public.testbek_profiles for select to authenticated using ((select auth.uid())=id);
create policy "profile create own" on public.testbek_profiles for insert to authenticated with check ((select auth.uid())=id and role='student');
create policy "profile update own" on public.testbek_profiles for update to authenticated using ((select auth.uid())=id) with check ((select auth.uid())=id);
create policy "workspace read own" on public.testbek_workspaces for select to authenticated using ((select auth.uid())=owner_id);
create policy "workspace create own" on public.testbek_workspaces for insert to authenticated with check ((select auth.uid())=owner_id);
create policy "workspace update own" on public.testbek_workspaces for update to authenticated using ((select auth.uid())=owner_id) with check ((select auth.uid())=owner_id);
