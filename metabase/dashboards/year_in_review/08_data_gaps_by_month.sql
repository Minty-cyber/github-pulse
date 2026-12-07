-- Card: Months with missing or partial source data
-- Visualization: Table. Empty for years with no outages.
-- Filter: year
-- outage_days repeats on every row of a month, so group by to count each month once.
select
    month_start,
    outage_days
from `gh-pulse-510620.reporting.rpt_monthly_activity`
where year = {{year}}
  and outage_days > 0
group by 1, 2
order by 1
