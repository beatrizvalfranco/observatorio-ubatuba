-- Uma linha por empenho, com os valores acumulados de cada evento.
-- Base para as regras de alerta: os atributos (fornecedor, elemento, histórico...) vêm do
-- evento "empenhado", que é único por (ano, órgão, empenho). O ano entra na chave porque um
-- órgão pode reempenhar no ano seguinte com o mesmo número (contratos plurianuais da Fundart).
with eventos as (
    select
        codigo_ibge,
        ano,
        orgao,
        empenho,
        sum(valor) filter (where evento in ('empenhado', 'reforco')) as valor_empenhado,
        coalesce(sum(valor) filter (where evento = 'anulado'), 0) as valor_anulado,
        coalesce(sum(valor) filter (where evento = 'liquidado'), 0) as valor_liquidado,
        coalesce(sum(valor) filter (where evento = 'pago'), 0) as valor_pago,
        max(data) filter (where evento = 'pago') as data_ultimo_pagamento
    from {{ ref('despesas') }}
    group by all
)

select
    d.ano,
    d.codigo_ibge,
    d.municipio,
    d.orgao,
    d.empenho,
    d.data as data_empenho,
    d.tipo_fornecedor,
    d.id_fornecedor,
    d.fornecedor,
    d.modalidade,
    d.elemento_codigo,
    d.elemento,
    d.funcao,
    d.subfuncao,
    d.programa,
    d.acao,
    d.fonte_recurso,
    d.historico,
    d.licitacao,
    d.processo,
    d.fonte,
    e.valor_empenhado,
    e.valor_anulado,
    e.valor_empenhado - e.valor_anulado as valor_empenhado_liquido,
    e.valor_liquidado,
    e.valor_pago,
    e.data_ultimo_pagamento
from {{ ref('despesas') }} as d
join eventos as e using (codigo_ibge, ano, orgao, empenho)
where d.evento = 'empenhado'
