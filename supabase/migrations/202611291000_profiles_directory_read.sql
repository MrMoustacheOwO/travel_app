grant select (id, display_name) on public.profiles to authenticated;

drop policy if exists app_profiles_directory_select on public.profiles;
create policy app_profiles_directory_select on public.profiles
  for select to authenticated
  using (auth.uid() is not null);