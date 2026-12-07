-- Card: Stars given
-- Visualization: Number
-- Filter: year
select star_events
from `gh-pulse-510620.reporting.rpt_yearly_overview`
where year = {{year}}
