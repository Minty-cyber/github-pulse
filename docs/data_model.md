# Data Model

How the Year-in-Review dashboard's questions map onto the mart layer: the grain of each fact, the conformed dimensions, and the decisions behind them.

![Mart ERD](images/mart-erd.png)

The diagram is generated from [`erd.dbml`](erd.dbml). Findings about the source data that shaped these choices are in [`raw-data-eda.md`](raw-data-eda.md).

## 1. Business questions

The dashboard lets a viewer pick a year and see:

| Question | Answered by |
|---|---|
| Which repositories broke out this year? | `fct_daily_repo_events` joined to `dim_repos` |
| Who are the top contributors? | `fct_daily_actor_events` joined to `dim_actors` and `dim_event_types` |
| What were the biggest star moments? | `fct_daily_repo_events` filtered to `WatchEvent` |
| How does bot activity compare with human activity? | `is_bot` on `fct_daily_repo_events`; `is_bot` and `is_suspected_automation` on `dim_actors`; `is_automated` on `dim_repos` |
| What happened month by month? | any fact joined to `dim_dates` |

Every question needs a count of events per day, grouped by something (repository, actor or event type). That is why the model is two daily fact tables of event counts, not one table of individual events.

## 2. Layers

```
raw (BigQuery)              staging (views)               intermediate (tables)           marts (tables)
daily_repo_activity    ->   stg_github__repo_activity ->   int_repo_latest_name      ->    dim_repos
                                                           int_repo_activity_profile  ->    dim_repos
                                                                                           fct_daily_repo_events
daily_actor_activity   ->   stg_github__actor_activity ->   int_actor_first_last_seen ->    dim_actors
                                                                                           fct_daily_actor_events
daily_event_counts     ->   stg_github__event_counts
daily_stars            ->   stg_github__stars

seeds: event_types -> dim_event_types
       known_bots  -> int_actor_first_last_seen
       data_quality_dates -> dim_dates
```

- **Staging** renames, lowercases logins, derives `is_bot` and deduplicates. Views, so they cost nothing to store.
- **Intermediate** does the heavy per-entity work (latest repo name, first and last activity, automation flags) once, as tables.
- **Marts** expose the star schema. Dashboards read these, never staging.

`stg_github__event_counts` and `stg_github__stars` are not used by any mart yet. Daily star counts come from `WatchEvent` rows in `fct_daily_repo_events`; individual star timestamps are not modelled.

## 3. Facts

### `fct_daily_repo_events`

**Grain:** one row per `event_date`, `repo_id`, `event_type` and `is_bot`.
**Measure:** `event_count`.
**Source:** `stg_github__repo_activity`, which already has this grain, so no aggregation happens in the mart.

### `fct_daily_actor_events`

**Grain:** one row per `event_date`, `actor_login` and `event_type`.
**Measure:** `event_count`.
**Source:** `stg_github__actor_activity`, which lowercases logins and sums the rows that collide afterwards.

Both facts are tables, partitioned by `event_date` and clustered on their entity key and `event_type`, mirroring the raw tables. A dashboard query for one year scans one year.

## 4. Dimensions

| Dimension | Key | Source | Notes |
|---|---|---|---|
| `dim_dates` | `date_day` | date spine, 2020-01-01 to 2024-12-31 | 1,827 rows. Carries `is_outage_day`, `issue_type` and `incident` from the `data_quality_dates` seed |
| `dim_repos` | `repo_id` | `int_repo_latest_name` + `int_repo_activity_profile` | Latest name only. Adds `name_change_count` and `is_automated` |
| `dim_actors` | `actor_login` | `int_actor_first_last_seen` | Lowercased. Adds `is_bot`, `is_suspected_automation` and an activity summary |
| `dim_event_types` | `event_type` | `event_types` seed | 15 types. `event_category`, `is_contribution`, `recorded_from` |

## 5. Design decisions

