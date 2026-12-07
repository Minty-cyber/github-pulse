-- Card: Active contributors (not bots, not suspected automation)
-- Visualization: Number
-- Filter: year
select active_human_actors
from `gh-pulse-510620.reporting.rpt_yearly_overview`
where year = {{year}}
