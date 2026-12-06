-- Uma linha por evento de empenho (empenhado, reforço, liquidado, pago, anulado), já tipada.
-- Os valores vêm com vírgula decimal e sem separador de milhar; as datas, em dd/mm/aaaa.
--
-- Os anos fechados vêm dos arquivos anuais do TCE. O ano corrente (sem arquivo anual) vem da
-- API do TCE, que não traz classificação; para empenhos da Prefeitura, ela é completada com o
-- detalhe do Portal da Transparência. A modalidade de licitação só existe nos arquivos anuais.
with anual as (
select
    'tce_anual'                                                  as fonte,
    id_despesa_detalhe                                           as id_evento,
    ano_exercicio::int                                           as ano,
    codigo_municipio_ibge                                        as codigo_ibge,
    ds_municipio                                                 as municipio,
    ds_orgao                                                     as orgao,
    mes_referencia::int                                          as mes,
    case tp_despesa
        when 'Empenhado' then 'empenhado'
        when 'Reforço' then 'reforco'  -- aumento do valor de um empenho existente
        when 'Valor Liquidado' then 'liquidado'
        when 'Valor Pago' then 'pago'
        when 'Anulação' then 'anulado'
    end                                                          as evento,
    trim(nr_empenho)                                             as empenho,
    case tp_identificador_despesa
        when 'CNPJ - PESSOA JURÍDICA' then 'PJ'
        when 'PESSOA FÍSICA' then 'PF'
        -- Folha de pagamento agregada, sem CPF/CNPJ (só em 2021 e 2022).
        when 'IDENTIFICAÇÃO ESPECIAL - SEM CPF/CNPJ' then 'especial'
    end                                                          as tipo_fornecedor,
    -- Para PJ é o CNPJ; para PF, um código interno do município (não é o CPF).
    nr_identificador_despesa                                     as id_fornecedor,
    trim(ds_despesa)                                             as fornecedor,
    strptime(dt_emissao_despesa, '%d/%m/%Y')::date               as data,
    replace(vl_despesa, ',', '.')::decimal(18, 2)                as valor,
    ds_funcao_governo                                            as funcao,
    ds_subfuncao_governo                                         as subfuncao,
    cd_programa                                                  as programa_codigo,
    ds_programa                                                  as programa,
    cd_acao                                                      as acao_codigo,
    ds_acao                                                      as acao,
    ds_fonte_recurso                                             as fonte_recurso,
    ds_cd_aplicacao_fixo                                         as codigo_aplicacao,
    ds_modalidade_lic                                            as modalidade,
    -- "33903923 - FESTIVIDADES E HOMENAGENS" -> código e descrição
    split_part(ds_elemento, ' - ', 1)                            as elemento_codigo,
    trim(substr(ds_elemento, strpos(ds_elemento, ' - ') + 3))    as elemento,
    trim(historico_despesa)                                      as historico,
    null::varchar                                                as licitacao,
    null::varchar                                                as processo
from {{ source('bronze', 'tce_despesas') }}
),

api as (
    select
        *,
        -- "CNPJ - PESSOA JURÍDICA - 46482857000196" -> tipo e identificador
        regexp_extract(id_fornecedor, '^(.*) - (\d+)$', 1)     as tipo_api,
        regexp_extract(id_fornecedor, '^(.*) - (\d+)$', 2)     as id_api,
        -- A API não tem identificador do evento; eventos idênticos são numerados.
        row_number() over (
            partition by ano, mes, orgao, evento, nr_empenho, id_fornecedor, dt_emissao_despesa,
                vl_despesa
        )                                                        as repeticao
    from {{ source('bronze', 'tce_api') }}
    where ano not in (select distinct ano_exercicio::int from {{ source('bronze', 'tce_despesas') }})
),

corrente as (
select
    'tce_api'                                                    as fonte,
    'api-' || md5(concat_ws('|', a.ano, a.mes, a.orgao, a.evento, a.nr_empenho,
        a.id_fornecedor, a.dt_emissao_despesa, a.vl_despesa, a.repeticao))
                                                                 as id_evento,
    a.ano::int                                                   as ano,
    '{{ var("codigo_ibge") }}'                                   as codigo_ibge,
    '{{ var("municipio") }}'                                     as municipio,
    a.orgao,
    a.mes::int                                                   as mes,
    case a.evento
        when 'Empenhado' then 'empenhado'
        when 'Reforço' then 'reforco'
        when 'Valor Liquidado' then 'liquidado'
        when 'Valor Pago' then 'pago'
        when 'Anulação' then 'anulado'
    end                                                          as evento,
    a.nr_empenho                                                 as empenho,
    case coalesce(nullif(a.tipo_api, ''), a.id_fornecedor)
        when 'CNPJ - PESSOA JURÍDICA' then 'PJ'
        when 'PESSOA FÍSICA' then 'PF'
        when 'IDENTIFICAÇÃO ESPECIAL - SEM CPF/CNPJ' then 'especial'
    end                                                          as tipo_fornecedor,
    nullif(a.id_api, '')                                         as id_fornecedor,
    trim(a.nm_fornecedor)                                        as fornecedor,
    strptime(a.dt_emissao_despesa, '%d/%m/%Y')::date             as data,
    replace(a.vl_despesa, ',', '.')::decimal(18, 2)              as valor,
    p.funcao,
    p.subfuncao,
    null::varchar                                                as programa_codigo,
    p.programa,
    null::varchar                                                as acao_codigo,
    p.acao,
    p.fonte_recurso,
    null::varchar                                                as codigo_aplicacao,
    null::varchar                                                as modalidade,
    p.elemento_codigo,
    p.elemento,
    p.historico,
    p.licitacao,
    p.processo
from api a
left join {{ ref('portal_empenhos') }} p
  on a.orgao = 'PREFEITURA MUNICIPAL DE UBATUBA'
 and p.ano = split_part(a.nr_empenho, '-', 2)::int
 and p.empenho = a.nr_empenho
)

select * from anual
union all by name
select * from corrente
