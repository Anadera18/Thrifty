-- Allow signed-in users to switch their active account role between
-- 'buyer' and 'seller' from their Profile screen while keeping RLS ownership,
-- and default newly registered accounts to 'buyer' when signup role metadata is omitted.

begin;

drop trigger if exists profiles_prevent_role_change on public.profiles;

create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text := coalesce(nullif(btrim(new.raw_user_meta_data ->> 'role'), ''), 'buyer');
  v_display_name text := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
begin
  if v_role not in ('buyer', 'seller') then
    raise exception 'Signup role must be buyer or seller' using errcode = '23514';
  end if;

  if char_length(v_display_name) not between 1 and 80 then
    raise exception 'Signup display_name must contain 1 to 80 non-space characters'
      using errcode = '23514';
  end if;

  insert into public.profiles (id, display_name, role)
  values (new.id, v_display_name, v_role);

  return new;
end;
$$;

commit;
