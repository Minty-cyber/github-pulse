select
    actor_login,
    is_bot,
    is_suspected_automation,
    first_activity_date,
    latest_activity_date,
    active_days,
    total_events,
    max_daily_events
from {{ ref('int_actor_first_last_seen') }}