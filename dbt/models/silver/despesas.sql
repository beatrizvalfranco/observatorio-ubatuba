-- Uma linha por evento de empenho (empenhado, reforço, liquidado, pago, anulado), já tipada.
-- Os valores vêm com vírgula decimal e sem separador de milhar; as datas, em dd/mm/aaaa.
select
    id_despesa_detalhe::bigint                                   as id_evento,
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
    trim(historico_despesa)                                      as historico
from {{ source('bronze', 'tce_despesas') }}
