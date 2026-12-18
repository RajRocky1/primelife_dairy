begin;

-- A read-only snapshot for the calling staff member.
-- SECURITY INVOKER preserves all existing RLS policies.
create function public.staff_dashboard_access()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
    select jsonb_build_object(
        'user_id', p.user_id,
        'full_name', p.full_name,
        'permissions', coalesce((
            select jsonb_agg(
                jsonb_build_object(
                    'code', sp.permission_code,
                    'label', c.description
                ) order by c.module, sp.permission_code
            )
            from public.staff_permissions sp
            join public.permission_catalog c on c.code = sp.permission_code
            where sp.staff_user_id = p.user_id and sp.is_enabled = true
        ), '[]'::jsonb),
        'business_settings', case
            when app_private.staff_has_permission('business.read') then (
                select jsonb_build_object(
                    'business_name', b.business_name,
                    'default_price_per_litre', b.default_price_per_litre,
                    'quantity_increment', b.quantity_increment,
                    'delivery_shifts', b.delivery_shifts,
                    'milk_type', b.milk_type
                )
                from public.business_settings b
                where b.id = 1
            )
            else null
        end
    )
    from public.user_profiles p
    where p.user_id = auth.uid()
      and p.role = 'staff'
      and p.is_active = true;
$$;

revoke all on function public.staff_dashboard_access() from public, anon, authenticated;
grant execute on function public.staff_dashboard_access() to authenticated;

commit;
