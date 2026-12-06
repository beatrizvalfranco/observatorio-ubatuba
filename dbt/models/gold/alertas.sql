-- Todos os alertas, de todas as regras, num formato só. Um alerta é uma hipótese a investigar,
-- nunca a prova de uma irregularidade.
{% set regras = [
    'alerta_fracionamento',
    'alerta_dispensa_no_limite',
    'alerta_contratacao_direta_recorrente',
    'alerta_concentracao_fornecedor',
    'alerta_crescimento_atipico',
    'alerta_fornecedor_salto',
    'alerta_devolucao_convenio',
    'alerta_carona_outro_municipio',
] %}

with todos as (
    {% for regra in regras %}
    select
        regra, gravidade, ano, orgao,
        id_fornecedor::varchar as id_fornecedor, fornecedor::varchar as fornecedor,
        valor::decimal(18, 2) as valor, chave::varchar as chave,
        explicacao, empenhos::varchar as empenhos
    from {{ ref(regra) }}
    {% if not loop.last %}union all{% endif %}
    {% endfor %}
)

select
    md5(concat_ws('|', regra, ano, orgao, id_fornecedor, chave)) as alerta_id,
    *
from todos
