-- Card: Activity by month
-- Visualization: Area chart, stacked. X = month_start, Y = events, series = activity_type.
-- Filter: year
select
    month_start,
    activity_type,
    sum(events) as events
from `gh-pulse-510620.reporting.rpt_monthly_activity`
where year = {{year}}
group by 1, 2
order by 1
