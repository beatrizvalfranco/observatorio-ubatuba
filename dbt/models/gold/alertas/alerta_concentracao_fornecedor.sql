-- Um fornecedor com 60% ou mais do gasto de um tipo de despesa no órgão, num ano em que esse
-- gasto passou de R$ 1 milhão e houve pelo menos 3 fornecedores. Não é irregular por si só
-- (pode haver um contrato grande licitado), mas mostra onde há dependência de uma só empresa.
with por_fornecedor as (
    select
        ano, orgao, elemento_codigo, elemento, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        sum(valor_empenhado_liquido) as valor,
        count(*) filter (where modalidade in ('DISPENSA DE LICITAÇÃO', 'INEXIGÍVEL')) as n_diretas
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
    group by ano, orgao, elemento_codigo, elemento, id_fornecedor
),

com_total as (
    select
        *,
        sum(valor) over (partition by ano, orgao, elemento_codigo) as total,
        count(*) over (partition by ano, orgao, elemento_codigo) as n_fornecedores
    from por_fornecedor
)

select
    'concentracao_fornecedor' as regra,
    'baixa' as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor,
    elemento_codigo as chave,
    format(
        '{} ficou com {}% do gasto com {} de {} em {} ({} de {}, entre {} fornecedores).',
        fornecedor, round(100 * valor / total)::int, lower(elemento), orgao, ano,
        {{ brl('valor') }}, {{ brl('total') }}, n_fornecedores
    ) as explicacao,
    null as empenhos
from com_total
where total >= 1000000 and n_fornecedores >= 3 and valor / total >= 0.6
