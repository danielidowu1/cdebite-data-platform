select
    user_id,
    trim(full_name) as full_name,
    lower(trim(email)) as email,
    trim(phone_number) as phone_number,
    initcap(trim(city)) as city,
    lower(trim(account_status)) as account_status,
    {{ to_utc('signup_at') }} as signup_at,
    {{ to_utc('updated_at') }} as updated_at
from {{ source('raw', 'users') }}
{{ keep_latest('user_id') }}
