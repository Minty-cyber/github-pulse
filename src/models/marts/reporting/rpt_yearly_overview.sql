with activity as (

    select
        year,
        sum(events)                                         as events,
        sum(if(activity_type = 'bot', events, 0))           as bot_events,
        sum(if(activity_type = 'automated', events, 0))     as automated_events,
        sum(if(activity_type = 'human', events, 0))         as human_events
    from {{ ref('rpt_monthly_activity') }}
    group by year

),

repos as (

    select
        extract(year from f.event_date)                                     as year,
        count(distinct f.repo_id)                                           as active_repos,
        count(distinct if(not r.is_automated, f.repo_id, null))             as active_human_repos,
        sum(if(f.event_type = 'WatchEvent', f.event_count, 0))              as star_events
    from {{ ref('fct_daily_repo_events') }} f
    join {{ ref('dim_repos') }} r
        on f.repo_id = r.repo_id
    group by 1

),

actors as (

    select
        extract(year from f.event_date)                                                 as year,
        count(distinct f.actor_login)                                                   as active_actors,
        count(distinct if(not a.is_bot and not a.is_suspected_automation,
                          f.actor_login, null))                                         as active_human_actors
    from {{ ref('fct_daily_actor_events') }} f
    join {{ ref('dim_actors') }} a
        on f.actor_login = a.actor_login
    group by 1

),

calendar as (

    select
        year,
        count(*)                as days_in_year,
        countif(is_outage_day)  as outage_days
    from {{ ref('dim_dates') }}
    group by year

)

select
    a.year,
    a.events,
    a.bot_events,
    a.automated_events,
    a.human_events,
    safe_divide(a.bot_events, a.events)         as bot_share,
    safe_divide(a.automated_events, a.events)   as automated_share,
    safe_divide(a.human_events, a.events)       as human_share,
    r.active_repos,
    r.active_human_repos,
    ac.active_actors,
    ac.active_human_actors,
    r.star_events,
    c.days_in_year,
    c.outage_days,
    safe_divide(
        a.events - lag(a.events) over (order by a.year),
        lag(a.events) over (order by a.year)
    )                                           as events_growth_vs_prior_year
from activity a
join repos r
    on a.year = r.year
join actors ac
    on a.year = ac.year
join calendar c
    on a.year = c.year