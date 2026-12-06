-- Duas empresas com sócio em comum (ou uma sócia da outra) que receberam do mesmo órgão no
-- mesmo ano, somando R$ 100 mil ou mais. Empresas do mesmo dono podem simular concorrência em
-- licitações e cotações de preço. Ficam de fora os consórcios de empresas, que por definição
-- têm as empresas consorciadas como sócias. O nome do sócio fica fora da explicação; consulte
-- silver.socios_fornecedores.
with recebido as (
    select
        ano, orgao, id_fornecedor,
        arg_max(fornecedor, data_empenho) as fornecedor,
        sum(valor_empenhado_liquido) as valor,
        string_agg(empenho, ', ' order by data_empenho) as empenhos
    from {{ ref('empenhos') }}
    where {{ elegivel_alerta() }}
    group by ano, orgao, id_fornecedor
),

socios as (
    select distinct cnpj_basico, tipo_socio, nome_socio, cnpj_cpf_socio
    from {{ ref('socios_fornecedores') }}
    where cnpj_basico not in (
        select cnpj_basico
        from {{ ref('fornecedores_cnpj') }}
        where natureza_juridica_codigo = '{{ var("natureza_consorcio") }}'
    )
),

pares as (
    -- Mesmo sócio (nome e CPF/CNPJ) nas duas empresas.
    select a.cnpj_basico as basico_a, b.cnpj_basico as basico_b, 'sócio em comum' as vinculo
    from socios a
    join socios b
      on a.nome_socio = b.nome_socio
     and a.cnpj_cpf_socio is not distinct from b.cnpj_cpf_socio
     and a.cnpj_basico < b.cnpj_basico
    union
    -- Uma empresa é sócia da outra.
    select
        least(s.cnpj_basico, left(s.cnpj_cpf_socio, 8)),
        greatest(s.cnpj_basico, left(s.cnpj_cpf_socio, 8)),
        'uma é sócia da outra'
    from socios s
    where s.tipo_socio = 'PJ' and left(s.cnpj_cpf_socio, 8) <> s.cnpj_basico
),

vinculos as (
    select basico_a, basico_b, string_agg(distinct vinculo, ' e ') as vinculo
    from pares
    group by basico_a, basico_b
)

select
    'socios_em_comum' as regra,
    'media' as gravidade,
    a.ano, a.orgao, a.id_fornecedor, a.fornecedor,
    a.valor + b.valor as valor,
    b.id_fornecedor as chave,
    format(
        '{} ({}) e {} ({}) têm vínculo societário ({}) e as duas receberam deste órgão em {}.',
        a.fornecedor, {{ brl('a.valor') }}, b.fornecedor, {{ brl('b.valor') }}, v.vinculo, a.ano
    ) as explicacao,
    a.empenhos || ', ' || b.empenhos as empenhos
from vinculos v
join recebido a on left(a.id_fornecedor, 8) = v.basico_a
join recebido b
  on left(b.id_fornecedor, 8) = v.basico_b
 and b.ano = a.ano
 and b.orgao = a.orgao
where a.valor + b.valor >= 100000
