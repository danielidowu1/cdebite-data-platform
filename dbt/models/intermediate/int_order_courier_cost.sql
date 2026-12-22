-- Shares each shift's pay across the orders picked up during that shift
with shifts as (
    select
        shift_id,
        courier_id,
        shift_start_at,
        iff(shift_end_at < shift_start_at, dateadd(day, 1, shift_end_at), shift_end_at) as shift_end_at,
        base_hourly_rate,
        peak_bonus_per_order
    from {{ ref('stg_courier_shifts') }}
),

matched as (
    select
        orders.order_id,
        shifts.shift_id,
        shifts.peak_bonus_per_order,
        datediff(minute, shifts.shift_start_at, shifts.shift_end_at) / 60 * shifts.base_hourly_rate as shift_cost
    from {{ ref('stg_orders') }} as orders
    inner join shifts
        on orders.courier_id = shifts.courier_id
        and orders.picked_up_at >= shifts.shift_start_at
        and orders.picked_up_at < shifts.shift_end_at
    qualify row_number() over (partition by orders.order_id order by shifts.shift_start_at desc) = 1
)

select
    order_id,
    shift_id,
    peak_bonus_per_order,
    round(shift_cost / count(*) over (partition by shift_id), 2) as shift_cost_share
from matched
