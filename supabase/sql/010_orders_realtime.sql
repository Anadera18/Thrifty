-- Enable Supabase Realtime on public.orders so order creation and
-- dual-confirmation updates (seller_confirmed / buyer_confirmed / status)
-- sync in real time between buyer and seller.

begin;

do $$
begin
  alter publication supabase_realtime add table public.orders;
exception
  when duplicate_object then null;
end $$;

commit;
