select
    event_id,
    session_id,
    user_id,
    order_id,
    restaurant_id,
    lower(trim(event_name)) as event_name,
    upper(trim(promo_code)) as promo_code,
    lower(trim(device_platform)) as device_platform,
    app_version,
    initcap(trim(city)) as city,
    try_parse_json(event_properties) as event_properties,
    {{ to_utc('event_timestamp') }} as event_at,
    {{ to_utc('ingested_at') }} as ingested_at
from {{ source('raw', 'app_events') }}
{{ keep_latest('event_id') }}
