-- Microempreendedor individual (MEI) que recebe do município, num ano, mais que o faturamento
-- máximo permitido ao MEI (R$ 81 mil por ano, LC 123/2006, art. 18-A). Só contam os empenhos
-- emitidos enquanto a empresa era MEI. A Receita publica só o período de MEI mais recente.
{% set limite_mei = 81000 %}
with agrupado as (
    select
        e.ano, e.id_fornecedor,
        arg_max(e.fornecedor, e.data_empenho) as fornecedor,
        arg_max(e.orgao, e.valor_empenhado_liquido) as orgao,
        count(*) as n,
        sum(e.valor_empenhado_liquido) as valor,
        string_agg(e.empenho, ', ' order by e.data_empenho) as empenhos
    from {{ ref('empenhos') }} e
    join {{ ref('fornecedores_cnpj') }} f on f.cnpj = e.id_fornecedor
    where {{ elegivel_alerta() }}
      and f.data_opcao_mei is not null
      and e.data_empenho >= f.data_opcao_mei
      and e.data_empenho < coalesce(f.data_exclusao_mei, date '9999-12-31')
    group by e.ano, e.id_fornecedor
)

select
    'mei_acima_limite' as regra,
    case when valor >= 2 * {{ limite_mei }} then 'media' else 'baixa' end as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor,
    id_fornecedor as chave,
    format(
        '{} era MEI e recebeu {} do município em {} ({} empenhos), acima do faturamento máximo '
        || 'de um MEI no ano inteiro (R$ 81.000,00).',
        fornecedor, {{ brl('valor') }}, ano, n
    ) as explicacao,
    empenhos
from agrupado
where valor > {{ limite_mei }}
