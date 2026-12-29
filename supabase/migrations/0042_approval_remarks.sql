-- 0042: optional approval remarks for pending stock additions
alter table public.stock_register
  add column if not exists "approvalRemarks" text not null default '';

drop function if exists public.decide_stock_entry(bigint, text, text);
create or replace function public.decide_stock_entry(p_id bigint, p_decision text, p_remarks text default '')
returns void
language plpgsql
security definer
set search_path = public, auth, extensions, pg_temp
as $$
declare
  v_row public.stock_register%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_remarks text := btrim(coalesce(p_remarks, ''));
  v_approver text;
begin
  if not public.is_stock_approver() then
    raise exception 'Only ASO or Super Admin can approve stock additions';
  end if;
  if v_decision not in ('approved', 'rejected', 'approve', 'reject') then
    raise exception 'Invalid decision';
  end if;
  if v_decision in ('reject', 'rejected') and v_remarks = '' then
    raise exception 'Rejection remarks are required';
  end if;
  select * into v_row from public.stock_register where id = p_id for update;
  if not found then
    raise exception 'Stock entry not found';
  end if;
  if v_row.status <> 'pending' then
    raise exception 'Only pending entries can be decided';
  end if;
  if v_decision in ('approve', 'approved') then
    insert into public.stock_items ("centreId", item, qty, unit)
    values (v_row."centreId", v_row.item, greatest(0, coalesce(v_row."qtyB", 0)), coalesce(v_row.unit, ''))
    on conflict ("centreId", item) do update
      set qty = excluded.qty,
          unit = case when excluded.unit = '' then public.stock_items.unit else excluded.unit end;
  end if;
  select p.name into v_approver from public.profiles p where p.id = auth.uid();
  update public.stock_register
    set status = case when v_decision in ('approve', 'approved') then 'approved' else 'rejected' end,
        "decidedByName" = coalesce(v_approver, ''),
        "approvalRemarks" = case when v_decision in ('approve', 'approved') then v_remarks else '' end,
        "rejectionRemarks" = case when v_decision in ('reject', 'rejected') then v_remarks else '' end
    where id = p_id;
end;
$$;
grant execute on function public.decide_stock_entry(bigint, text, text) to authenticated;
