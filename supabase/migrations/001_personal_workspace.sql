-- Personal workspace sync foundation. Not for shared exams.
create table if not exists public.testbek_tests (
  id uuid primary key, owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  title text not null check (length(title) between 1 and 160),
  questions jsonb not null check (jsonb_typeof(questions) = 'array'),
  minutes integer not null default 0 check (minutes between 0 and 1440),
  shuffle_options boolean not null default true, shuffle_questions boolean not null default false,
  updated_at timestamptz not null default now()
);
create table if not exists public.testbek_attempts (
  id uuid primary key, owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  test_id uuid, payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  created_at timestamptz not null default now()
);
alter table public.testbek_tests enable row level security;
alter table public.testbek_attempts enable row level security;
revoke all on public.testbek_tests, public.testbek_attempts from anon;
grant select, insert, update, delete on public.testbek_tests, public.testbek_attempts to authenticated;
create policy "Owner manages tests" on public.testbek_tests for all to authenticated using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);
create policy "Owner manages attempts" on public.testbek_attempts for all to authenticated using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);
create index if not exists testbek_tests_owner_idx on public.testbek_tests(owner_id);
create index if not exists testbek_attempts_owner_idx on public.testbek_attempts(owner_id);
