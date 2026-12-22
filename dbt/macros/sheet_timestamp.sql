{% macro sheet_timestamp(column) %}
    to_timestamp_ntz(regexp_replace(trim({{ column }}), ' (\\d):', ' 0\\1:'))
{% endmacro %}
