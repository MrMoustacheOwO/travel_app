alter table public.expenses
  add column if not exists payment_type text not null default 'additional';

do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'expense_payments'
      and column_name = 'payment_type'
  ) then
    execute $migration$
      update public.expenses as expense
      set payment_type = payment.payment_type
      from (
        select distinct on (expense_id) expense_id, payment_type
        from public.expense_payments
        order by expense_id, paid_at asc
      ) as payment
      where payment.expense_id = expense.id
    $migration$;
  end if;
end;
$$;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'expenses_payment_type_check'
      and conrelid = 'public.expenses'::regclass
  ) then
    alter table public.expenses
      add constraint expenses_payment_type_check
      check (payment_type in ('prepayment', 'postpayment', 'additional'));
  end if;
end;
$$;

alter table public.expense_payments
  drop column if exists payment_type;
