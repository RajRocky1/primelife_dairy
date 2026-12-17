-- Permission catalogue

create table public.permission_catalog (
    code text primary key,
    module text not null,
    description text not null
);

insert into public.permission_catalog
    (code, module, description)
values
    ('business.read', 'business', 'View business settings'),
    ('customers.read', 'customers', 'View customers'),
    ('customers.create', 'customers', 'Register customers'),
    ('customers.update', 'customers', 'Update customer records'),
    ('deliveries.read', 'deliveries', 'View deliveries'),
    ('deliveries.record', 'deliveries', 'Record daily deliveries'),
    ('billing.read', 'billing', 'View bills'),
    ('payments.read', 'payments', 'View payments'),
    ('payments.record', 'payments', 'Record payments'),
    ('requests.review', 'customer_portal', 'Review customer requests'),
    ('production.read', 'production', 'View milk production'),
    ('production.record', 'production', 'Record milk production'),
    ('inventory.read', 'inventory', 'View stock'),
    ('inventory.record', 'inventory', 'Record stock movements'),
    ('expenses.read', 'expenses', 'View expenses'),
    ('expenses.record', 'expenses', 'Record expenses'),
    ('reports.read', 'reports', 'View reports'),
    ('notifications.send', 'notifications', 'Send notifications');

-- Support foreign keys that enforce application roles.

alter table public.user_profiles
add constraint user_profiles_user_role_unique
unique (user_id, role);

-- Individual staff permissions

create table public.staff_permissions (
    staff_user_id uuid not null,

    staff_role text not null default 'staff'
        check (staff_role = 'staff'),

    permission_code text not null
        references public.permission_catalog(code),

    is_enabled boolean not null default true,

    granted_by uuid not null,

    granted_by_role text not null default 'owner'
        check (granted_by_role = 'owner'),

    granted_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    primary key (staff_user_id, permission_code),

    foreign key (staff_user_id, staff_role)
        references public.user_profiles(user_id, role),

    foreign key (granted_by, granted_by_role)
        references public.user_profiles(user_id, role)
);

-- Enable Row Level Security.

alter table public.permission_catalog
enable row level security;

alter table public.staff_permissions
enable row level security;

revoke all on table
    public.permission_catalog,
    public.staff_permissions
from public, anon, authenticated;

grant select on table
    public.permission_catalog,
    public.staff_permissions
to authenticated;

-- Private authorization helpers.
-- Do not expose this schema through the Data API.

create schema if not exists app_private;

revoke all on schema app_private
from public, anon, authenticated;

grant usage on schema app_private
to authenticated;

-- Verify that the caller is an active, MFA-verified owner.

create function app_private.is_active_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.user_profiles
        where user_id = auth.uid()
          and role = 'owner'
          and is_active = true
          and (auth.jwt() ->> 'aal') = 'aal2'
    );
$$;

-- Verify the caller's individual staff permission.

create function app_private.staff_has_permission(
    requested_permission text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.staff_permissions sp
        join public.user_profiles up
          on up.user_id = sp.staff_user_id
        where up.user_id = auth.uid()
          and up.role = 'staff'
          and up.is_active = true
          and sp.permission_code = requested_permission
          and sp.is_enabled = true
    );
$$;

revoke all on function app_private.is_active_owner()
from public, anon, authenticated;

revoke all on function
app_private.staff_has_permission(text)
from public, anon, authenticated;

grant execute on function app_private.is_active_owner()
to authenticated;

grant execute on function
app_private.staff_has_permission(text)
to authenticated;

-- Owner can view user profiles.

create policy user_profiles_owner_read
on public.user_profiles
for select
to authenticated
using (
    (select app_private.is_active_owner())
);

-- Catalogue access for owner and active staff.

create policy permission_catalog_read
on public.permission_catalog
for select
to authenticated
using (
    (select app_private.is_active_owner())
    or exists (
        select 1
        from public.user_profiles
        where user_id = (select auth.uid())
          and role = 'staff'
          and is_active = true
    )
);

-- Staff can view only their own assigned permissions.
-- Owner can view all assigned permissions.

create policy staff_permissions_read
on public.staff_permissions
for select
to authenticated
using (
    (select app_private.is_active_owner())
    or (
        staff_user_id = (select auth.uid())
        and exists (
            select 1
            from public.user_profiles
            where user_id = (select auth.uid())
              and role = 'staff'
              and is_active = true
        )
    )
);

-- Staff access to business settings requires permission.

create policy business_settings_staff_read
on public.business_settings
for select
to authenticated
using (
    (select app_private.staff_has_permission('business.read'))
);