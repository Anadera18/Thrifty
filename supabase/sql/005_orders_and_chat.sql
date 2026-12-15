-- Migration for persistent Buyer/Seller Orders & In-App Chat Messages.
-- Run after 001_schema.sql and 002_rls.sql.

begin;

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  buyer_id uuid not null references auth.users (id) on delete cascade,
  buyer_name text not null,
  seller_id uuid references auth.users (id) on delete set null,
  product_ids uuid[] not null default array[]::uuid[],
  subtotal integer not null check (subtotal > 0),
  payment_method text not null,
  pickup_location text not null,
  pickup_notes text not null default '',
  status text not null default 'Pending Meetup'
    check (status in ('Pending Meetup', 'Ready for Pickup', 'Completed', 'Cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  thread_id text not null,
  product_id uuid references public.products (id) on delete set null,
  sender_id uuid not null references auth.users (id) on delete cascade,
  recipient_id uuid references auth.users (id) on delete set null,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists orders_buyer_created_idx
  on public.orders (buyer_id, created_at desc);

create index if not exists orders_seller_created_idx
  on public.orders (seller_id, created_at desc);

create index if not exists messages_thread_created_idx
  on public.messages (thread_id, created_at asc);

create index if not exists messages_recipient_created_idx
  on public.messages (recipient_id, created_at desc);

drop trigger if exists orders_set_updated_at on public.orders;
create trigger orders_set_updated_at
  before update on public.orders
  for each row execute function private.set_updated_at();

revoke all on table public.orders from public, anon, authenticated;
revoke all on table public.messages from public, anon, authenticated;
grant select, insert, update on table public.orders to authenticated;
grant select, insert on table public.messages to authenticated;

alter table public.orders enable row level security;
alter table public.messages enable row level security;

drop policy if exists orders_buyer_select on public.orders;
create policy orders_buyer_select
  on public.orders for select to authenticated
  using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()));

drop policy if exists orders_buyer_insert on public.orders;
create policy orders_buyer_insert
  on public.orders for insert to authenticated
  with check (buyer_id = (select auth.uid()));

drop policy if exists orders_owner_update on public.orders;
create policy orders_owner_update
  on public.orders for update to authenticated
  using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()))
  with check (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()));

drop policy if exists messages_participant_select on public.messages;
create policy messages_participant_select
  on public.messages for select to authenticated
  using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()));

drop policy if exists messages_sender_insert on public.messages;
create policy messages_sender_insert
  on public.messages for insert to authenticated
  with check (sender_id = (select auth.uid()));

commit;
