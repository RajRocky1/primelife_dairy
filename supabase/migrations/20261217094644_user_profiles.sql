-- User profiles and application roles

create table public.user_profiles (
    user_id uuid primary key
        references auth.users(id)
        on delete restrict,

    full_name text not null
        check (length(trim(full_name)) > 0),

    role text not null
        check (role in ('owner', 'staff', 'customer')),

    is_active boolean not null default true,

    created_at timestamptz not null default now(),

    updated_at timestamptz not null default now()
);

-- Enforce exactly a maximum of one owner account.

create unique index user_profiles_single_owner
on public.user_profiles (role)
where role = 'owner';

-- Supporting index for role and status queries.

create index user_profiles_role_status_idx
on public.user_profiles (role, is_active);

-- Enable Row Level Security.

alter table public.user_profiles
enable row level security;

-- Prevent direct modification of roles and profiles.

revoke all on table public.user_profiles
from public, anon, authenticated;

grant select on table public.user_profiles
to authenticated;

-- Each user can read their own profile.

create policy user_profiles_read_own
on public.user_profiles
for select
to authenticated
using (
    user_id = (select auth.uid())
);

-- Allow the active owner to read business settings
-- only after completing multi-factor authentication.

grant select on table public.business_settings
to authenticated;

create policy business_settings_owner_read
on public.business_settings
for select
to authenticated
using (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
        select 1
        from public.user_profiles
        where user_id = (select auth.uid())
          and role = 'owner'
          and is_active = true
    )
);