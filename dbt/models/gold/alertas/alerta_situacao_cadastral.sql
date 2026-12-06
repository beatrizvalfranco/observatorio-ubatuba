-- Empenho emitido depois de a empresa ficar suspensa, inapta, baixada ou nula na Receita.
-- A Receita só publica a situação atual, então a regra pega empenhos posteriores à data dessa
-- situação; uma empresa baixada em 2025 não aparece em empenhos de 2023.
with fornecedores as (
    select *
    from {{ ref('fornecedores_cnpj') }}
    where situacao_cadastral in ('suspensa', 'inapta', 'baixada', 'nula')
),

agrupado as (
    select
        e.ano, e.orgao, e.id_fornecedor,
        arg_max(e.fornecedor, e.data_empenho) as fornecedor,
        any_value(f.situacao_cadastral) as situacao,
        any_value(f.data_situacao_cadastral) as data_situacao,
        any_value(f.motivo_situacao) as motivo,
        count(*) as n,
        sum(e.valor_empenhado_liquido) as valor,
        string_agg(e.empenho, ', ' order by e.data_empenho) as empenhos
    from {{ ref('empenhos') }} e
    join fornecedores f on f.cnpj = e.id_fornecedor
    where {{ elegivel_alerta() }}
      and e.data_empenho > f.data_situacao_cadastral
    group by e.ano, e.orgao, e.id_fornecedor
)

select
    'situacao_cadastral' as regra,
    case when valor >= 50000 then 'alta' else 'media' end as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor,
    orgao as chave,
    format(
        '{} está {} na Receita desde {}{}, mas recebeu {} empenhos depois disso, somando {}.',
        fornecedor, situacao, strftime(data_situacao, '%d/%m/%Y'),
        case when motivo is not null and motivo <> 'SEM MOTIVO' then ' (' || lower(motivo) || ')'
             else '' end,
        n, {{ brl('valor') }}
    ) as explicacao,
    empenhos
from agrupado
