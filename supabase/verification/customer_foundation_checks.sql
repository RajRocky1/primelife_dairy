-- Read-only installation checks. Run in the development project's SQL Editor
-- after applying the migration. These statements create no customer records.

with expected(table_name) as (
    values
        ('customers'),
        ('customer_prices'),
        ('customer_opening_balances'),
        ('customer_price_history'),
        ('customer_opening_balance_history'),
        ('customer_quantity_history'),
        ('customer_status_history')
),
checks as (
    select e.table_name, c.oid, c.relrowsecurity
    from expected e
    left join pg_namespace n on n.nspname = 'public'
    left join pg_class c on c.relnamespace = n.oid and c.relname = e.table_name
)
select
    count(oid) as tables_created,
    bool_and(coalesce(relrowsecurity, false)) as all_rls_enabled,
    bool_or(coalesce(has_table_privilege('anon', oid, 'SELECT'), false))
        as anon_can_read,
    bool_or(
        coalesce(has_table_privilege('authenticated', oid, 'INSERT'), false)
        or coalesce(has_table_privilege('authenticated', oid, 'UPDATE'), false)
        or coalesce(has_table_privilege('authenticated', oid, 'DELETE'), false)
    ) as direct_app_writes_allowed,
    has_function_privilege('anon',
        'public.customer_create(uuid,text,text,text,numeric,numeric,date,text,text,numeric,numeric,numeric,numeric,boolean)',
        'EXECUTE') as anon_can_execute_registration,
    has_function_privilege('authenticated',
        'public.customer_create(uuid,text,text,text,numeric,numeric,date,text,text,numeric,numeric,numeric,numeric,boolean)',
        'EXECUTE') as signed_in_can_call_registration
from checks;

-- Expected: 7 | true | false | false | false | true
-- An execute grant is not unrestricted authorization: the registration function
-- independently checks owner MFA or the current staff create permission.
