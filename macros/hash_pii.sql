{#
  One-way hash of a PII column, so analysts can match or count people without seeing the value.
  A plain hash of a phone number is easy to reverse by trying every number, so a secret salt is added.
  The salt has no default: if PII_HASH_SALT is not set, dbt stops with an error.
#}
{% macro hash_pii(column) -%}
    sha256('{{ env_var("PII_HASH_SALT") }}' || lower(trim({{ column }})))
{%- endmacro %}
