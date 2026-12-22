-- One row per order: money, delivery times and customer order history

-- Step 1: payment attempts and money actually received
with payments as (
    select
        order_id,
        count(*) as payment_attempts,
        sum(iff(payment_status = 'succeeded', amount, 0)) as paid_amount
    from {{ ref('stg_payments') }}
    group by order_id
),

-- Step 2: refunds, approved and pending kept apart
refunds as (
    select
        order_id,
        sum(iff(status = 'approved', refund_amount, 0)) as approved_refund_amount,
        sum(iff(status = 'pending', refund_amount, 0)) as pending_refund_amount
    from {{ ref('stg_support_refunds') }}
    group by order_id
),

-- Step 3: bring everything together, one row per order
joined as (
    select
        orders.*,
        restaurants.city,
        restaurants.cuisine_type,
        restaurants.avg_prep_time_mins,
        contracts.commission_rate,
        coalesce(payments.payment_attempts, 0) as payment_attempts,
        coalesce(payments.paid_amount, 0) as paid_amount,
        coalesce(refunds.approved_refund_amount, 0) as approved_refund_amount,
        coalesce(refunds.pending_refund_amount, 0) as pending_refund_amount,
        courier_cost.shift_id is not null as has_shift_coverage,
        coalesce(courier_cost.delivery_pay, 0) as delivery_pay,
        coalesce(courier_cost.peak_bonus_per_order, 0) as peak_bonus_per_order,
        hour(convert_timezone('UTC', 'Europe/Lisbon', orders.placed_at)) in (12, 13, 19, 20, 21) as is_peak_hour,
        datediff(minute, orders.preparing_at, orders.picked_up_at) as prep_minutes,
        datediff(minute, orders.picked_up_at, orders.delivered_at) as transit_minutes,
        datediff(minute, orders.placed_at, orders.delivered_at) as total_minutes,
        row_number() over (partition by orders.user_id order by orders.placed_at, orders.order_id) as customer_order_number
    from {{ ref('stg_orders') }} as orders
    left join {{ ref('stg_restaurants') }} as restaurants
        on orders.restaurant_id = restaurants.restaurant_id
    left join {{ ref('stg_commission_contracts') }} as contracts
        on orders.restaurant_id = contracts.restaurant_id
        and orders.placed_at::date between contracts.effective_from and contracts.effective_to
    left join payments on orders.order_id = payments.order_id
    left join refunds on orders.order_id = refunds.order_id
    left join {{ ref('int_order_courier_cost') }} as courier_cost
        on orders.order_id = courier_cost.order_id
),

-- Step 4: turn it into money, and flag late orders
costed as (
    select
        *,
        iff(order_status = 'delivered', round(subtotal_amount * commission_rate, 2), 0) as commission_revenue,
        iff(order_status = 'delivered', delivery_fee, 0) as delivery_revenue,
        iff(order_status = 'delivered', discount_amount, 0) as discount_cost,
        delivery_pay + iff(is_peak_hour, peak_bonus_per_order, 0) as courier_cost,
        -- CHANGED: normal transit time, to compare each order with
        avg(transit_minutes) over () as avg_transit_minutes,
        -- CHANGED: late limit is now 60 minutes, was 45
        total_minutes > {{ var('late_after_minutes', 60) }} as is_late
    from joined
)

-- Step 5: profit per order, and why it was late
select
    *,
    iff(
        order_status in ('delivered', 'cancelled'),
        commission_revenue + delivery_revenue - discount_cost - courier_cost - approved_refund_amount,
        null
    ) as contribution_margin,
    -- CHANGED: blame the stage that ran furthest over its normal time
    case
        when not is_late or is_late is null then null
        when prep_minutes - avg_prep_time_mins >= transit_minutes - avg_transit_minutes then 'restaurant_prep'
        else 'courier_transit'
    end as delay_reason
from costed
