select
    order_id,
    user_id,
    restaurant_id,
    courier_id,
    upper(trim(promo_code)) as promo_code,
    lower(trim(order_status)) as order_status,
    subtotal_amount::number(10, 2) as subtotal_amount,
    delivery_fee::number(10, 2) as delivery_fee,
    discount_amount::number(10, 2) as discount_amount,
    total_amount::number(10, 2) as total_amount,
    {{ to_utc('placed_at') }} as placed_at,
    {{ to_utc('preparing_at') }} as preparing_at,
    {{ to_utc('picked_up_at') }} as picked_up_at,
    {{ to_utc('delivered_at') }} as delivered_at,
    {{ to_utc('cancelled_at') }} as cancelled_at,
    {{ to_utc('updated_at') }} as updated_at
from {{ source('raw', 'orders') }}
{{ keep_latest('order_id') }}
