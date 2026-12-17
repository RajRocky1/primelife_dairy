-- PrimeLife Dairy
-- Migration: Business foundation

create table public.business_settings (
    id smallint primary key default 1
        check (id = 1),

    business_name text not null
        check (length(trim(business_name)) > 0),

    business_type text not null default 'both'
        check (business_type in ('production', 'resale', 'both')),

    milk_type text not null default 'cow'
        check (milk_type = 'cow'),

    default_price_per_litre numeric(12, 2) not null default 50.00
        check (default_price_per_litre > 0),

    delivery_shifts text not null default 'both'
        check (delivery_shifts in ('morning', 'evening', 'both')),

    quantity_unit text not null default 'litre'
        check (quantity_unit = 'litre'),

    quantity_increment numeric(4, 2) not null default 0.25
        check (quantity_increment = 0.25),

    pricing_mode text not null default 'customer_specific'
        check (pricing_mode = 'customer_specific'),

    branch_count smallint not null default 1
        check (branch_count = 1),

    currency_code text not null default 'INR'
        check (currency_code = 'INR'),

    timezone text not null default 'Asia/Kolkata',

    payment_due_days smallint not null default 5
        check (payment_due_days = 5),

    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

-- Enable security immediately.
alter table public.business_settings
enable row level security;

-- Block direct app access until role policies are implemented.
revoke all on table public.business_settings
from public, anon, authenticated;

-- Insert the confirmed business configuration.
insert into public.business_settings (
    id,
    business_name
)
values (
    1,
    'PrimeLife Dairy'
);

-- Preserve the existing temporary connectivity test.
create or replace function public.primelife_connection_test()
returns text
language sql
security invoker
set search_path = ''
as $$
    select 'connected'::text;
$$;

revoke execute on function public.primelife_connection_test()
from public, anon, authenticated;

grant execute on function public.primelife_connection_test()
to anon, authenticated;