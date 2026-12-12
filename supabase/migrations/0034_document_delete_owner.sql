-- 0034: restrict document deletion to owner or superadmin
alter table public.documents add column if not exists "createdBy" uuid references auth.users(id) default auth.uid();

update public.documents
set "createdBy" = (select id from public.profiles where role = 'SUPERADMIN' limit 1)
where "createdBy" is null;

drop policy if exists "documents_delete_all" on public.documents;
drop policy if exists "documents_delete_own_or_admin" on public.documents;

create policy "documents_delete_own_or_admin" on public.documents
for delete to authenticated
using (public.is_admin() or "createdBy" = auth.uid());
