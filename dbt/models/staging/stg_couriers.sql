select
    courier_id,
    trim(full_name) as full_name,
    trim(phone_number) as phone_number,
    initcap(trim(city)) as city,
    lower(trim(vehicle_type)) as vehicle_type,
    {{ to_utc('created_at') }} as created_at
from {{ source('raw', 'couriers') }}
{{ keep_latest('courier_id') }}
