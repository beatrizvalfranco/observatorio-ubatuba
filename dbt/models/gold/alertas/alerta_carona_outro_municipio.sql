-- Adesão a ata de registro de preços de outro município ("carona"). É permitida, mas exige
-- justificativa de vantagem e dispensa a disputa local; somada por fornecedor e ata no ano,
-- a partir de R$ 100 mil.
with caronas as (
    select
        *,
        trim(regexp_extract(
            lower(strip_accents(historico)),
            '(?:municipio|prefeitura)(?: municipal)? (?:de|da|do) ([a-z ]{3,30}?)(?:/| para| objeto|,|\.|$)',
            1
        )) as municipio_origem
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
      and regexp_matches(
          lower(strip_accents(historico)), 'adesao|ata de registro de preco'
      )
),

grupos as (
    select
        ano, orgao, id_fornecedor, municipio_origem,
        arg_max(fornecedor, data_empenho) as fornecedor,
        count(*) as n,
        sum(valor_empenhado_liquido) as total,
        string_agg(empenho, ', ' order by data_empenho) as empenhos,
        arg_max(historico, valor_empenhado_liquido) as historico
    from caronas
    where municipio_origem <> '' and municipio_origem not like 'ubatuba%'
    group by ano, orgao, id_fornecedor, municipio_origem
    having sum(valor_empenhado_liquido) >= 100000
)

select
    'carona_outro_municipio' as regra,
    'baixa' as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    total as valor,
    municipio_origem as chave,
    format(
        '{} contratou {} por adesão a ata de registro de preços de {} ("carona"): {} em {} '
        || 'empenhos em {}. Histórico: {}',
        orgao, fornecedor, upper(municipio_origem), {{ brl('total') }}, n, ano, historico
    ) as explicacao,
    empenhos
from grupos
