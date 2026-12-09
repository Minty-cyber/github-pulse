PROJECT  := gh-pulse-510620
DBT      ?= dbt
DBT_DIR  := src
BQ       := bq query --use_legacy_sql=false --project_id=$(PROJECT)

# Table sizes from each dataset's __TABLES__ metadata (no INFORMATION_SCHEMA setup needed).
# Recursive (=) so the dataset list is only fetched when a storage target runs.
DATASETS = $(shell bq ls --project_id=$(PROJECT) | awk 'NR>2 {print $$1}')
SIZES    = $(foreach d,$(DATASETS),select "$(d)" as dataset, table_id, size_bytes from `$(PROJECT).$(d).__TABLES__` union all) select "none" as dataset, "none" as table_id, 0 as size_bytes

PROD     := --target prod

.DEFAULT_GOAL := help
.PHONY: help deps seed build test dim-dates dim-event-types check-dim-event-types dim-repos check-dim-repos dim-actors check-dim-actors fct-repo-events check-fct-repo-events fct-actor-events check-fct-actor-events rpt-monthly-activity check-rpt-monthly-activity rpt-yearly-overview check-rpt-yearly-overview rpt-actor-summary check-rpt-actor-summary prod-dataset prod-seed prod-staging prod-dry-run prod-run prod-intermediate prod-dims prod-facts prod-reporting prod-test-dims prod-test-reporting prod-test-facts check-dim-dates dry-run-dim-dates datasets free-tier quota-today top-queries storage-total storage-by-dataset storage-top-tables

help: ## Show this list
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "} {printf "  %-22s %s\n", $$1, $$2}'

## dbt ---------------------------------------------------------------

deps: ## Install dbt packages (dbt_utils)
	cd $(DBT_DIR) && $(DBT) deps

seed: ## Load the seeds into BigQuery
	cd $(DBT_DIR) && $(DBT) seed

build: ## Build and test everything
	cd $(DBT_DIR) && $(DBT) build

test: ## Run all tests
	cd $(DBT_DIR) && $(DBT) test

dim-dates: ## Build and test dim_dates
	cd $(DBT_DIR) && $(DBT) build --select dim_dates

## BigQuery checks ---------------------------------------------------

fct-repo-events: ## Build and test fct_daily_repo_events
	cd $(DBT_DIR) && $(DBT) build --select fct_daily_repo_events

check-fct-repo-events: ## Dev fact: expect 31 days (2024-12-01 to 2024-12-31)
	$(BQ) 'select count(*) as row_count, count(distinct event_date) as days, min(event_date) as first_day, max(event_date) as last_day, sum(event_count) as events from `$(PROJECT).dbt_dev_core.fct_daily_repo_events`'

fct-actor-events: ## Build and test fct_daily_actor_events
	cd $(DBT_DIR) && $(DBT) build --select fct_daily_actor_events

check-fct-actor-events: ## Dev fact: expect 31 days (2024-12-01 to 2024-12-31)
	$(BQ) 'select count(*) as row_count, count(distinct event_date) as days, count(distinct actor_login) as actors, min(event_date) as first_day, max(event_date) as last_day, sum(event_count) as events from `$(PROJECT).dbt_dev_core.fct_daily_actor_events`'

rpt-monthly-activity: ## Build and test rpt_monthly_activity
	cd $(DBT_DIR) && $(DBT) build --select rpt_monthly_activity

check-rpt-monthly-activity: ## Dev: one month (2024-12-01), three activity types
	$(BQ) 'select activity_type, count(*) as row_count, sum(events) as events, min(month_start) as first_month, max(month_start) as last_month from `$(PROJECT).dbt_dev_reporting.rpt_monthly_activity` group by 1 order by 1'

rpt-yearly-overview: ## Build and test rpt_yearly_overview
	cd $(DBT_DIR) && $(DBT) build --select rpt_yearly_overview

check-rpt-yearly-overview: ## Dev: one row (2024), shares add up to 1
	$(BQ) 'select year, events, round(bot_share, 3) as bot_share, round(automated_share, 3) as automated_share, round(human_share, 3) as human_share, active_repos, active_human_repos, active_actors, active_human_actors, star_events, outage_days from `$(PROJECT).dbt_dev_reporting.rpt_yearly_overview` order by year'

rpt-actor-summary: ## Build and test rpt_actor_summary
	cd $(DBT_DIR) && $(DBT) build --select rpt_actor_summary

check-rpt-actor-summary: ## Dev: actors by type and first-seen year
	$(BQ) 'select actor_type, first_year, actors, total_events, one_day_actors, regular_actors from `$(PROJECT).dbt_dev_reporting.rpt_actor_summary` order by 1, 2'

dim-actors: ## Build and test dim_actors
	cd $(DBT_DIR) && $(DBT) build --select dim_actors

check-dim-actors: ## dim_actors should have the same actor count as int_actor_first_last_seen
	$(BQ) 'select count(*) as actors, (select count(*) from `$(PROJECT).dbt_dev_intermediate.int_actor_first_last_seen`) as intermediate_actors, countif(is_bot) as bots, countif(is_suspected_automation) as suspected_automation from `$(PROJECT).dbt_dev_core.dim_actors`'

dim-repos: ## Build and test dim_repos
	cd $(DBT_DIR) && $(DBT) build --select dim_repos

