-- Card: Total events
-- Visualization: Number
-- Filter: year (Number variable, connected to the dashboard's Year filter)
select events
from `gh-pulse-510620.reporting.rpt_yearly_overview`
where year = {{year}}
