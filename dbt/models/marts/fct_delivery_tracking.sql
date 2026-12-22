-- One row per order: summary of the courier's GPS pings
select
    order_id,
    courier_id,
    count(*) as ping_count,
    min(pinged_at) as first_ping_at,
    max(pinged_at) as last_ping_at,
    round(avg(speed_kmh), 1) as avg_speed_kmh
from {{ ref('stg_driver_gps_pings') }}
where order_id is not null
group by order_id, courier_id
