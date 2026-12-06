-- Empresa que recebe R$ 500 mil ou mais num ano tendo capital social menor que 2% disso.
-- Capital baixo não é irregular, mas é um sinal fraco de empresa sem estrutura para o contrato
-- (ou de fachada). Só empresas (natureza jurídica 2xx) com capital informado.
with por_ano as (
    select
        ano, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        arg_max(orgao, valor_empenhado_liquido) as orgao,
        sum(valor_empenhado_liquido) as valor,
        string_agg(empenho, ', ' order by data_empenho) as empenhos
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
    group by ano, id_fornecedor
)

select
    'capital_social_baixo' as regra,
    'baixa' as gravidade,
    p.ano, p.orgao, p.id_fornecedor, p.fornecedor,
    p.valor,
    p.id_fornecedor as chave,
    format(
        '{} recebeu {} em {} e tem capital social de {} ({} vezes menos).',
        p.fornecedor, {{ brl('p.valor') }}, p.ano, {{ brl('c.capital_social') }},
        round(p.valor / c.capital_social)::bigint
    ) as explicacao,
    p.empenhos
from por_ano p
join {{ ref('fornecedores_cnpj') }} c on c.cnpj = p.id_fornecedor
where c.natureza_juridica_codigo like '2%'
  and c.capital_social > 0
  and p.valor >= 500000
  and c.capital_social < 0.02 * p.valor
