-- BudgetPal account profile sync schema.
-- Enables local-first trusted record sync through Supabase Auth/Postgres.

create table if not exists public.sync_records (
    user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
    id text not null,
    record_kind text not null,
    trusted_record_id text not null,
    updated_at timestamptz not null,
    deleted_at timestamptz,
    device_id text not null,
    schema_version integer not null default 1,
    payload jsonb,
    primary key (user_id, id)
);

create index if not exists sync_records_user_updated_idx
    on public.sync_records (user_id, updated_at);

create table if not exists public.sync_tombstones (
    user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
    id text not null,
    record_kind text not null,
    trusted_record_id text not null,
    deleted_at timestamptz not null,
    device_id text not null,
    primary key (user_id, id)
);

create index if not exists sync_tombstones_user_deleted_idx
    on public.sync_tombstones (user_id, deleted_at);

alter table public.sync_records enable row level security;
alter table public.sync_tombstones enable row level security;

drop policy if exists "Users read their sync records" on public.sync_records;
create policy "Users read their sync records"
    on public.sync_records
    for select
    using (auth.uid() = user_id);

drop policy if exists "Users insert their sync records" on public.sync_records;
create policy "Users insert their sync records"
    on public.sync_records
    for insert
    with check (auth.uid() = user_id);

drop policy if exists "Users update their sync records" on public.sync_records;
create policy "Users update their sync records"
    on public.sync_records
    for update
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

drop policy if exists "Users read their tombstones" on public.sync_tombstones;
create policy "Users read their tombstones"
    on public.sync_tombstones
    for select
    using (auth.uid() = user_id);

drop policy if exists "Users insert their tombstones" on public.sync_tombstones;
create policy "Users insert their tombstones"
    on public.sync_tombstones
    for insert
    with check (auth.uid() = user_id);

drop policy if exists "Users update their tombstones" on public.sync_tombstones;
create policy "Users update their tombstones"
    on public.sync_tombstones
    for update
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

create table if not exists public.profile_devices (
    user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
    device_id text not null,
    last_seen_at timestamptz not null default now(),
    primary key (user_id, device_id)
);

alter table public.profile_devices enable row level security;

drop policy if exists "Users manage their devices" on public.profile_devices;
create policy "Users manage their devices"
    on public.profile_devices
    for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);
