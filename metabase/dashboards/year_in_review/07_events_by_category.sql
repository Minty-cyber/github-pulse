-- Card: Events by category
-- Visualization: Bar chart. X = event_category, Y = events.
-- Filter: year
select
    event_category,
    sum(events) as events
from `gh-pulse-510620.reporting.rpt_monthly_activity`
where year = {{year}}
group by 1
order by events desc
