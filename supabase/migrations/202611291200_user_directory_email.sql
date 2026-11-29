create or replace function public.get_user_directory()
returns table (id uuid, display_name text, email text)
language sql
stable
security definer
set search_path = public, auth
as $$
  select profiles.id,
         coalesce(nullif(trim(profiles.display_name), ''), 'Без имени'),
         coalesce(users.email, '')
  from public.profiles as profiles
  join auth.users as users on users.id = profiles.id
  where auth.uid() is not null
  order by profiles.display_name nulls last, users.email;
$$;

revoke all on function public.get_user_directory() from public;
grant execute on function public.get_user_directory() to authenticated;