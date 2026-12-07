-- Uma linha por empenho, com os valores acumulados de cada evento.
-- Base para as regras de alerta: os atributos (fornecedor, elemento, histórico...) vêm do
-- evento "empenhado", que é único por (ano, órgão, empenho). O ano entra na chave porque um
-- órgão pode reempenhar no ano seguinte com o mesmo número (contratos plurianuais da Fundart).
--
-- Segue a política de privacidade (docs/privacidade.md): pessoa física fica sem nome e sem
-- histórico, nomes de MEI ficam sem CPF e CPFs nos históricos são mascarados. Os dados como
-- vieram estão na silver.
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
    -- "especial" são fornecedores sem CPF nem CNPJ, em geral órgãos públicos: ficam como vieram.
    case d.tipo_fornecedor
        when 'PJ' then {{ nome_sem_cpf('d.fornecedor') }}
        when 'PF' then 'PESSOA FÍSICA'
        else d.fornecedor
    end as fornecedor,
    d.modalidade,
    d.elemento_codigo,
    d.elemento,
    d.funcao,
    d.subfuncao,
    d.programa,
    d.acao,
    d.fonte_recurso,
    case when d.tipo_fornecedor <> 'PF' then {{ mascara_cpf('d.historico') }} end as historico,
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
