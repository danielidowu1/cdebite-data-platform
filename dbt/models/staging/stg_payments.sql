select
    payment_id,
    order_id,
    lower(trim(payment_method)) as payment_method,
    lower(trim(payment_status)) as payment_status,
    amount::number(10, 2) as amount,
    upper(trim(currency)) as currency,
    provider_txn_ref,
    attempt_number::int as attempt_number,
    {{ to_utc('created_at') }} as created_at,
    {{ to_utc('updated_at') }} as updated_at
from {{ source('raw', 'payments') }}
{{ keep_latest('payment_id') }}
