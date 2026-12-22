-- 0036: user master roles/labels, item price+creator, doc delete restriction, stock register pdf
create or replace function public.admin_create_user(
  p_username text,
  p_password text,
  p_name text,
  p_role text,
  p_centre_id bigint default null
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

  if v_role = 'CENTRE' then
    if p_centre_id is null then
      raise exception 'Centre is required for a centre user';
    end if;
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

  insert into public.profiles (id, username, name, role, "userType", "centreId", "centreName")
  values (v_user_id, v_username, v_name, v_role, v_user_type, v_centre_id, v_centre_name);

  return v_username;
end;
$$;
grant execute on function public.admin_create_user(text, text, text, text, bigint) to anon, authenticated;

-- Items: add price + creator audit
alter table public.items add column if not exists price numeric(14,2);
alter table public.items add column if not exists "createdBy" uuid references auth.users(id);
alter table public.items add column if not exists "createdByName" text not null default '';
alter table public.centres add column if not exists "createdBy" uuid references auth.users(id);
alter table public.centres add column if not exists "createdByName" text not null default '';

-- Document delete: only superadmin or ASO/CRUD (not centre users)
drop policy if exists "documents_delete" on public.documents;
drop policy if exists "documents_delete_own_or_admin" on public.documents;
create policy "documents_delete" on public.documents for delete to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and (p.role = 'SUPERADMIN' or p."userType" in ('ASO ADMIN','CRUD','ASO'))
  )
);
