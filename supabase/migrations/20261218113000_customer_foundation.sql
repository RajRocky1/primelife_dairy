begin;

-- PHASE 09.1: customer profiles, exact litre quantities, financial terms,
-- immutable history and the transaction used by the registration screen.

create table public.customers (
    customer_id uuid primary key default gen_random_uuid(),
    customer_number bigint generated always as identity unique,
    customer_code text generated always as (
        'PLD-' || lpad(customer_number::text,
            greatest(4, char_length(customer_number::text)), '0')
    ) stored unique,

    full_name text not null check (char_length(btrim(full_name)) between 1 and 120),
    mobile text not null check (mobile ~ '^\+[1-9][0-9]{7,14}$'),
    address text not null check (char_length(btrim(address)) between 1 and 1000),
    joined_on date not null default (now() at time zone 'Asia/Kolkata')::date,
    notes text check (char_length(notes) <= 2000),

    latitude numeric check (latitude between -90 and 90),
    longitude numeric check (longitude between -180 and 180),
    maps_url text check (char_length(maps_url) <= 2048 and maps_url ~ '^https://'),
    check ((latitude is null) = (longitude is null)),

    morning_quantity_litres numeric not null default 0
        check (morning_quantity_litres between 0 and 1000000
               and mod(morning_quantity_litres, 0.25) = 0),
    evening_quantity_litres numeric not null default 0
        check (evening_quantity_litres between 0 and 1000000
               and mod(evening_quantity_litres, 0.25) = 0),

    status text not null default 'active'
        check (status in ('active', 'paused', 'inactive')),
    archived_at timestamptz,
    check (archived_at is null or status = 'inactive'),

    -- Client-supplied idempotency key prevents accidental duplicate
    -- registrations when a request succeeds but its response is lost.
    registration_request_id uuid not null,
    created_by uuid not null references public.user_profiles(user_id) on delete restrict,
    updated_by uuid not null references public.user_profiles(user_id) on delete restrict,
    created_at timestamptz not null default clock_timestamp(),
    updated_at timestamptz not null default clock_timestamp(),
    unique (created_by, registration_request_id)
);

-- Shared household mobile numbers are permitted with duplicate warning.
create index customers_mobile_idx on public.customers (mobile);
create index customers_status_idx on public.customers (status, archived_at);
create index customers_name_idx on public.customers (lower(full_name));

-- Pricing is stored separately so delivery and future billing transactions
-- can preserve the price that actually applied, not recalculate old bills.
create table public.customer_prices (
    customer_id uuid primary key references public.customers(customer_id) on delete restrict,
    price_per_litre numeric not null
        check (price_per_litre > 0 and price_per_litre <= 9999999999.99
               and mod(price_per_litre, 0.01) = 0),
    change_reason text not null check (char_length(btrim(change_reason)) between 1 and 500),
    updated_by uuid not null references public.user_profiles(user_id) on delete restrict,
    updated_at timestamptz not null default clock_timestamp()
);

-- Positive balance = amount owed to the dairy; negative = customer advance.
-- Later billing transactions must preserve this opening entry and its history.
create table public.customer_opening_balances (
    customer_id uuid primary key references public.customers(customer_id) on delete restrict,
    amount numeric not null default 0
        check (amount between -9999999999.99 and 9999999999.99
               and mod(amount, 0.01) = 0),
    as_of_date date not null,
    change_reason text not null check (char_length(btrim(change_reason)) between 1 and 500),
    updated_by uuid not null references public.user_profiles(user_id) on delete restrict,
    updated_at timestamptz not null default clock_timestamp()
);

create table public.customer_price_history (
    history_id uuid primary key default gen_random_uuid(),
    customer_id uuid not null references public.customers(customer_id) on delete restrict,
    previous_price_per_litre numeric,
    price_per_litre numeric not null,
    reason text not null,
    changed_by uuid not null references public.user_profiles(user_id) on delete restrict,
    changed_at timestamptz not null default clock_timestamp()
);

