select 
    event_type,
    event_label,
    event_category,
    is_contribution,
    recorded_from,
    description
from {{ ref('event_types') }}