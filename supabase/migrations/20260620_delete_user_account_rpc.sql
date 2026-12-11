-- Migration: Create an RPC function to allow authenticated users to delete their own auth account.
-- This function runs with SECURITY DEFINER to bypass client restrictions on auth.users deletion.

create or replace function public.delete_user_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  -- Delete user in public.users table if exists (cast types to text to avoid type mismatch)
  delete from public.users where id::text = auth.uid()::text;

  -- Finally, delete from auth.users (authentication schema)
  delete from auth.users where id = auth.uid();
end;
$$;
