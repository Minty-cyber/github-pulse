{{ config(
    materialized='table',
    partition_by={'field': 'event_date', 'data_type': 'date', 'granularity': 'day'},
    cluster_by=['repo_id', 'event_type']
) }}

select
    event_date,
    repo_id,
    event_type,
    is_bot,
    event_count
from {{ ref('stg_github__repo_activity') }}