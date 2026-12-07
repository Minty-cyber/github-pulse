{{ config(
    materialized='table',
    partition_by={'field': 'event_date', 'data_type': 'date', 'granularity': 'day'},
    cluster_by=['actor_login', 'event_type']
) }}

select
    event_date,
    actor_login,
    event_type,
    event_count
from {{ ref('stg_github__actor_activity') }}