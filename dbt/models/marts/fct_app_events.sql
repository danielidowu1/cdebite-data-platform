-- Incremental: each run only processes recently arrived events
{{ config(materialized='incremental', unique_key='event_id') }}

select * from {{ ref('stg_app_events') }}
{% if is_incremental() %}
where ingested_at >= (select dateadd(day, -2, max(ingested_at)) from {{ this }})
{% endif %}
