-- Make AHQ display as Area Head Office in Centre Master.
begin;

alter table public.centres drop constraint if exists centres_type_check;
alter table public.centres
  add constraint centres_type_check
  check (type = any (array['CENTRE'::text,'SUB CENTRE'::text,'POINT'::text,'ASO ADMIN'::text,'AREA HEAD OFFICE'::text]));

update public.centres
set type = 'AREA HEAD OFFICE'
where upper(name) = 'AHQ'
  and coalesce(type, '') <> 'AREA HEAD OFFICE';

commit;
