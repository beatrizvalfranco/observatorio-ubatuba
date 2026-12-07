-- Regras da política de privacidade (docs/privacidade.md) aplicadas na gold.

-- Nome de empresa sem o CPF do dono. MEI e empresário individual têm o nome da pessoa e o CPF
-- na razão social ("46 286 700 MATHEUS DA SILVA 39976492863"); ficam só o nome. O prefixo do
-- início é o CNPJ básico do MEI, que já está em id_fornecedor.
{% macro nome_sem_cpf(col) -%}
    trim(regexp_replace(
        regexp_replace({{ col }}, '^\d{2}[ .]?\d{3}[ .]?\d{3}\s+', ''),
        '[\s-]*(\d{3}\.?\d{3}\.?\d{3}-?\d{2}|\d{3} \d{3} \d{3} \d{2})\s*$', ''
    ))
{%- endmacro %}

-- Texto com CPFs mascarados como no Portal da Transparência federal: ***.456.789-**.
{% macro mascara_cpf(col) -%}
    regexp_replace(
        regexp_replace(
            {{ col }},
            '(\d{3})[. ](\d{3})[. ](\d{3})[- ](\d{2})', '***.\2.\3-**', 'g'
        ),
        '(^|\D)\d{3}(\d{3})(\d{3})\d{2}(\D|$)', '\1***.\2.\3-**\4', 'g'
    )
{%- endmacro %}
