select
    shift_id,
    courier_id,
    initcap(trim(city)) as city,
    lower(trim(vehicle_type)) as vehicle_type,
    {{ sheet_timestamp('shift_start_ts') }} as shift_start_at,
    {{ sheet_timestamp('shift_end_ts') }} as shift_end_at,
    try_to_decimal(base_hourly_rate, 10, 2) as base_hourly_rate,
    try_to_decimal(peak_bonus_per_order, 10, 2) as peak_bonus_per_order
from {{ source('raw', 'courier_shifts_incentives') }}
{{ keep_latest('shift_id') }}
