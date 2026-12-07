# Year-in-Review dashboard

The SQL behind each card of the Metabase dashboard. The dashboard itself lives in Metabase; these files are the version-controlled source of its queries, so a card can be rebuilt from scratch.

Every card reads from the `reporting` dataset only: `rpt_yearly_overview` or `rpt_monthly_activity`. Nothing reads the facts, so each query scans a few kilobytes.

## Cards

| File | Card | Visualization | Reads |
|---|---|---|---|
| `01_total_events.sql` | Total events | Number | `rpt_yearly_overview` |
| `02_events_growth.sql` | Growth vs prior year | Number (percentage) | `rpt_yearly_overview` |
| `03_active_human_repos.sql` | Active repositories (not automated) | Number | `rpt_yearly_overview` |
| `04_active_human_actors.sql` | Active contributors (not bots or automation) | Number | `rpt_yearly_overview` |
| `05_star_events.sql` | Stars given | Number | `rpt_yearly_overview` |
| `06_activity_by_month.sql` | Activity by month | Stacked area | `rpt_monthly_activity` |
| `07_events_by_category.sql` | Events by category | Bar | `rpt_monthly_activity` |
| `08_data_gaps_by_month.sql` | Months with missing or partial data | Table | `rpt_monthly_activity` |
| `09_year_over_year.sql` | Year over year | Line | `rpt_yearly_overview` |

## Setting it up

1. Run the prod build so the `reporting` dataset exists (`make prod-reporting`, after the earlier prod steps in the Makefile).
2. Connect Metabase to BigQuery with a read-only service account that can only read the `reporting` dataset.
3. For each file, create a **native SQL question** and paste the query.
4. In every query that uses `{{year}}`, set the variable type to **Number**.
5. Add the questions to a dashboard and add one **Year** filter, connected to the `year` variable on cards 01 to 08. Card 09 has no filter on purpose.

## Cost

A dashboard load runs nine small queries. Turn on result caching in Metabase (Admin settings, Performance) with a long lifetime. The source data is a one-time batch for 2020 to 2024 and never changes, so cached results never go stale.

## Reading the numbers

- **Outage days.** The source has 8 missing days and 28 partial days, including a 24-day outage from 6 to 29 October 2021. Card 08 lists the affected months. Totals for those months are lower than real activity.
- **Human versus automated.** "Active repositories" and "Active contributors" exclude flagged automation. Bot, automated and human events are split in card 06. See [`docs/data_model.md`](../../../docs/data_model.md) for how each flag is defined.
