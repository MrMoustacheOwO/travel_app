create table if not exists public.expense_payments (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  participant_id uuid not null references public.trip_members(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  amount numeric(12, 2) not null check (amount > 0),
  paid_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists expense_payments_expense_paid_at_idx
  on public.expense_payments(expense_id, paid_at desc);

alter table public.expense_payments enable row level security;

drop policy if exists app_expense_payment_select on public.expense_payments;
create policy app_expense_payment_select on public.expense_payments
  for select to authenticated
  using (
    public.app_can_view_expense(expense_id)
  );

drop policy if exists app_expense_payment_insert on public.expense_payments;
create policy app_expense_payment_insert on public.expense_payments
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and exists (
      select 1
      from public.expenses as expense
      join public.trip_members as member
        on member.trip_id = expense.trip_id
       and member.id = participant_id
      where expense.id = expense_id
        and public.app_can_view_expense(expense.id)
        and member.status::text = 'confirmed'
        and (
          member.user_id = auth.uid()
          or public.app_is_trip_organizer(expense.trip_id)
        )
    )
  );

grant select, insert on public.expense_payments to authenticated;
