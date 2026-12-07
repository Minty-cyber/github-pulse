-- Card: Active repositories (not automated)
-- Visualization: Number
-- Filter: year
select active_human_repos
from `gh-pulse-510620.reporting.rpt_yearly_overview`
where year = {{year}}
