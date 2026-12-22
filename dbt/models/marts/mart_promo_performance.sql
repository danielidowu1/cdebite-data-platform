-- One row per promo code: cost, margin and whether customers came back
with orders as (
    select
        *,
        lead(order_id) over (partition by user_id order by placed_at, order_id) is not null as customer_ordered_again
    from {{ ref('fct_orders') }}
)

select
    coalesce(promo_code, 'NO_PROMO') as promo_code,
    count(*) as orders,
    count(distinct user_id) as customers,
    sum(discount_cost) as total_discount,
    round(avg(contribution_margin), 2) as avg_margin_per_order,
    round(avg(iff(customer_ordered_again, 1, 0)) * 100, 1) as pct_followed_by_another_order
from orders
group by 1
