select
    restaurant_id,
    trim(restaurant_name) as restaurant_name,
    trim(cuisine_type) as cuisine_type,
    initcap(trim(city)) as city,
    trim(street_address) as street_address,
    latitude::float as latitude,
    longitude::float as longitude,
    avg_prep_time_mins::number(10, 2) as avg_prep_time_mins,
    is_active::boolean as is_active,
    {{ to_utc('created_at') }} as created_at,
    {{ to_utc('updated_at') }} as updated_at
from {{ source('raw', 'restaurants') }}
{{ keep_latest('restaurant_id') }}