**Keys.**
- Repositories are keyed on `repo_id`, never on name. Owners rename and transfer repositories, and deleted names get reused by new repositories with different IDs.
- Actors are keyed on the lowercased login. GitHub logins are case-insensitive, and the same account appears under several capitalisations in the source. The data only holds the login at the time of the event, so a renamed account looks like a new actor.

**Dimension history.** `dim_repos` keeps only the latest name (type 1). `name_change_count` records that renames happened without keeping every name. No analysis in scope needs historical names.

**Names live in the dimension.** The repo fact carries `repo_id`, not `repo_full_name`, so a rename never leaves stale text across billions of fact rows.

**`is_bot` placement.** In the repo fact, `is_bot` is part of the grain (the source table splits counts by it). In the actor fact it depends only on the login, so it lives on `dim_actors`. Bot-versus-human splits on actor data join through that dimension.

**Automation is flagged, not removed.** A `[bot]` suffix misses a lot of automation. `dim_actors.is_suspected_automation` flags actors whose busiest day reached a threshold, and `dim_repos.is_automated` flags repositories with heavy single-purpose or bot-dominated months. Both thresholds are variables in `dbt_project.yml`. Nothing is deleted, so a dashboard can include or exclude automation.

**Outages are flagged, not removed.** The source has 8 missing days and 28 partial days, including a 24-day outage from 6 to 29 October 2021. Those days stay in the facts. Queries join `dim_dates` and use `is_outage_day`, so an outage is shown as a data problem and is not read as a drop in real activity.

**Full tables, not incremental.** The data is a one-time batch for 2020 to 2024, so there are no new days to add.

## 6. Data caveats

| Caveat | Effect | Handling |
|---|---|---|
| Source outages | Days with missing or low volume | `dim_dates.is_outage_day` |
| `PullRequestReviewEvent` starts 2020-08-18 | A jump in review activity that is not real | `dim_event_types.recorded_from` |
| Star bursts from scripted accounts | Inflated `WatchEvent` counts on some repositories | `dim_repos.is_automated`; see section 5 of the EDA |
| Repositories updated by scripts under personal accounts | Automated activity with no `[bot]` events | `is_suspected_automation` and `is_automated` |
| Duplicate source events | Small inflation in the aggregate tables | measured in the EDA; stars are deduplicated in staging |

## 7. Tests

- **Grain.** `unique_combination_of_columns` on each fact's grain.
- **Referential integrity.** `relationships` tests from every fact key to its dimension: dates, repos, actors and event types.
- **Keys and flags.** `unique` and `not_null` on dimension keys; `not_null` on flags and measures; `event_count` and `active_days` must be at least 1.

The grain and `relationships` tests scan the full fact in prod, so run them deliberately and dry-run first.

## 8. Example queries

Dataset names are `core` in prod and `dbt_dev_core` in dev. Filter on `f.event_date` directly so BigQuery prunes partitions.

Top repositories of 2023, excluding automation:

```sql
select r.repo_full_name, sum(f.event_count) as events
from core.fct_daily_repo_events f
join core.dim_repos r using (repo_id)
where f.event_date between '2023-01-01' and '2023-12-31'
  and not f.is_bot
  and not r.is_automated
group by 1
order by events desc
limit 10;
```

Biggest star days of 2023:

```sql
select f.event_date, r.repo_full_name, f.event_count as stars
from core.fct_daily_repo_events f
join core.dim_repos r using (repo_id)
where f.event_type = 'WatchEvent'
  and f.event_date between '2023-01-01' and '2023-12-31'
  and not r.is_automated
order by stars desc
limit 10;
```

Bot share of events by month, leaving out outage days:

```sql
select
    d.year,
    d.month,
    safe_divide(sum(if(f.is_bot, f.event_count, 0)), sum(f.event_count)) as bot_share
from core.fct_daily_repo_events f
join core.dim_dates d on f.event_date = d.date_day
where not d.is_outage_day
group by 1, 2
order by 1, 2;
```

## 9. Not yet built

The `reporting` layer (`src/models/marts/reporting/`) is empty. It will hold pre-joined, pre-aggregated tables for each dashboard panel, so Metabase does not query the facts directly.
