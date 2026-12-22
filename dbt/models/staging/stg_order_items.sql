select
    order_item_id,
    order_id,
    trim(item_name) as item_name,
    trim(item_category) as item_category,
    quantity::int as quantity,
    unit_price::number(10, 2) as unit_price,
    line_total::number(10, 2) as line_total,
    {{ to_utc('created_at') }} as created_at
from {{ source('raw', 'order_items') }}
{{ keep_latest('order_item_id') }}
