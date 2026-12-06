-- Empresa que recebe R$ 100 mil ou mais num ano tendo sido aberta menos de 1 ano antes do
-- primeiro empenho desse ano. Empresa nova não é irregular, mas uma empresa recém-aberta que já
-- recebe muito dinheiro público pode ter sido criada para a contratação. Ficam de fora os
-- consórcios de empresas, que por definição são criados para um contrato específico.
with por_ano as (
    select
        ano, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        arg_max(orgao, valor_empenhado_liquido) as orgao,
        min(data_empenho) as primeiro_empenho,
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

com_abertura as (
    select p.*, c.data_abertura_empresa, primeiro_empenho - c.data_abertura_empresa as dias
    from por_ano p
    join {{ ref('fornecedores_cnpj') }} c on c.cnpj = p.id_fornecedor
    where c.natureza_juridica_codigo <> '{{ var("natureza_consorcio") }}'
)

select
    'empresa_recente' as regra,
    case when dias < 90 then 'alta' else 'media' end as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor,
    id_fornecedor as chave,
    format(
        '{} foi aberta em {} e recebeu o primeiro empenho de {} {} dias depois. Recebeu {} no '
        || 'ano{}.',
        fornecedor, strftime(data_abertura_empresa, '%d/%m/%Y'), ano, dias, {{ brl('valor') }},
        case when tem_modalidade
             then format(', {}% sem licitação', round(100 * coalesce(valor_direto, 0) / valor)::int)
             else '' end
    ) as explicacao,
    empenhos
from com_abertura
where dias between 0 and 364 and valor >= 100000
