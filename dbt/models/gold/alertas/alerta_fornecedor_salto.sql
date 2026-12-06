-- Fornecedor que recebe R$ 500 mil ou mais num ano depois de nunca ter recebido mais que 10%
-- disso em anos anteriores (incluindo fornecedores novos). Começa em 2022, porque 2021 é o
-- primeiro ano da base e todo fornecedor pareceria novo.
with por_ano as (
    select
        ano, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        arg_max(orgao, valor_empenhado_liquido) as orgao,
        sum(valor_empenhado_liquido) as valor,
        sum(valor_empenhado_liquido) filter (
            where modalidade in ('DISPENSA DE LICITAÇÃO', 'INEXIGÍVEL')
        ) as valor_direto,
        -- No ano corrente (API do TCE) a modalidade não é conhecida.
        count(modalidade) > 0 as tem_modalidade,
        string_agg(empenho, ', ' order by data_empenho) as empenhos
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
    group by ano, id_fornecedor
),

com_historico as (
    select
        *,
        coalesce(max(valor) over (
            partition by id_fornecedor order by ano
            rows between unbounded preceding and 1 preceding
        ), 0) as maior_anterior
    from por_ano
)

select
    'fornecedor_salto' as regra,
    case when coalesce(valor_direto, 0) >= 0.5 * valor then 'media' else 'baixa' end as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor,
    id_fornecedor as chave,
    format(
        '{} recebeu {} em {}, {}.{}',
        fornecedor, {{ brl('valor') }}, ano,
        case when maior_anterior = 0 then 'sem nenhum empenho em anos anteriores'
             else 'contra no máximo ' || {{ brl('maior_anterior') }} || ' por ano antes' end,
        case when tem_modalidade
             then format(' {}% do valor foi sem licitação.',
                         round(100 * coalesce(valor_direto, 0) / valor)::int)
             else '' end
    ) as explicacao,
    empenhos
from com_historico
where ano >= 2022 and valor >= 500000 and maior_anterior < 0.1 * valor
