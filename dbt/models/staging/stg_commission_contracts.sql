select
    contract_id,
    restaurant_id,
    trim(restaurant_name) as restaurant_name,
    try_to_decimal(commission_pct, 10, 2) / 100 as commission_rate,
    try_to_decimal(onboarding_fee, 10, 2) as onboarding_fee,
    to_date(effective_from) as effective_from,
    to_date(effective_to) as effective_to
from {{ source('raw', 'restaurant_commission_contracts') }}
{{ keep_latest('restaurant_id, effective_from') }}
