-- Fornecedor contratado sem licitação (dispensa ou inexigibilidade) pelo mesmo órgão em pelo
-- menos 3 anos diferentes, somando R$ 500 mil ou mais. Contratação direta deveria ser exceção;
-- uma necessidade que se repete todo ano deveria ser licitada.
with diretas as (
    select *
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
      and modalidade in ('DISPENSA DE LICITAÇÃO', 'INEXIGÍVEL')
),

fornecedores as (
    select
        orgao, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        max(ano) as ano,
        count(distinct ano) as anos,
        string_agg(distinct ano::varchar, ', ' order by ano::varchar) as lista_anos,
        count(*) as n,
        sum(valor_empenhado_liquido) as total,
        string_agg(empenho, ', ' order by data_empenho) as empenhos
    from diretas
    group by orgao, id_fornecedor
    having count(distinct ano) >= 3 and sum(valor_empenhado_liquido) >= 500000
)

select
    'contratacao_direta_recorrente' as regra,
    'media' as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    total as valor,
    orgao as chave,
    format(
        '{} recebeu {} sem licitação (dispensa ou inexigibilidade) em {} empenhos, em {} anos '
        || 'diferentes ({}).',
        fornecedor, {{ brl('total') }}, n, anos, lista_anos
    ) as explicacao,
    empenhos
from fornecedores
