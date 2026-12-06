-- Datas da Receita vêm como AAAAMMDD; "00000000" ou vazio quer dizer sem data.
{% macro receita_data(col) -%}
    try_strptime(nullif(nullif({{ col }}, ''), '00000000'), '%Y%m%d')::date
{%- endmacro %}

-- Texto só com letras e números, sem acento e em maiúsculas, para comparar descrições que
-- variam em espaço, hífen ou acento entre fontes.
{% macro texto_normalizado(col) -%}
    regexp_replace(upper(strip_accents({{ col }})), '[^A-Z0-9]', '', 'g')
{%- endmacro %}
