-- Card: Growth vs prior year
-- Visualization: Number (format as a percentage). Empty for 2020, the first year.
-- Filter: year
select events_growth_vs_prior_year
from `gh-pulse-510620.reporting.rpt_yearly_overview`
where year = {{year}}
