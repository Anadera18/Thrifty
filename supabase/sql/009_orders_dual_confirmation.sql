-- Add dual-confirmation flags on public.orders so a transaction is only
-- marked Completed once BOTH seller (meetup & transaction) and buyer (received)
-- have confirmed.

begin;

alter table public.orders
  add column if not exists seller_confirmed boolean not null default false,
  add column if not exists buyer_confirmed boolean not null default false;

commit;
