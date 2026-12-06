-- Datas da Receita vêm como AAAAMMDD; "00000000" ou vazio quer dizer sem data.
{% macro receita_data(col) -%}
    try_strptime(nullif(nullif({{ col }}, ''), '00000000'), '%Y%m%d')::date
{%- endmacro %}
