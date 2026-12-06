-- Um empenho da Prefeitura por linha, com a classificação, a licitação e o histórico do
-- Portal da Transparência. O número segue o formato do TCE ("00033/2026" -> "33-2026").
with movimentos as (
    select
        split_part(empenho, '/', 2)::int                                 as ano,
        split_part(empenho, '/', 1)::int || '-' || split_part(empenho, '/', 2)
                                                                         as empenho,
        strptime(data, '%d/%m/%Y')::date                                 as data,
        replace(split_part(despesa, ' - ', 1), '.', '')                  as prefixo,
        trim(subelemento)                                                as subelemento,
        {{ texto_normalizado('subelemento') }}                           as subelemento_normalizado,
        funcao, subfuncao, programa, acao, fonte_recurso, unidade,
        nullif(licitacao, '-')                                           as licitacao,
        nullif(processo, '-')                                            as processo,
        nullif(trim(historico), '')                                      as historico
    from {{ source('bronze', 'portal_despesas') }}
),

empenhos as (
    select
        ano, empenho,
        -- A classificação é a mesma em todos os movimentos; o histórico, o do primeiro.
        any_value(prefixo) as prefixo,
        any_value(subelemento) as subelemento,
        any_value(subelemento_normalizado) as subelemento_normalizado,
        any_value(funcao) as funcao,
        any_value(subfuncao) as subfuncao,
        any_value(programa) as programa,
        any_value(acao) as acao,
        any_value(fonte_recurso) as fonte_recurso,
        any_value(unidade) as unidade,
        any_value(licitacao) as licitacao,
        any_value(processo) as processo,
        arg_min(historico, data) filter (where historico is not null) as historico
    from movimentos
    group by ano, empenho
),

-- Código de 8 dígitos: mesma descrição normalizada, ou uma começando pela outra (o portal
-- corta descrições longas). Sem correspondência, fica o código de 6 dígitos.
codigos as (
    select
        e.ano, e.empenho,
        arg_min(
            el.elemento_codigo,
            abs(length(el.elemento_normalizado) - length(e.subelemento_normalizado))
        ) as elemento_codigo
    from empenhos e
    join {{ ref('elementos') }} el
      on el.prefixo = e.prefixo
     and (
        el.elemento_normalizado = e.subelemento_normalizado
        or starts_with(el.elemento_normalizado, e.subelemento_normalizado)
        or starts_with(e.subelemento_normalizado, el.elemento_normalizado)
     )
    group by e.ano, e.empenho
)

select
    e.ano,
    e.empenho,
    coalesce(c.elemento_codigo, e.prefixo)                               as elemento_codigo,
    e.subelemento                                                        as elemento,
    e.funcao, e.subfuncao, e.programa, e.acao, e.fonte_recurso, e.unidade,
    e.licitacao, e.processo, e.historico
from empenhos e
left join codigos c using (ano, empenho)
