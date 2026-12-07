with repo_events as (

    select
        date_trunc(f.event_date, month)     as month_start,
        t.event_category,
        case
            when f.is_bot then 'bot'
            when r.is_automated then 'automated'
            else 'human'
        end                                 as activity_type,
        sum(f.event_count)                  as events
    from {{ ref('fct_daily_repo_events') }} f
    join {{ ref('dim_event_types') }} t
        on f.event_type = t.event_type
    join {{ ref('dim_repos') }} r
        on f.repo_id = r.repo_id
    group by 1, 2, 3

),

months as (

    select
        date_trunc(date_day, month)         as month_start,
        countif(is_outage_day)              as outage_days,
        count(*)                            as days_in_month
    from {{ ref('dim_dates') }}
    group by 1

)

select
    m.month_start,
    extract(year from m.month_start)        as year,
    extract(month from m.month_start)       as month,
    e.event_category,
    e.activity_type,
    e.events,
    m.outage_days,
    m.days_in_month
from repo_events e
join months m
    on e.month_start = m.month_start