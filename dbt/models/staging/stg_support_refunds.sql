select
    ticket_id,
    order_id,
    lower(trim(reason)) as reason,
    try_to_decimal(refund_amount, 10, 2) as refund_amount,
    lower(trim(status)) as status,
    {{ sheet_timestamp('created_at') }} as created_at
from {{ source('raw', 'support_refunds_disputes') }}
{{ keep_latest('ticket_id') }}
