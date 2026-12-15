-- Cover foreign keys on public.messages to avoid unindexed FK scans.

begin;

create index if not exists messages_product_id_idx
  on public.messages (product_id);

create index if not exists messages_sender_id_idx
  on public.messages (sender_id);

commit;
