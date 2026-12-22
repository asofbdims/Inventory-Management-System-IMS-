-- 0035: AHQ centre + cleanup duplicate BS/Loan/ES centres + stock register PDF attachment
insert into public.centres (name, type, "parentId")
select 'AHQ', 'CENTRE', null
where not exists (select 1 from public.centres where upper(name) = 'AHQ');

alter table public.stock_register
  add column if not exists "sciPdfPath" text not null default '',
  add column if not exists "sciPdfName" text not null default '';

do $$
declare
  r record;
  keep_id bigint;
  dup_id bigint;
  sr record;
begin
  for r in
    select regexp_replace(name, '\s*\((BS|Loan|ES)\)\s*$', '', 'i') as base_name,
           array_agg(id order by id) as ids
    from public.centres
    where name ~* '\((BS|Loan|ES)\)\s*$'
    group by 1
  loop
    select id into keep_id from public.centres where upper(name)=upper(r.base_name) order by id limit 1;
    if keep_id is null then
      keep_id := r.ids[1];
      update public.centres set name = r.base_name where id = keep_id;
    end if;
    foreach dup_id in array r.ids loop
      if dup_id = keep_id then continue; end if;
      for sr in select item, qty, unit from public.stock_items where "centreId" = dup_id loop
        insert into public.stock_items ("centreId", item, qty, unit)
        values (keep_id, sr.item, coalesce(sr.qty,0), coalesce(sr.unit,''))
        on conflict ("centreId", item) do update
          set qty = coalesce(public.stock_items.qty,0) + coalesce(excluded.qty,0),
              unit = case when coalesce(public.stock_items.unit,'') = '' then excluded.unit else public.stock_items.unit end;
      end loop;
      delete from public.stock_items where "centreId" = dup_id;
      update public.profiles set "centreId" = keep_id, "centreName" = r.base_name where "centreId" = dup_id;
      update public.stock_register set "centreId" = keep_id where "centreId" = dup_id;
      update public.sci_forms set "centreId" = keep_id, "centreName" = r.base_name where "centreId" = dup_id;
      update public.sci_forms set "destinationCentreId" = keep_id, "destinationCentreName" = r.base_name where "destinationCentreId" = dup_id;
      update public.centres set "parentId" = keep_id where "parentId" = dup_id;
      delete from public.centres where id = dup_id;
    end loop;
  end loop;
end $$;
