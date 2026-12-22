-- One row per app session: which funnel steps the customer reached
select
    session_id,
    max(user_id) as user_id,
    max(city) as city,
    max(device_platform) as device_platform,
    min(event_at) as session_started_at,
    max(iff(event_name = 'app_opened', 1, 0)) as opened_app,
    max(iff(event_name = 'restaurant_viewed', 1, 0)) as viewed_restaurant,
    max(iff(event_name = 'item_added', 1, 0)) as added_item,
    max(iff(event_name = 'checkout_started', 1, 0)) as started_checkout,
    max(iff(event_name = 'order_placed', 1, 0)) as placed_order
from {{ ref('fct_app_events') }}
group by session_id
