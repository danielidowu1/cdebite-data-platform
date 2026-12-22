{% macro keep_latest(key) %}
    qualify row_number() over (partition by {{ key }} order by _loaded_at desc) = 1
{% endmacro %}
