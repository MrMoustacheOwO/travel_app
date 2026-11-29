create or replace function public.app_can_view_trip_record(
  p_trip_id uuid,
  p_created_by uuid,
  p_scope text,
  p_app_data jsonb
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.app_can_view_trip(p_trip_id)
    and (
      p_created_by = auth.uid()
      or (p_scope = 'shared' and (
        (p_created_by is null and public.app_is_trip_organizer(p_trip_id))
        or exists (
          select 1
          from public.trip_members as member
          where member.trip_id = p_trip_id
            and member.user_id = auth.uid()
            and member.status::text = 'confirmed'
            and coalesce(p_app_data->'participant_ids', '[]'::jsonb)
              ? member.id::text
        )
      ))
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
    from public.expenses as expense
    where expense.id = p_expense_id
      and public.app_can_view_trip_record(
        expense.trip_id,
        expense.created_by,
        expense.scope::text,
        expense.app_data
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
      and public.app_can_view_trip(expense.trip_id)
      and (
        expense.created_by = auth.uid()
        or (expense.created_by is null
          and public.app_is_trip_organizer(expense.trip_id))
      )
  );
$$;

revoke all on function public.app_can_view_expense(uuid) from public;
revoke all on function public.app_can_manage_expense(uuid) from public;
revoke all on function public.app_can_view_trip_record(uuid, uuid, text, jsonb) from public;
grant execute on function public.app_can_view_expense(uuid) to authenticated;
grant execute on function public.app_can_manage_expense(uuid) to authenticated;
grant execute on function public.app_can_view_trip_record(uuid, uuid, text, jsonb) to authenticated;

update public.itinerary_items as item
set scope = 'private'
from public.trip_members as member
where member.trip_id = item.trip_id
  and member.user_id = item.created_by
  and member.status::text = 'confirmed';

update public.expenses as expense
set scope = 'private'
from public.trip_members as member
where member.trip_id = expense.trip_id
  and member.user_id = expense.created_by
  and member.status::text = 'confirmed';

drop policy if exists app_itinerary_select on public.itinerary_items;
create policy app_itinerary_select on public.itinerary_items
  for select to authenticated
  using (
    public.app_can_view_trip_record(trip_id, created_by, scope, app_data)
  );
drop policy if exists app_itinerary_select_guard on public.itinerary_items;
create policy app_itinerary_select_guard on public.itinerary_items as restrictive
  for select to authenticated
  using (
    public.app_can_view_trip_record(trip_id, created_by, scope, app_data)
  );

drop policy if exists app_itinerary_insert on public.itinerary_items;
create policy app_itinerary_insert on public.itinerary_items
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );
drop policy if exists app_itinerary_insert_guard on public.itinerary_items;
create policy app_itinerary_insert_guard on public.itinerary_items as restrictive
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );

drop policy if exists app_itinerary_update on public.itinerary_items;
create policy app_itinerary_update on public.itinerary_items
  for update to authenticated
  using (created_by = auth.uid())
  with check (
    created_by = auth.uid()
    and (
      (scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );
drop policy if exists app_itinerary_update_guard on public.itinerary_items;
create policy app_itinerary_update_guard on public.itinerary_items as restrictive
  for update to authenticated
  using (created_by = auth.uid())
  with check (
    created_by = auth.uid()
    and (
      (scope = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );

drop policy if exists app_itinerary_delete on public.itinerary_items;
create policy app_itinerary_delete on public.itinerary_items
  for delete to authenticated
  using (created_by = auth.uid());
drop policy if exists app_itinerary_delete_guard on public.itinerary_items;
create policy app_itinerary_delete_guard on public.itinerary_items as restrictive
  for delete to authenticated
  using (created_by = auth.uid());

drop policy if exists app_expense_select on public.expenses;
create policy app_expense_select on public.expenses
  for select to authenticated
  using (
    public.app_can_view_trip_record(
      trip_id, created_by, scope::text, app_data
    )
  );
drop policy if exists app_expense_select_guard on public.expenses;
create policy app_expense_select_guard on public.expenses as restrictive
  for select to authenticated
  using (
    public.app_can_view_trip_record(
      trip_id, created_by, scope::text, app_data
    )
  );

drop policy if exists app_expense_insert on public.expenses;
create policy app_expense_insert on public.expenses
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (scope::text = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope::text = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );
drop policy if exists app_expense_insert_guard on public.expenses;
create policy app_expense_insert_guard on public.expenses as restrictive
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      (scope::text = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope::text = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );

drop policy if exists app_expense_update on public.expenses;
create policy app_expense_update on public.expenses
  for update to authenticated
  using (created_by = auth.uid())
  with check (
    created_by = auth.uid()
    and (
      (scope::text = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope::text = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );
drop policy if exists app_expense_update_guard on public.expenses;
create policy app_expense_update_guard on public.expenses as restrictive
  for update to authenticated
  using (created_by = auth.uid())
  with check (
    created_by = auth.uid()
    and (
      (scope::text = 'shared' and public.app_is_trip_organizer(trip_id))
      or (scope::text = 'private'
        and public.app_is_confirmed_trip_member(trip_id))
    )
  );

drop policy if exists app_expense_delete on public.expenses;
create policy app_expense_delete on public.expenses
  for delete to authenticated
  using (created_by = auth.uid());
drop policy if exists app_expense_delete_guard on public.expenses;
create policy app_expense_delete_guard on public.expenses as restrictive
  for delete to authenticated
  using (created_by = auth.uid());