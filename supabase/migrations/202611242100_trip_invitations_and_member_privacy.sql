alter table public.itinerary_items
  add column if not exists created_by uuid references public.profiles(id),
  add column if not exists scope text not null default 'shared';

alter table public.itinerary_items
  drop constraint if exists itinerary_items_scope_check;
alter table public.itinerary_items
  add constraint itinerary_items_scope_check
  check (scope in ('shared', 'private'));

update public.itinerary_items as item
set created_by = trip.organizer_id
from public.trips as trip
where item.trip_id = trip.id
  and item.created_by is null;

update public.expenses as expense
set created_by = trip.organizer_id
from public.trips as trip
where expense.trip_id = trip.id
  and expense.created_by is null;

do $$
begin
  if not exists (
    select 1
    from pg_enum
    where enumtypid = 'public.expense_scope'::regtype
      and enumlabel = 'private'
  ) then
    alter type public.expense_scope add value 'private';
  end if;
end;
$$;

create unique index if not exists trip_members_trip_user_unique
  on public.trip_members (trip_id, user_id)
  where user_id is not null;

create or replace function public.app_is_trip_organizer(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trips trip
    where trip.id = p_trip_id
      and trip.organizer_id = auth.uid()
      and trip.deleted_at is null
  );
$$;

create or replace function public.app_is_confirmed_trip_member(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trip_members member
    where member.trip_id = p_trip_id
      and member.user_id = auth.uid()
      and member.status::text = 'confirmed'
  );
$$;