create table public.customer_opening_balance_history (
    history_id uuid primary key default gen_random_uuid(),
    customer_id uuid not null references public.customers(customer_id) on delete restrict,
    previous_amount numeric,
    amount numeric not null,
    as_of_date date not null,
    reason text not null,
    changed_by uuid not null references public.user_profiles(user_id) on delete restrict,
    changed_at timestamptz not null default clock_timestamp()
);

create table public.customer_quantity_history (
    history_id uuid primary key default gen_random_uuid(),
    customer_id uuid not null references public.customers(customer_id) on delete restrict,
    previous_morning_litres numeric,
    previous_evening_litres numeric,
    morning_quantity_litres numeric not null,
    evening_quantity_litres numeric not null,
    changed_by uuid not null references public.user_profiles(user_id) on delete restrict,
    changed_at timestamptz not null default clock_timestamp()
);

create table public.customer_status_history (
    history_id uuid primary key default gen_random_uuid(),
    customer_id uuid not null references public.customers(customer_id) on delete restrict,
    previous_status text,
    status text not null,
    archived_at timestamptz,
    changed_by uuid not null references public.user_profiles(user_id) on delete restrict,
    changed_at timestamptz not null default clock_timestamp()
);

create index customer_price_history_customer_idx
    on public.customer_price_history (customer_id, changed_at desc);
create index customer_opening_history_customer_idx
    on public.customer_opening_balance_history (customer_id, changed_at desc);
create index customer_quantity_history_customer_idx
    on public.customer_quantity_history (customer_id, changed_at desc);
create index customer_status_history_customer_idx
    on public.customer_status_history (customer_id, changed_at desc);

-- All app-facing tables use explicit grants and RLS immediately.
alter table public.customers enable row level security;
alter table public.customer_prices enable row level security;
alter table public.customer_opening_balances enable row level security;
alter table public.customer_price_history enable row level security;
alter table public.customer_opening_balance_history enable row level security;
alter table public.customer_quantity_history enable row level security;
alter table public.customer_status_history enable row level security;

revoke all on table
    public.customers,
    public.customer_prices,
    public.customer_opening_balances,
    public.customer_price_history,
    public.customer_opening_balance_history,
    public.customer_quantity_history,
    public.customer_status_history
from public, anon, authenticated;

revoke all on sequence public.customers_customer_number_seq
from public, anon, authenticated;

grant select on table
    public.customers,
    public.customer_prices,
    public.customer_opening_balances,
    public.customer_price_history,
    public.customer_opening_balance_history,
    public.customer_quantity_history,
    public.customer_status_history
to authenticated;

-- The existing functions check the authenticated caller, active profile,
-- owner AAL2 or the staff member's currently enabled permission.
create policy customers_read on public.customers for select to authenticated
using ((select app_private.is_active_owner())
       or (select app_private.staff_has_permission('customers.read')));

create policy customer_prices_read on public.customer_prices for select to authenticated
using ((select app_private.is_active_owner())
       or (select app_private.staff_has_permission('customers.read')));

create policy customer_price_history_read on public.customer_price_history for select to authenticated
using ((select app_private.is_active_owner())
       or (select app_private.staff_has_permission('customers.read')));

create policy customer_quantity_history_read on public.customer_quantity_history for select to authenticated
using ((select app_private.is_active_owner())
       or (select app_private.staff_has_permission('customers.read')));

create policy customer_status_history_read on public.customer_status_history for select to authenticated
using ((select app_private.is_active_owner())
       or (select app_private.staff_has_permission('customers.read')));

-- Owner's selected rule: staff with customers.update may manage the
-- financial terms. Viewing the customer directory is also required to
-- read opening-balance records; create-only staff cannot list balances.
create policy customer_opening_balances_read on public.customer_opening_balances for select to authenticated
using ((select app_private.is_active_owner())
       or ((select app_private.staff_has_permission('customers.read'))
           and (select app_private.staff_has_permission('customers.update'))));

create policy customer_opening_balance_history_read on public.customer_opening_balance_history for select to authenticated
using ((select app_private.is_active_owner())
       or ((select app_private.staff_has_permission('customers.read'))
           and (select app_private.staff_has_permission('customers.update'))));

-- No direct client INSERT, UPDATE or DELETE. Writes go through explicitly
-- authorized transactions. Customer portal read policies come later.

