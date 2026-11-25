-- Preparation only: apply to the owner's Supabase project after Auth setup.
-- Flutter's cache is not a replacement for a configured cloud repository/sync layer.
create table if not exists public.schedules (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null check (length(id) > 0),
  title text not null check (length(trim(title)) > 0),
  display_text text,
  start_time timestamptz not null,
  end_time timestamptz not null,
  color_index integer not null default 0,
  custom_color_value bigint,
  is_shift boolean not null default false,
  shift_type_id text,
  updated_at timestamptz not null default now(),
  primary key (user_id, id),
  check (end_time > start_time)
);
create table if not exists public.ledger_entries (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null check (length(id) > 0),
  kind text not null check (kind in ('expense', 'income')),
  amount bigint not null check (amount > 0 and amount <= 999999999999),
  title text not null,
  date timestamptz not null,
  category text not null,
  payment_method text not null,
  note text not null default '',
  source text not null default 'manual',
  schedule_id text,
  -- Historical label survives deleting or renaming an event.
  schedule_title text,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);
create table if not exists public.user_planning_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  life_plan jsonb not null default '{}'::jsonb check (jsonb_typeof(life_plan) = 'object'),
  updated_at timestamptz not null default now()
);
create index if not exists schedules_owner_time on public.schedules(user_id, start_time);
create index if not exists ledger_owner_date on public.ledger_entries(user_id, date);
create index if not exists ledger_owner_schedule on public.ledger_entries(user_id, schedule_id);

alter table public.schedules enable row level security;
alter table public.ledger_entries enable row level security;
alter table public.user_planning_preferences enable row level security;

create policy "owner_schedules" on public.schedules for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "owner_ledger" on public.ledger_entries for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "owner_planning_preferences" on public.user_planning_preferences for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on public.schedules, public.ledger_entries, public.user_planning_preferences from anon;
grant select, insert, update, delete on public.schedules, public.ledger_entries,
  public.user_planning_preferences to authenticated;
