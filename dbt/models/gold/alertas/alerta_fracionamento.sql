-- Várias dispensas para o mesmo fornecedor e o mesmo tipo de despesa no mesmo ano, cada uma
-- abaixo do limite de dispensa, mas que somadas passam dele (Lei 14.133, art. 75, § 1º).
-- Ficam de fora as entidades sem fins lucrativos, cujas parcerias não seguem esses limites.
with dispensas as (
    select e.*, {{ limite_dispensa() }} as limite
    from {{ ref('empenhos') }} as e
    join {{ ref('limites_dispensa') }} using (ano)
    where {{ elegivel_alerta() }}
      and modalidade = 'DISPENSA DE LICITAÇÃO'
      -- Entidades sem fins lucrativos seguem outra lei (ver macro sem_fins_lucrativos).
      and not {{ sem_fins_lucrativos() }}
),

grupos as (
    select
        ano, orgao, id_fornecedor, fornecedor, elemento_codigo, elemento, limite,
        count(*) as n,
        sum(valor_empenhado_liquido) as total,
        string_agg(empenho, ', ' order by data_empenho) as empenhos
    from dispensas
    where valor_empenhado_liquido <= limite
    group by all
    having count(*) >= 3 and sum(valor_empenhado_liquido) > limite
)

select
    'fracionamento' as regra,
    case when total > 3 * limite then 'alta' else 'media' end as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    total as valor,
    elemento_codigo as chave,
    format(
        '{} empenhos por dispensa de licitação para {} em {} ({}), somando {}. Cada um ficou '
        || 'abaixo do limite de dispensa ({}), mas a soma passa dele: pode indicar '
        || 'fracionamento de despesa.',
        n, fornecedor, ano, lower(elemento), {{ brl('total') }}, {{ brl('limite') }}
    ) as explicacao,
    empenhos
from grupos