create function app_private.record_customer_profile_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if tg_op = 'INSERT' then
        insert into public.customer_quantity_history
            (customer_id, morning_quantity_litres, evening_quantity_litres, changed_by)
        values (new.customer_id, new.morning_quantity_litres, new.evening_quantity_litres, new.updated_by);

        insert into public.customer_status_history
            (customer_id, status, archived_at, changed_by)
        values (new.customer_id, new.status, new.archived_at, new.updated_by);
    else
        if new.morning_quantity_litres is distinct from old.morning_quantity_litres
           or new.evening_quantity_litres is distinct from old.evening_quantity_litres then
            insert into public.customer_quantity_history
                (customer_id, previous_morning_litres, previous_evening_litres,
                 morning_quantity_litres, evening_quantity_litres, changed_by)
            values (new.customer_id, old.morning_quantity_litres, old.evening_quantity_litres,
                    new.morning_quantity_litres, new.evening_quantity_litres, new.updated_by);
        end if;
        if new.status is distinct from old.status or new.archived_at is distinct from old.archived_at then
            insert into public.customer_status_history
                (customer_id, previous_status, status, archived_at, changed_by)
            values (new.customer_id, old.status, new.status, new.archived_at, new.updated_by);
        end if;
    end if;
    return new;
end;
$$;

revoke all on function app_private.record_customer_profile_history()
from public, anon, authenticated;

create trigger customer_profile_history_trigger
after insert or update of morning_quantity_litres, evening_quantity_litres, status, archived_at
on public.customers for each row
execute function app_private.record_customer_profile_history();

create function app_private.record_customer_price_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    previous numeric;
begin
    if tg_op = 'UPDATE' then
        if new.price_per_litre is not distinct from old.price_per_litre then return new; end if;
        previous := old.price_per_litre;
    end if;
    insert into public.customer_price_history
        (customer_id, previous_price_per_litre, price_per_litre, reason, changed_by)
    values (new.customer_id, previous, new.price_per_litre, new.change_reason, new.updated_by);
    return new;
end;
$$;

revoke all on function app_private.record_customer_price_history()
from public, anon, authenticated;

create trigger customer_price_history_trigger
after insert or update of price_per_litre on public.customer_prices for each row
execute function app_private.record_customer_price_history();

create function app_private.record_customer_opening_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    previous numeric;
begin
    if tg_op = 'UPDATE' then
        if new.amount is not distinct from old.amount
           and new.as_of_date is not distinct from old.as_of_date then return new; end if;
        previous := old.amount;
    end if;
    insert into public.customer_opening_balance_history
        (customer_id, previous_amount, amount, as_of_date, reason, changed_by)
    values (new.customer_id, previous, new.amount, new.as_of_date, new.change_reason, new.updated_by);
    return new;
end;
$$;

revoke all on function app_private.record_customer_opening_history()
from public, anon, authenticated;

create trigger customer_opening_history_trigger
after insert or update of amount, as_of_date on public.customer_opening_balances for each row
execute function app_private.record_customer_opening_history();

