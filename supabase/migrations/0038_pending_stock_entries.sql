-- 0038: pending stock additions + badge on profiles + approver-only stock writes
alter table public.profiles add column if not exists badge text not null default '';

create or replace function public.is_stock_approver()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and (
        p.role = 'SUPERADMIN'
        or p.role = 'CRUD'
        or p."userType" in ('ASO ADMIN', 'CRUD', 'ASO')
      )
  );
$$;
grant execute on function public.is_stock_approver() to authenticated;

alter table public.stock_register
  add column if not exists status text not null default 'approved' check (status in ('pending', 'approved', 'rejected')),
  add column if not exists "submittedByName" text not null default '',
  add column if not exists "decidedByName" text not null default '';

update public.stock_register set status = 'approved' where status is null or status = '';

drop policy if exists "stock_register_insert_all" on public.stock_register;
drop policy if exists "stock_register_update_all" on public.stock_register;
create policy "stock_register_insert_all" on public.stock_register
  for insert to authenticated
  with check (auth.uid() is not null and (status = 'pending' or public.is_stock_approver()));
create policy "stock_register_update_all" on public.stock_register
  for update to authenticated
  using (public.is_stock_approver() or status = 'pending')
  with check (public.is_stock_approver() or status = 'pending');

drop policy if exists "stock_insert_all" on public.stock_items;
drop policy if exists "stock_update_all" on public.stock_items;
drop policy if exists "stock_delete_all" on public.stock_items;
create policy "stock_insert_all" on public.stock_items
  for insert to authenticated with check (public.is_stock_approver());
create policy "stock_update_all" on public.stock_items
  for update to authenticated using (public.is_stock_approver()) with check (public.is_stock_approver());
create policy "stock_delete_all" on public.stock_items
  for delete to authenticated using (public.is_stock_approver());

create or replace function public.decide_stock_entry(p_id bigint, p_decision text)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions, pg_temp
as $$
declare
  v_row public.stock_register%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_approver text;
begin
  if not public.is_stock_approver() then
    raise exception 'Only ASO or Super Admin can approve stock additions';
  end if;
  if v_decision not in ('approved', 'rejected', 'approve', 'reject') then
    raise exception 'Invalid decision';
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
        "decidedByName" = coalesce(v_approver, '')
    where id = p_id;
end;
$$;
grant execute on function public.decide_stock_entry(bigint, text) to authenticated;

drop function if exists public.admin_list_users();
create or replace function public.admin_list_users()
returns table (
  "authId" uuid,
  username text,
  name text,
  badge text,
  role text,
  "userType" text,
  "centreId" bigint,
  "centreName" text
)
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'SUPERADMIN'
  ) then
    raise exception 'Only a superadmin can view users';
  end if;

  return query
  select p.id, p.username, p.name, p.badge, p.role, p."userType", p."centreId", p."centreName"
  from public.profiles p
  order by p."centreName", p.name;
end;
$$;
grant execute on function public.admin_list_users() to anon, authenticated;

drop function if exists public.admin_create_user(text, text, text, text, bigint);
create or replace function public.admin_create_user(
  p_username text,
  p_password text,
  p_name text,
  p_role text,
  p_centre_id bigint default null,
  p_badge text default ''
)
returns text
language plpgsql
security definer
set search_path = public, auth, extensions, pg_temp
as $$
declare
  v_username text;
  v_email text;
  v_name text;
  v_badge text;
  v_role_in text;
  v_role text;
  v_centre_id bigint;
  v_centre_name text;
  v_user_type text;
  v_user_id uuid;
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'SUPERADMIN'
  ) then
    raise exception 'Only a superadmin can create users';
  end if;

  v_username := lower(btrim(coalesce(p_username, '')));
  if v_username like '%@%' then
    if v_username !~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$' then
      raise exception 'Enter a valid email address';
    end if;
    v_email := v_username;
  else
    if v_username !~ '^[a-z0-9_.-]+$' then
      raise exception 'Login ID may contain only letters, numbers, dot, dash and underscore';
    end if;
    v_email := v_username || '@ims.local';
  end if;

  if p_password is null or length(p_password) < 6 then
    raise exception 'Password must be at least 6 characters';
  end if;

  v_name := btrim(coalesce(p_name, ''));
  if v_name = '' then
    raise exception 'Name is required';
  end if;

  v_badge := btrim(coalesce(p_badge, ''));
  if v_badge = '' then
    raise exception 'Badge No. is required';
  end if;

  v_role_in := upper(btrim(coalesce(p_role, '')));
  if v_role_in in ('CENTRE', 'CENTRE_USER', 'CENTRE USER') then
    v_role := 'CENTRE'; v_user_type := 'Centre User';
  elsif v_role_in in ('CENTRE_ADMIN', 'CENTRE ADMIN') then
    v_role := 'CENTRE'; v_user_type := 'Centre Admin';
  elsif v_role_in in ('VIEW', 'ASO_VIEWER', 'ASO VIEWER') then
    v_role := 'VIEW'; v_user_type := 'ASO Viewer';
  elsif v_role_in in ('CRUD', 'ASO') then
    v_role := 'CRUD'; v_user_type := 'ASO';
  elsif v_role_in in ('SUPERADMIN', 'SUPER_ADMIN', 'SUPER ADMIN') then
    v_role := 'SUPERADMIN'; v_user_type := 'ASO ADMIN';
  else
    raise exception 'Invalid role';
  end if;

  if p_centre_id is not null then
    select c.name into v_centre_name
    from public.centres c
    where c.id = p_centre_id;
    if v_centre_name is null then
      raise exception 'Centre not found';
    end if;
    v_centre_id := p_centre_id;
  else
    v_centre_id := null;
    v_centre_name := '';
  end if;

  if v_role = 'CENTRE' and v_centre_id is null then
    raise exception 'Centre is required for a centre user';
  end if;

  if exists (select 1 from public.profiles p where lower(p.username) = v_username)
     or exists (select 1 from auth.users au where lower(au.email) = v_email) then
    raise exception 'Login ID already exists';
  end if;

  v_user_id := gen_random_uuid();
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, recovery_token, email_change, email_change_token_new, email_change_token_current,
    reauthentication_token, phone_change, phone_change_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values (
    '00000000-0000-0000-0000-000000000000'::uuid,
    v_user_id, 'authenticated', 'authenticated', v_email,
    crypt(p_password, gen_salt('bf')), now(),
    '', '', '', '', '', '', '', '',
    jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')),
    jsonb_build_object('name', v_name, 'email_verified', true),
    now(), now()
  );

  insert into auth.identities (
    id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at
  ) values (
    v_user_id, v_user_id,
    jsonb_build_object('sub', v_user_id::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
    'email', v_user_id::text, now(), now(), now()
  );

  insert into public.profiles (id, username, name, badge, role, "userType", "centreId", "centreName")
  values (v_user_id, v_username, v_name, v_badge, v_role, v_user_type, v_centre_id, v_centre_name);

  return v_username;
end;
$$;
grant execute on function public.admin_create_user(text, text, text, text, bigint, text) to anon, authenticated;