create or replace function public.app_can_view_trip(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.app_is_trip_organizer(p_trip_id)
    or exists (
      select 1
      from public.trip_members member
      where member.trip_id = p_trip_id
        and member.user_id = auth.uid()
        and member.status::text in ('invited', 'confirmed')
    );
$$;

create or replace function public.app_can_view_expense(p_expense_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.expenses expense
    where expense.id = p_expense_id
      and public.app_can_view_trip(expense.trip_id)
      and (
        (expense.created_by = auth.uid()
          and expense.scope::text = 'private'
          and (public.app_is_trip_organizer(expense.trip_id)
            or public.app_is_confirmed_trip_member(expense.trip_id)))
        or (expense.scope::text = 'shared'
          and (public.app_is_trip_organizer(expense.trip_id)
            or (public.app_is_confirmed_trip_member(expense.trip_id)
              and expense.created_by = (
              select trip.organizer_id
              from public.trips as trip
              where trip.id = expense.trip_id
            ))))
      )
  );
$$;

create or replace function public.app_can_manage_expense(p_expense_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.expenses as expense
    where expense.id = p_expense_id
      and expense.created_by = auth.uid()
      and (
        (expense.scope::text = 'shared'
          and public.app_is_trip_organizer(expense.trip_id))
        or (expense.scope::text = 'private'
          and (public.app_is_trip_organizer(expense.trip_id)
            or public.app_is_confirmed_trip_member(expense.trip_id)))
      )
  );
$$;

revoke all on function public.app_is_trip_organizer(uuid) from public;
revoke all on function public.app_is_confirmed_trip_member(uuid) from public;
revoke all on function public.app_can_view_trip(uuid) from public;
revoke all on function public.app_can_view_expense(uuid) from public;
revoke all on function public.app_can_manage_expense(uuid) from public;
grant execute on function public.app_is_trip_organizer(uuid) to authenticated;
grant execute on function public.app_is_confirmed_trip_member(uuid) to authenticated;
grant execute on function public.app_can_view_trip(uuid) to authenticated;
grant execute on function public.app_can_view_expense(uuid) to authenticated;
grant execute on function public.app_can_manage_expense(uuid) to authenticated;

create or replace function public.invite_trip_member(
  p_trip_id uuid,
  p_email text,
  p_display_name text,
  p_notes text default ''
)
returns public.trip_members
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  invited_user_id uuid;
  resolved_name text;
  existing_member_id uuid;
  result public.trip_members;
  normalized_email text := lower(trim(p_email));
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  if not public.app_is_trip_organizer(p_trip_id) then
    raise exception 'Only the trip organizer can invite members';
  end if;
  if normalized_email = '' or position('@' in normalized_email) = 0 then
    raise exception 'A valid email address is required';
  end if;

  select users.id, coalesce(nullif(trim(profiles.display_name), ''), p_display_name)
    into invited_user_id, resolved_name
  from auth.users as users
  left join public.profiles as profiles on profiles.id = users.id
  where lower(users.email) = normalized_email
  limit 1;

  if invited_user_id is null then
    raise exception 'No registered account found for this email';
  end if;
  if invited_user_id = auth.uid() then
    raise exception 'You cannot invite yourself';
  end if;

  select member.id into existing_member_id
  from public.trip_members as member
  where member.trip_id = p_trip_id
    and member.user_id is null
    and lower(member.app_data->>'contact') = normalized_email
  limit 1;

  if existing_member_id is not null then
    update public.trip_members as member
    set user_id = invited_user_id,
        display_name = coalesce(nullif(trim(p_display_name), ''), resolved_name),
        role = 'member'::public.trip_role,
        status = 'invited'::public.member_status,
        app_data = jsonb_build_object(
          'contact', normalized_email,
          'notes', coalesce(p_notes, ''),
          'local_role', 'participant'
        ),
        updated_at = now()
    where member.id = existing_member_id
    returning * into result;
  else
    insert into public.trip_members (
      trip_id, user_id, display_name, role, status, app_data
    ) values (
      p_trip_id,
      invited_user_id,
      coalesce(nullif(trim(p_display_name), ''), resolved_name),
      'member'::public.trip_role,
      'invited'::public.member_status,
      jsonb_build_object(
        'contact', normalized_email,
        'notes', coalesce(p_notes, ''),
        'local_role', 'participant'
      )
    )
    on conflict (trip_id, user_id) where user_id is not null
    do update set
      display_name = excluded.display_name,
      status = case
        when trip_members.status::text = 'confirmed'
          then trip_members.status
        else 'invited'::public.member_status
      end,
      app_data = excluded.app_data,
      updated_at = now()
    returning * into result;
  end if;

  return result;
end;
$$;

create or replace function public.respond_to_trip_invitation(
  p_membership_id uuid,
  p_accept boolean
)
returns public.trip_members
language plpgsql
security definer
set search_path = public
as $$
declare
  result public.trip_members;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  update public.trip_members as member
  set status = case
        when p_accept then 'confirmed'::public.member_status
        else 'declined'::public.member_status
      end,
      updated_at = now()
  where member.id = p_membership_id
    and member.user_id = auth.uid()
    and member.status::text = 'invited'
  returning * into result;

  if result.id is null then
    raise exception 'Invitation not found or already answered';
  end if;
  return result;
end;
$$;

create or replace function public.app_guard_member_status_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.user_id is not null
    and old.status is distinct from new.status
    and auth.uid() is distinct from old.user_id
    and not (
      public.app_is_trip_organizer(old.trip_id)
      and new.status::text = 'invited'
    ) then
    raise exception 'Only the invited user can accept or decline this invitation';
  end if;
  return new;
end;
$$;

drop trigger if exists app_guard_member_status_change on public.trip_members;
create trigger app_guard_member_status_change
  before update of status on public.trip_members
  for each row execute function public.app_guard_member_status_change();

revoke all on function public.app_guard_member_status_change() from public;

revoke all on function public.invite_trip_member(uuid, text, text, text) from public;
revoke all on function public.respond_to_trip_invitation(uuid, boolean) from public;
grant execute on function public.invite_trip_member(uuid, text, text, text) to authenticated;
grant execute on function public.respond_to_trip_invitation(uuid, boolean) to authenticated;

alter table public.trips enable row level security;
alter table public.trip_members enable row level security;
alter table public.itinerary_items enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_shares enable row level security;
alter table public.messages enable row level security;

drop policy if exists app_trip_select on public.trips;
create policy app_trip_select on public.trips
  for select to authenticated
  using (public.app_can_view_trip(id));
drop policy if exists app_trip_select_guard on public.trips;
create policy app_trip_select_guard on public.trips as restrictive
  for select to authenticated
  using (public.app_can_view_trip(id));

drop policy if exists app_trip_insert on public.trips;
create policy app_trip_insert on public.trips
  for insert to authenticated
  with check (organizer_id = auth.uid());
drop policy if exists app_trip_insert_guard on public.trips;
create policy app_trip_insert_guard on public.trips as restrictive
  for insert to authenticated
  with check (organizer_id = auth.uid());

drop policy if exists app_trip_update on public.trips;
create policy app_trip_update on public.trips
  for update to authenticated
  using (organizer_id = auth.uid())
  with check (organizer_id = auth.uid());
drop policy if exists app_trip_update_guard on public.trips;
create policy app_trip_update_guard on public.trips as restrictive
  for update to authenticated
  using (organizer_id = auth.uid())
  with check (organizer_id = auth.uid());

drop policy if exists app_trip_delete on public.trips;
create policy app_trip_delete on public.trips
  for delete to authenticated
  using (organizer_id = auth.uid());
drop policy if exists app_trip_delete_guard on public.trips;
create policy app_trip_delete_guard on public.trips as restrictive
  for delete to authenticated
  using (organizer_id = auth.uid());

drop policy if exists app_member_select on public.trip_members;
create policy app_member_select on public.trip_members
  for select to authenticated
  using (
    public.app_is_trip_organizer(trip_id)
    or (user_id = auth.uid())
    or public.app_is_confirmed_trip_member(trip_id)
  );
drop policy if exists app_member_select_guard on public.trip_members;
create policy app_member_select_guard on public.trip_members as restrictive
  for select to authenticated
  using (
    public.app_is_trip_organizer(trip_id)
    or user_id = auth.uid()
    or public.app_is_confirmed_trip_member(trip_id)
  );

drop policy if exists app_member_insert on public.trip_members;
create policy app_member_insert on public.trip_members
  for insert to authenticated
  with check (public.app_is_trip_organizer(trip_id));
drop policy if exists app_member_insert_guard on public.trip_members;
create policy app_member_insert_guard on public.trip_members as restrictive
  for insert to authenticated
  with check (public.app_is_trip_organizer(trip_id));

drop policy if exists app_member_update on public.trip_members;
create policy app_member_update on public.trip_members
  for update to authenticated
  using (public.app_is_trip_organizer(trip_id))
  with check (public.app_is_trip_organizer(trip_id));
drop policy if exists app_member_update_guard on public.trip_members;
create policy app_member_update_guard on public.trip_members as restrictive
  for update to authenticated
  using (public.app_is_trip_organizer(trip_id))
  with check (public.app_is_trip_organizer(trip_id));

drop policy if exists app_member_delete on public.trip_members;
create policy app_member_delete on public.trip_members
  for delete to authenticated
  using (public.app_is_trip_organizer(trip_id));
drop policy if exists app_member_delete_guard on public.trip_members;
create policy app_member_delete_guard on public.trip_members as restrictive
  for delete to authenticated
  using (public.app_is_trip_organizer(trip_id));

drop policy if exists app_itinerary_select on public.itinerary_items;
create policy app_itinerary_select on public.itinerary_items
  for select to authenticated
  using (
    public.app_can_view_trip(trip_id)
    and (
      (created_by = auth.uid() and scope = 'private'
        and (public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id)))
      or (scope = 'shared'
        and (public.app_is_trip_organizer(trip_id)
          or (public.app_is_confirmed_trip_member(trip_id)
            and created_by = (
            select trip.organizer_id from public.trips as trip where trip.id = trip_id
          ))))
    )
  );