-- Prepare the registration backend for Phase 09.2. Never trust client
-- supplied role, customer ID, financial defaults or actor identity.
create function public.customer_create(
    p_request_id uuid,
    p_full_name text,
    p_mobile text,
    p_address text,
    p_morning_quantity_litres numeric,
    p_evening_quantity_litres numeric,
    p_joined_on date default null,
    p_notes text default null,
    p_maps_url text default null,
    p_latitude numeric default null,
    p_longitude numeric default null,
    p_price_per_litre numeric default null,
    p_opening_balance numeric default 0,
    p_allow_duplicate_mobile boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    actor uuid := auth.uid();
    is_owner boolean := app_private.is_active_owner();
    can_set_terms boolean;
    normalized_mobile text;
    default_price numeric;
    selected_price numeric;
    opening numeric;
    joining date;
    duplicate_mobile boolean;
    created public.customers%rowtype;
begin
    if actor is null or not (is_owner or app_private.staff_has_permission('customers.create')) then
        raise exception 'Customer creation permission required' using errcode = '42501';
    end if;
    if p_request_id is null then
        raise exception 'Registration request ID is required' using errcode = '22023';
    end if;

    -- Retry after a committed request: return the original generated ID.
    select * into created
    from public.customers
    where created_by = actor and registration_request_id = p_request_id;
    if found then
        return jsonb_build_object('outcome', 'already_created',
            'customer_id', created.customer_id, 'customer_code', created.customer_code);
    end if;

    normalized_mobile := regexp_replace(btrim(p_mobile), '[[:space:]()-]', '', 'g');
    if normalized_mobile ~ '^[0-9]{10}$' then
        normalized_mobile := '+91' || normalized_mobile;
    elsif normalized_mobile ~ '^91[0-9]{10}$' then
        normalized_mobile := '+' || normalized_mobile;
    end if;
    if normalized_mobile is null or normalized_mobile !~ '^\+[1-9][0-9]{7,14}$' then
        raise exception 'Enter a valid mobile number' using errcode = '22023';
    end if;

    select default_price_per_litre into default_price
    from public.business_settings where id = 1;
    if default_price is null then
        raise exception 'Business settings unavailable' using errcode = '22023';
    end if;

    selected_price := coalesce(p_price_per_litre, default_price);
    opening := coalesce(p_opening_balance, 0);
    joining := coalesce(p_joined_on, (now() at time zone 'Asia/Kolkata')::date);

    can_set_terms := is_owner or app_private.staff_has_permission('customers.update');
    if not can_set_terms and (selected_price <> default_price or opening <> 0) then
        raise exception 'Customer update permission is required to set financial terms' using errcode = '42501';
    end if;

    -- Serialize same-mobile registrations, including concurrent devices.
    -- A warning is not a uniqueness restriction: households may share numbers.
    perform pg_advisory_xact_lock(hashtextextended(normalized_mobile, 0));

    -- A same-request retry can arrive while the first request holds the lock.
    select * into created from public.customers
    where created_by = actor and registration_request_id = p_request_id;
    if found then
        return jsonb_build_object('outcome', 'already_created',
            'customer_id', created.customer_id, 'customer_code', created.customer_code);
    end if;

    select exists(select 1 from public.customers c where c.mobile = normalized_mobile)
    into duplicate_mobile;
    if duplicate_mobile and not coalesce(p_allow_duplicate_mobile, false) then
        return jsonb_build_object('outcome', 'duplicate_mobile');
    end if;

    -- All records and their history are committed together or not at all.
    insert into public.customers (
        full_name, mobile, address, joined_on, notes, maps_url, latitude, longitude,
        morning_quantity_litres, evening_quantity_litres,
        registration_request_id, created_by, updated_by
    ) values (
        btrim(p_full_name), normalized_mobile, btrim(p_address), joining,
        nullif(btrim(p_notes), ''), nullif(btrim(p_maps_url), ''), p_latitude, p_longitude,
        p_morning_quantity_litres, p_evening_quantity_litres, p_request_id, actor, actor
    )
    on conflict (created_by, registration_request_id) do nothing
    returning * into created;

    if not found then
        select * into created from public.customers
        where created_by = actor and registration_request_id = p_request_id;
        if not found then
            raise exception 'Registration could not be confirmed' using errcode = '40001';
        end if;
        return jsonb_build_object('outcome', 'already_created',
            'customer_id', created.customer_id, 'customer_code', created.customer_code);
    end if;

    insert into public.customer_prices
        (customer_id, price_per_litre, change_reason, updated_by)
    values (created.customer_id, selected_price, 'Customer registration', actor);

    insert into public.customer_opening_balances
        (customer_id, amount, as_of_date, change_reason, updated_by)
    values (created.customer_id, opening, joining, 'Customer registration', actor);

    return jsonb_build_object('outcome', 'created',
        'customer_id', created.customer_id, 'customer_code', created.customer_code);
end;
$$;

revoke all on function public.customer_create(
    uuid, text, text, text, numeric, numeric, date, text, text, numeric, numeric,
    numeric, numeric, boolean
) from public, anon, authenticated;

grant execute on function public.customer_create(
    uuid, text, text, text, numeric, numeric, date, text, text, numeric, numeric,
    numeric, numeric, boolean
) to authenticated;

commit;
