with latest_name as (

    select
        repo_id,
        repo_full_name,
        repo_owner,
        repo_name,
        name_change_count,
        first_activity_date,
        latest_activity_date
    from {{ ref('int_repo_latest_name') }}

),

activity_profile as (

    select
        repo_id,
        is_automated,
        automated_months,
        max_monthly_events
    from {{ ref('int_repo_activity_profile') }}

)

select
    n.repo_id,
    n.repo_full_name,
    n.repo_owner,
    n.repo_name,
    n.name_change_count,
    n.first_activity_date,
    n.latest_activity_date,
    p.is_automated,
    p.automated_months,
    p.max_monthly_events
from latest_name n
left join activity_profile p
    on n.repo_id = p.repo_id