drop policy if exists app_itinerary_select_guard on public.itinerary_items;
create policy app_itinerary_select_guard on public.itinerary_items as restrictive
  for select to authenticated
  using (
    public.app_can_view_trip(trip_id)
    and (
      (created_by = auth.uid() and scope = 'private'
        and (public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id)))
      or (scope = 'shared'
        and (public.app_is_trip_organizer(trip_id)
          or (public.app_is_confirmed_trip_member(trip_id)
            and created_by = (
            select trip.organizer_id from public.trips as trip where trip.id = trip_id
          ))))
    )
  );
drop policy if exists app_itinerary_private_owner_guard on public.itinerary_items;
create policy app_itinerary_private_owner_guard on public.itinerary_items as restrictive
  for select to authenticated
  using (scope <> 'private' or created_by = auth.uid());

drop policy if exists app_itinerary_insert on public.itinerary_items;
create policy app_itinerary_insert on public.itinerary_items
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (public.app_is_trip_organizer(trip_id) and scope = 'shared')
      or ((public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))
        and scope = 'private')
    )
  );
drop policy if exists app_itinerary_insert_guard on public.itinerary_items;
create policy app_itinerary_insert_guard on public.itinerary_items as restrictive
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (public.app_is_trip_organizer(trip_id) and scope = 'shared')
      or ((public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))
        and scope = 'private')
    )
  );

