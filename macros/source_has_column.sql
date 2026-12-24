{# True when the raw table already has this column. Used for columns the source team adds later. #}
{% macro source_has_column(relation, column_name) %}
    {% if not execute %}{{ return(false) }}{% endif %}
    {% set names = adapter.get_columns_in_relation(relation) | map(attribute='name') | map('lower') | list %}
    {{ return(column_name in names) }}
{% endmacro %}
