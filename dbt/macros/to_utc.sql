{% macro to_utc(column) %}
    convert_timezone('UTC', to_timestamp_tz({{ column }}))::timestamp_ntz
{% endmacro %}
