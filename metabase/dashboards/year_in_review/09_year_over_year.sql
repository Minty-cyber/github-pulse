-- Card: Year over year
-- Visualization: Line chart. X = year, Y = events.
-- Filter: none. Shows all years regardless of the dashboard's Year filter.
select
    year,
    events,
    events_growth_vs_prior_year
from `gh-pulse-510620.reporting.rpt_yearly_overview`
order by year
