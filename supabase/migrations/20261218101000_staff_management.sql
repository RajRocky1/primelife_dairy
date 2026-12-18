begin;

-- The existing role and permission tables remain the source of truth.
create table public.staff_management_audit (
    id bigint generated always as identity primary key,
    staff_user_id uuid not null references public.user_profiles(user_id),
    actor_user_id uuid not null references public.user_profiles(user_id),
    action text not null check (action in ('created', 'updated')),
    before_state jsonb,
    after_state jsonb not null,
    created_at timestamptz not null default clock_timestamp()
);

alter table public.staff_management_audit enable row level security;
revoke all on public.staff_management_audit from public, anon, authenticated;
grant select on public.staff_management_audit to authenticated;
create policy staff_management_audit_owner_read
on public.staff_management_audit for select to authenticated
using ((select app_private.is_active_owner()));

create index staff_management_audit_staff_idx
on public.staff_management_audit (staff_user_id, created_at desc);

-- The server never accepts arbitrary permission names.
create function app_private.validate_staff_permissions(p_permissions text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if p_permissions is null
       or cardinality(p_permissions) > 100
       or exists (
           select 1
           from unnest(p_permissions) as x(code)
           where x.code is null
              or not exists (
                  select 1 from public.permission_catalog c where c.code = x.code
              )
       )
       or cardinality(p_permissions) <> (
           select count(distinct x.code) from unnest(p_permissions) as x(code)
       ) then
        raise exception 'Invalid staff permissions' using errcode = '22023';
    end if;
end;
$$;
revoke all on function app_private.validate_staff_permissions(text[])
from public, anon, authenticated;

-- Used by the Edge Function with the caller's actual session JWT.
create function public.owner_can_manage_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select app_private.is_active_owner();
$$;
revoke all on function public.owner_can_manage_staff() from public, anon, authenticated;
grant execute on function public.owner_can_manage_staff() to authenticated;

-- Only MFA-verified active owners may read the staff directory,
-- including staff email addresses from the protected Auth schema.
create function public.owner_staff_directory()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    result jsonb;
begin
    if not app_private.is_active_owner() then
        raise exception 'Owner authorization required' using errcode = '42501';
    end if;

    select jsonb_build_object(
        'staff', coalesce((
            select jsonb_agg(jsonb_build_object(
                'user_id', p.user_id,
                'full_name', p.full_name,
                'email', coalesce(u.email, ''),
                'is_active', p.is_active,
                'updated_at', p.updated_at,
                'permissions', coalesce((
                    select jsonb_agg(sp.permission_code order by sp.permission_code)
                    from public.staff_permissions sp
                    where sp.staff_user_id = p.user_id and sp.is_enabled
                ), '[]'::jsonb)
            ) order by p.full_name, p.user_id)
            from public.user_profiles p
            join auth.users u on u.id = p.user_id
            where p.role = 'staff'
        ), '[]'::jsonb),
        'catalog', coalesce((
            select jsonb_agg(jsonb_build_object(
                'code', c.code,
                'label', c.description
            ) order by c.module, c.code)
            from public.permission_catalog c
        ), '[]'::jsonb)
    ) into result;

    return result;
end;
$$;
revoke all on function public.owner_staff_directory() from public, anon, authenticated;
grant execute on function public.owner_staff_directory() to authenticated;

-- Create the profile, grants and audit event in the SAME database
-- transaction as the Auth user created by the trusted Edge Function.
-- Auth may set app metadata after the INSERT, still within its transaction.
-- The marker is in admin-only app metadata, NOT user-editable metadata.
create function app_private.provision_staff_on_auth_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    provision jsonb;
    owner_id uuid;
    staff_name text;
    codes text[];
begin
    provision := new.raw_app_meta_data -> 'primelife_staff_provisioning';
    if provision is null then
        return new;
    end if;

    -- Do not re-provision during later Auth metadata updates.
    if tg_op = 'UPDATE' then
        if old.raw_app_meta_data -> 'primelife_staff_provisioning' is not null then
            return new;
        end if;
    end if;

    if jsonb_typeof(provision) <> 'object'
       or jsonb_typeof(provision -> 'permissions') is distinct from 'array' then
        raise exception 'Invalid staff provisioning' using errcode = '22023';
    end if;

    owner_id := (provision ->> 'owner_id')::uuid;
    staff_name := trim(provision ->> 'full_name');

    if staff_name is null or char_length(staff_name) not between 1 and 120
       or not exists (
           select 1 from public.user_profiles p
           where p.user_id = owner_id and p.role = 'owner' and p.is_active
       ) then
        raise exception 'Invalid staff provisioning' using errcode = '42501';
    end if;

    select coalesce(array_agg(x.code), array[]::text[])
    into codes
    from jsonb_array_elements_text(provision -> 'permissions') as x(code);

    perform app_private.validate_staff_permissions(codes);

    insert into public.user_profiles (user_id, full_name, role, is_active)
    values (new.id, staff_name, 'staff', true);

    insert into public.staff_permissions
        (staff_user_id, permission_code, is_enabled, granted_by)
    select new.id, x.code, true, owner_id
    from unnest(codes) as x(code);

    insert into public.staff_management_audit
        (staff_user_id, actor_user_id, action, after_state)
    values (
        new.id, owner_id, 'created',
        jsonb_build_object('full_name', staff_name, 'is_active', true,
                           'permissions', to_jsonb(codes))
    );

    return new;
end;
$$;
revoke all on function app_private.provision_staff_on_auth_insert()
from public, anon, authenticated;

create trigger primelife_provision_staff
after insert or update of raw_app_meta_data on auth.users
for each row
execute function app_private.provision_staff_on_auth_insert();

-- Update the profile and the explicit permission set atomically.
-- Compare the last revision to avoid overwriting edits from another device.
create function public.owner_update_staff(
    p_staff_user_id uuid,
    p_full_name text,
    p_is_active boolean,
    p_permissions text[],
    p_expected_updated_at timestamptz
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    previous public.user_profiles%rowtype;
    previous_permissions jsonb;
    updated_name text;
    actor uuid;
    changed_at timestamptz;
begin
    if not app_private.is_active_owner() then
        raise exception 'Owner authorization required' using errcode = '42501';
    end if;

    actor := auth.uid();
    updated_name := trim(p_full_name);
    if updated_name is null or char_length(updated_name) not between 1 and 120
       or p_is_active is null or p_expected_updated_at is null then
        raise exception 'Invalid staff details' using errcode = '22023';
    end if;

    perform app_private.validate_staff_permissions(p_permissions);

    select * into previous
    from public.user_profiles
    where user_id = p_staff_user_id and role = 'staff'
    for update;

    if not found then
        raise exception 'Staff record not found' using errcode = '22023';
    end if;
    if previous.updated_at <> p_expected_updated_at then
        raise exception 'The staff record has changed' using errcode = '40001';
    end if;

    select coalesce(jsonb_agg(sp.permission_code order by sp.permission_code), '[]'::jsonb)
    into previous_permissions
    from public.staff_permissions sp
    where sp.staff_user_id = p_staff_user_id and sp.is_enabled;

    changed_at := clock_timestamp();

    update public.user_profiles
    set full_name = updated_name,
        is_active = p_is_active,
        updated_at = changed_at
    where user_id = p_staff_user_id and role = 'staff';

    -- Preserve prior grant records while disabling no-longer-selected codes.
    update public.staff_permissions
    set is_enabled = false, updated_at = changed_at
    where staff_user_id = p_staff_user_id
      and is_enabled
      and not (permission_code = any(p_permissions));

    insert into public.staff_permissions
        (staff_user_id, permission_code, is_enabled, granted_by, granted_at, updated_at)
    select p_staff_user_id, x.code, true, actor, changed_at, changed_at
    from unnest(p_permissions) as x(code)
    on conflict (staff_user_id, permission_code) do update
        set is_enabled = true,
            granted_by = excluded.granted_by,
            granted_at = excluded.granted_at,
            updated_at = excluded.updated_at
        where not staff_permissions.is_enabled;

    insert into public.staff_management_audit
        (staff_user_id, actor_user_id, action, before_state, after_state)
    values (
        p_staff_user_id, actor, 'updated',
        jsonb_build_object('full_name', previous.full_name,
                           'is_active', previous.is_active,
                           'permissions', previous_permissions),
        jsonb_build_object('full_name', updated_name,
                           'is_active', p_is_active,
                           'permissions', to_jsonb(p_permissions))
    );
end;
$$;
revoke all on function public.owner_update_staff(uuid, text, boolean, text[], timestamptz)
from public, anon, authenticated;
grant execute on function public.owner_update_staff(uuid, text, boolean, text[], timestamptz)
to authenticated;

commit;
