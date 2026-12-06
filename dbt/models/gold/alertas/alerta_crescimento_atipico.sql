-- Tipo de despesa de um órgão que, num ano, triplicou em relação à média dos anos anteriores
-- (com aumento de pelo menos R$ 1 milhão). Precisa de 2 anos anteriores de histórico.
with por_ano as (
    select ano, orgao, elemento_codigo, any_value(elemento) as elemento,
        sum(valor_empenhado_liquido) as valor
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
    group by ano, orgao, elemento_codigo
),

com_historico as (
    select
        *,
        avg(valor) over w as media_anterior,
        count(*) over w as anos_anteriores
    from por_ano
    window w as (
        partition by orgao, elemento_codigo order by ano
        rows between unbounded preceding and 1 preceding
    )
),

principais as (
    select ano, orgao, elemento_codigo,
        string_agg(fornecedor || ' (' || {{ brl('valor') }} || ')', '; ' order by valor desc) as lista
    from (
        select ano, orgao, elemento_codigo, arg_max(fornecedor, data_empenho) as fornecedor,
            sum(valor_empenhado_liquido) as valor,
            row_number() over (partition by ano, orgao, elemento_codigo order by sum(valor_empenhado_liquido) desc) as pos
        from {{ ref('empenhos') }}
        where {{ elegivel_alerta() }}
        group by ano, orgao, elemento_codigo, id_fornecedor
    )
    where pos <= 3
    group by all
)

select
    'crescimento_atipico' as regra,
    'media' as gravidade,
    h.ano, h.orgao, null as id_fornecedor, null as fornecedor,
    h.valor,
    h.elemento_codigo as chave,
    format(
        'O gasto de {} com {} foi de {} em {}, {}x a média dos anos anteriores ({}). '
        || 'Maiores fornecedores: {}.',
        h.orgao, lower(h.elemento), {{ brl('h.valor') }}, h.ano,
        round(h.valor / h.media_anterior, 1), {{ brl('h.media_anterior') }}, p.lista
    ) as explicacao,
    null as empenhos
from com_historico as h
join principais as p using (ano, orgao, elemento_codigo)
where h.anos_anteriores >= 2
  and h.valor >= 3 * h.media_anterior
  and h.valor - h.media_anterior >= 1000000