check-dim-repos: ## dim_repos should have the same repo count as int_repo_latest_name
	$(BQ) 'select count(*) as repos, (select count(*) from `$(PROJECT).dbt_dev_intermediate.int_repo_latest_name`) as intermediate_repos, countif(is_automated) as automated_repos, max(name_change_count) as max_renames from `$(PROJECT).dbt_dev_core.dim_repos`'

dim-event-types: ## Build and test dim_event_types
	cd $(DBT_DIR) && $(DBT) build --select dim_event_types

check-dim-event-types: ## Expect 15 event types
	$(BQ) 'select count(*) as event_types, countif(is_contribution) as contribution_types from `$(PROJECT).dbt_dev_core.dim_event_types`'

check-dim-dates: ## Expect 1827 days and 36 outage days
	$(BQ) 'select count(*) as days, countif(is_outage_day) as outage_days from `$(PROJECT).dbt_dev_core.dim_dates`'

dry-run-dim-dates: ## Show how many bytes the dim_dates check would scan
	$(BQ) --dry_run 'select count(*) as days, countif(is_outage_day) as outage_days from `$(PROJECT).dbt_dev_core.dim_dates`'

datasets: ## List the datasets in the project
	bq ls --project_id=$(PROJECT)

## Prod (the first run scans the full raw tables; follow the order and check `make free-tier` between steps)

prod-dataset: ## 1. Create the prod base dataset (analytics) if missing
	bq show $(PROJECT):analytics >/dev/null 2>&1 || bq mk --dataset --location=US $(PROJECT):analytics

prod-seed: ## 2. Load the seeds into prod (tiny)
	cd $(DBT_DIR) && $(DBT) seed $(PROD)

prod-staging: ## 3. Create the staging views in prod (views, no data scanned)
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select staging

prod-dry-run: ## Bytes a model would scan in prod: make prod-dry-run MODEL=int_repo_latest_name
	cd $(DBT_DIR) && $(DBT) compile $(PROD) --select $(MODEL)
	$(BQ) --dry_run < $$(find $(DBT_DIR)/target/compiled -name '$(MODEL).sql' | head -1)

prod-run: ## Build one model in prod: make prod-run MODEL=int_repo_latest_name
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select $(MODEL)

prod-intermediate: ## 4. Build the intermediate tables (scans raw)
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select intermediate

prod-dims: ## 5. Build the four dimensions
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select dim_dates dim_event_types dim_repos dim_actors

prod-facts: ## 6. Build both facts (scans raw again; dry-run first)
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select fct_daily_repo_events fct_daily_actor_events

prod-reporting: ## 7. Build the reporting tables (reads the facts)
	cd $(DBT_DIR) && $(DBT) run $(PROD) --select rpt_monthly_activity rpt_yearly_overview

prod-test-dims: ## Tests on the dimensions (cheap)
	cd $(DBT_DIR) && $(DBT) test $(PROD) --indirect-selection cautious --select dim_dates dim_event_types dim_repos dim_actors

prod-test-reporting: ## Tests on the reporting tables (cheap)
	cd $(DBT_DIR) && $(DBT) test $(PROD) --select rpt_monthly_activity rpt_yearly_overview

prod-test-facts: ## Tests on the facts: scans them in full, so run once and deliberately
	cd $(DBT_DIR) && $(DBT) test $(PROD) --select fct_daily_repo_events fct_daily_actor_events

## Query usage -------------------------------------------------------

quota-today: ## GB billed since midnight Pacific (when daily quotas reset)
	$(BQ) 'select count(*) as queries, round(sum(total_bytes_billed) / pow(1024, 3), 2) as gb_billed_today from `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT where creation_time >= timestamp_trunc(current_timestamp(), day, "America/Los_Angeles") and job_type = "QUERY" and state = "DONE" and (statement_type != "SCRIPT" or statement_type is null)'

top-queries: ## 10 most expensive queries this month
	$(BQ) 'select creation_time, round(total_bytes_billed / pow(1024, 3), 2) as gb_billed, substr(query, 1, 90) as query_start from `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT where creation_time >= timestamp_trunc(current_timestamp(), month) and job_type = "QUERY" and state = "DONE" and (statement_type != "SCRIPT" or statement_type is null) order by total_bytes_billed desc limit 10'

## Storage

storage-total: ## Total stored GB against the 10 GiB free tier
	$(BQ) 'select round(sum(size_bytes) / pow(1024, 3), 2) as gb_stored, round(10 - sum(size_bytes) / pow(1024, 3), 2) as gb_free_remaining from ($(SIZES))'

storage-by-dataset: ## Stored GB per dataset
	$(BQ) 'select dataset, round(sum(size_bytes) / pow(1024, 3), 2) as gb from ($(SIZES)) group by 1 order by gb desc'

storage-top-tables: ## 10 largest tables
	$(BQ) 'select dataset, table_id, round(size_bytes / pow(1024, 3), 2) as gb from ($(SIZES)) order by size_bytes desc limit 10'

free-tier: ## GB billed this month against the 1 TiB free tier
	$(BQ) 'select round(sum(total_bytes_billed) / pow(1024, 3), 2) as gb_billed_this_month, round(1024 - sum(total_bytes_billed) / pow(1024, 3), 2) as gb_free_remaining from `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT where creation_time >= timestamp_trunc(current_timestamp(), month) and job_type = "QUERY" and state = "DONE" and (statement_type != "SCRIPT" or statement_type is null)'
