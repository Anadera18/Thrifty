-- Enable Supabase Realtime on public.messages and enforce strict product-scoped
-- buyer-initiated chat rules (no self-chat, no free-form chat rooms, no seller-initiated chat).

begin;

do $$
begin
  alter publication supabase_realtime add table public.messages;
exception
  when duplicate_object then null;
end $$;

create or replace function private.can_send_product_message(
  p_thread_id text,
  p_product_id uuid,
  p_sender_id uuid,
  p_recipient_id uuid
)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select
    p_product_id is not null
    and p_recipient_id is not null
    and p_sender_id is not null
    and p_sender_id <> p_recipient_id
    and exists (
      select 1
      from public.products p
      where p.id = p_product_id
        and (
          -- Buyer initiating or continuing chat with the product's seller
          (p.seller_id = p_recipient_id and p.seller_id <> p_sender_id)
          or
          -- Seller replying only to a buyer who already messaged on this thread/product
          (
            p.seller_id = p_sender_id
            and exists (
              select 1
              from public.messages m
              where m.thread_id = p_thread_id
                and m.product_id = p_product_id
                and m.sender_id = p_recipient_id
                and m.recipient_id = p_sender_id
            )
          )
        )
    );
$$;

drop policy if exists messages_sender_insert on public.messages;
create policy messages_sender_insert
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and private.can_send_product_message(thread_id, product_id, sender_id, recipient_id)
  );

commit;
