with date_spine as (
    select cast(date_day as date) as date_day
    from (
        {{ dbt_utils.date_spine (
            datepart="day",
            start_date="cast('2020-01-01' as date)",
            end_date="cast('2025-01-01' as date)"
        )}}
    )
),

data_quality as (
    select 
        date        as date_day,
        issue_type,
        incident
    from {{ ref ('data_quality_dates') }}
)

select 
    d.date_day,
    extract(year from d.date_day)          as year,
    extract(quarter from d.date_day)       as quarter,
    extract(month from d.date_day)         as month,
    extract(dayofweek from d.date_day)     as day_of_week,
    extract(dayofweek from d.date_day) in (1, 7)    as is_weekend,
    q.date_day is not null                          as is_outage_day,
    q.issue_type,
    q.incident
from date_spine d
left join data_quality q
    on d.date_day = q.date_day