drop policy if exists app_itinerary_update on public.itinerary_items;
create policy app_itinerary_update on public.itinerary_items
  for update to authenticated
  using (
    created_by = auth.uid()
    and ((scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and (public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))))
  )
  with check (
    created_by = auth.uid()
    and (
      (public.app_is_trip_organizer(trip_id) and scope = 'shared')
      or ((public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))
        and scope = 'private')
    )
  );
drop policy if exists app_itinerary_update_guard on public.itinerary_items;
create policy app_itinerary_update_guard on public.itinerary_items as restrictive
  for update to authenticated
  using (
    created_by = auth.uid()
    and ((scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and (public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))))
  )
  with check (
    created_by = auth.uid()
    and ((public.app_is_trip_organizer(trip_id) and scope = 'shared')
      or (public.app_is_confirmed_trip_member(trip_id) and scope = 'private'))
  );

drop policy if exists app_itinerary_delete on public.itinerary_items;
create policy app_itinerary_delete on public.itinerary_items
  for delete to authenticated
  using (
    created_by = auth.uid()
    and ((scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and (public.app_is_trip_organizer(trip_id)
          or public.app_is_confirmed_trip_member(trip_id))))
  );
drop policy if exists app_itinerary_delete_guard on public.itinerary_items;
create policy app_itinerary_delete_guard on public.itinerary_items as restrictive
  for delete to authenticated
  using (
    (public.app_is_trip_organizer(trip_id) and created_by = auth.uid() and scope = 'shared')
    or (created_by = auth.uid() and scope = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
  );

drop policy if exists app_expense_select on public.expenses;
create policy app_expense_select on public.expenses
  for select to authenticated
  using (
    public.app_can_view_trip(trip_id)
    and (
      public.app_is_trip_organizer(trip_id)
      or (
        public.app_is_confirmed_trip_member(trip_id)
        and (
          created_by = auth.uid()
          or (scope::text = 'shared' and created_by = (
            select trip.organizer_id from public.trips as trip where trip.id = trip_id
          ))
        )
      )
    )
  );
drop policy if exists app_expense_select_guard on public.expenses;
create policy app_expense_select_guard on public.expenses as restrictive
  for select to authenticated
  using (
    public.app_can_view_trip(trip_id)
    and (
      public.app_is_trip_organizer(trip_id)
      or (public.app_is_confirmed_trip_member(trip_id)
          and (created_by = auth.uid()
            or (scope::text = 'shared' and created_by = (
              select trip.organizer_id from public.trips as trip where trip.id = trip_id
            ))))
    )
  );
drop policy if exists app_expense_private_owner_guard on public.expenses;
create policy app_expense_private_owner_guard on public.expenses as restrictive
  for select to authenticated
  using (scope::text <> 'private' or created_by = auth.uid());

drop policy if exists app_expense_insert on public.expenses;
create policy app_expense_insert on public.expenses
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (public.app_is_trip_organizer(trip_id) and scope::text = 'shared')
      or (public.app_is_confirmed_trip_member(trip_id) and scope::text = 'private')
    )
  );
drop policy if exists app_expense_insert_guard on public.expenses;
create policy app_expense_insert_guard on public.expenses as restrictive
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and ((public.app_is_trip_organizer(trip_id) and scope::text = 'shared')
      or (public.app_is_confirmed_trip_member(trip_id) and scope::text = 'private'))
  );

drop policy if exists app_expense_update on public.expenses;
create policy app_expense_update on public.expenses
  for update to authenticated
  using (
    (public.app_is_trip_organizer(trip_id) and created_by = auth.uid()
      and scope::text = 'shared')
    or (created_by = auth.uid() and scope::text = 'private'
      and public.app_is_confirmed_trip_member(trip_id))
  )
  with check (
    created_by = auth.uid()
    and ((public.app_is_trip_organizer(trip_id) and scope::text = 'shared')
      or (public.app_is_confirmed_trip_member(trip_id) and scope::text = 'private'))
  );
drop policy if exists app_expense_update_guard on public.expenses;
create policy app_expense_update_guard on public.expenses as restrictive
  for update to authenticated
  using (
    (public.app_is_trip_organizer(trip_id) and created_by = auth.uid()
      and scope::text = 'shared')
    or (created_by = auth.uid() and scope::text = 'private'
      and public.app_is_confirmed_trip_member(trip_id))
  )
  with check (
    created_by = auth.uid()
    and ((public.app_is_trip_organizer(trip_id) and scope::text = 'shared')
      or (public.app_is_confirmed_trip_member(trip_id) and scope::text = 'private'))
  );

