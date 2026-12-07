-- Dispensa com valor entre 90% e 100% do limite: o valor pode ter sido ajustado para caber
-- na dispensa e evitar a licitação. Ficam de fora as entidades sem fins lucrativos, cujas
-- parcerias não seguem esses limites.
with dispensas as (
    select e.*, {{ limite_dispensa() }} as limite
    from {{ ref('empenhos') }} as e
    join {{ ref('limites_dispensa') }} using (ano)
    where {{ elegivel_alerta() }}
      and modalidade = 'DISPENSA DE LICITAÇÃO'
      and not {{ sem_fins_lucrativos() }}
)

select
    'dispensa_no_limite' as regra,
    'baixa' as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor_empenhado_liquido as valor,
    empenho as chave,
    format(
        'Dispensa de licitação de {} para {} em {}, {}% do limite de dispensa do ano ({}). '
        || 'Objeto: {}',
        {{ brl('valor_empenhado_liquido') }}, fornecedor, strftime(data_empenho, '%d/%m/%Y'),
        round(100 * valor_empenhado_liquido / limite)::int, {{ brl('limite') }}, historico
    ) as explicacao,
    empenho as empenhos
from dispensas
where valor_empenhado_liquido between 0.9 * limite and limite
