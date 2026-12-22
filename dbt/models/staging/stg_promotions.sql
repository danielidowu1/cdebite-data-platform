select
    campaign_promo_id,
    trim(campaign_name) as campaign_name,
    upper(trim(promo_code)) as promo_code,
    lower(trim(discount_type)) as discount_type,
    try_to_decimal(discount_value, 10, 2) as discount_value,
    try_to_decimal(min_order_subtotal, 10, 2) as min_order_subtotal,
    to_date(start_date) as start_date,
    to_date(end_date) as end_date,
    trim(target_city) as target_city
from {{ source('raw', 'marketing_campaigns_promos') }}
{{ keep_latest('campaign_promo_id') }}