drop policy if exists app_expense_delete on public.expenses;
create policy app_expense_delete on public.expenses
  for delete to authenticated
  using (
    (public.app_is_trip_organizer(trip_id) and created_by = auth.uid()
      and scope::text = 'shared')
    or (created_by = auth.uid() and scope::text = 'private'
      and public.app_is_confirmed_trip_member(trip_id))
  );
drop policy if exists app_expense_delete_guard on public.expenses;
create policy app_expense_delete_guard on public.expenses as restrictive
  for delete to authenticated
  using (
    (public.app_is_trip_organizer(trip_id) and created_by = auth.uid()
      and scope::text = 'shared')
    or (created_by = auth.uid() and scope::text = 'private'
      and public.app_is_confirmed_trip_member(trip_id))
  );

drop policy if exists app_expense_share_select on public.expense_shares;
create policy app_expense_share_select on public.expense_shares
  for select to authenticated
  using (public.app_can_view_expense(expense_id));
drop policy if exists app_expense_share_select_guard on public.expense_shares;
create policy app_expense_share_select_guard on public.expense_shares as restrictive
  for select to authenticated
  using (public.app_can_view_expense(expense_id));

drop policy if exists app_expense_share_insert on public.expense_shares;
create policy app_expense_share_insert on public.expense_shares
  for insert to authenticated
  with check (public.app_can_manage_expense(expense_id));
drop policy if exists app_expense_share_insert_guard on public.expense_shares;
create policy app_expense_share_insert_guard on public.expense_shares as restrictive
  for insert to authenticated
  with check (public.app_can_manage_expense(expense_id));

drop policy if exists app_expense_share_update on public.expense_shares;
create policy app_expense_share_update on public.expense_shares
  for update to authenticated
  using (public.app_can_manage_expense(expense_id))
  with check (public.app_can_manage_expense(expense_id));
drop policy if exists app_expense_share_update_guard on public.expense_shares;
create policy app_expense_share_update_guard on public.expense_shares as restrictive
  for update to authenticated
  using (public.app_can_manage_expense(expense_id))
  with check (public.app_can_manage_expense(expense_id));

drop policy if exists app_expense_share_delete on public.expense_shares;
create policy app_expense_share_delete on public.expense_shares
  for delete to authenticated
  using (public.app_can_manage_expense(expense_id));
drop policy if exists app_expense_share_delete_guard on public.expense_shares;
create policy app_expense_share_delete_guard on public.expense_shares as restrictive
  for delete to authenticated
  using (public.app_can_manage_expense(expense_id));

drop policy if exists app_message_select on public.messages;
create policy app_message_select on public.messages
  for select to authenticated
  using (public.app_is_trip_organizer(trip_id)
    or public.app_is_confirmed_trip_member(trip_id));
drop policy if exists app_message_select_guard on public.messages;
create policy app_message_select_guard on public.messages as restrictive
  for select to authenticated
  using (public.app_is_trip_organizer(trip_id)
    or public.app_is_confirmed_trip_member(trip_id));

drop policy if exists app_message_insert on public.messages;
create policy app_message_insert on public.messages
  for insert to authenticated
  with check (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)));
drop policy if exists app_message_insert_guard on public.messages;
create policy app_message_insert_guard on public.messages as restrictive
  for insert to authenticated
  with check (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)));

drop policy if exists app_message_update on public.messages;
create policy app_message_update on public.messages
  for update to authenticated
  using (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)))
  with check (author_id = auth.uid());
drop policy if exists app_message_update_guard on public.messages;
create policy app_message_update_guard on public.messages as restrictive
  for update to authenticated
  using (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)))
  with check (author_id = auth.uid());

drop policy if exists app_message_delete on public.messages;
create policy app_message_delete on public.messages
  for delete to authenticated
  using (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)));
drop policy if exists app_message_delete_guard on public.messages;
create policy app_message_delete_guard on public.messages as restrictive
  for delete to authenticated
  using (author_id = auth.uid()
    and (public.app_is_trip_organizer(trip_id)
      or public.app_is_confirmed_trip_member(trip_id)));

do $$
declare
  table_name text;
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    foreach table_name in array array['trip_members', 'messages'] loop
      if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = table_name
      ) then
        execute format(
          'alter publication supabase_realtime add table public.%I',
          table_name
        );
      end if;
    end loop;
  end if;
end;
$$;