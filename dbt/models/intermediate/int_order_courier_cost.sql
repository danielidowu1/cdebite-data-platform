with usual_rates as (
    select
        courier_id,
        avg(base_hourly_rate) as usual_hourly_rate,
        avg(peak_bonus_per_order) as usual_peak_bonus
    from {{ ref('stg_courier_shifts') }}
    group by courier_id
),

matched_shifts as (
    select
        orders.order_id,
        shifts.shift_id,
        shifts.base_hourly_rate,
        shifts.peak_bonus_per_order
    from {{ ref('stg_orders') }} as orders
    inner join {{ ref('stg_courier_shifts') }} as shifts
        on orders.courier_id = shifts.courier_id
        and orders.picked_up_at >= shifts.shift_start_at
        and orders.picked_up_at < iff(
            shifts.shift_end_at < shifts.shift_start_at,
            dateadd(day, 1, shifts.shift_end_at),
            shifts.shift_end_at
        )
    qualify row_number() over (partition by orders.order_id order by shifts.shift_start_at desc) = 1
)

select
    orders.order_id,
    matched_shifts.shift_id,
    coalesce(matched_shifts.peak_bonus_per_order, usual_rates.usual_peak_bonus) as peak_bonus_per_order,
    round(
        datediff(minute, orders.picked_up_at, orders.delivered_at) / 60
        * coalesce(matched_shifts.base_hourly_rate, usual_rates.usual_hourly_rate),
        2
    ) as delivery_pay
from {{ ref('stg_orders') }} as orders
left join matched_shifts on orders.order_id = matched_shifts.order_id
left join usual_rates on orders.courier_id = usual_rates.courier_id
where orders.picked_up_at is not null