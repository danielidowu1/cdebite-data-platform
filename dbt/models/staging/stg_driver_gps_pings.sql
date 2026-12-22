select
    ping_id,
    courier_id,
    order_id,
    lower(trim(courier_status)) as courier_status,
    try_to_double(latitude) as latitude,
    try_to_double(longitude) as longitude,
    try_to_double(speed_kmh) as speed_kmh,
    try_to_double(heading_deg) as heading_deg,
    try_to_double(accuracy_m) as accuracy_m,
    try_to_double(battery_pct) as battery_pct,
    {{ to_utc('ping_timestamp') }} as pinged_at,
    {{ to_utc('received_at') }} as received_at
from {{ source('raw', 'driver_gps_pings') }}
{{ keep_latest('ping_id') }}
