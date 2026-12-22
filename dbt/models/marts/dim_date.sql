with days as (
    select dateadd(day, row_number() over (order by null) - 1, '2026-01-01'::date) as date_day
    from table(generator(rowcount => 730))
)

select
    date_day,
    year(date_day) as year,
    month(date_day) as month,
    dayname(date_day) as day_name,
    dayofweekiso(date_day) >= 6 as is_weekend
from days
