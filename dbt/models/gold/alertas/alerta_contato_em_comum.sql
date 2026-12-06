-- Duas empresas diferentes com o mesmo telefone, e-mail ou endereço na Receita que receberam
-- do mesmo órgão no mesmo ano, somando R$ 100 mil ou mais. Pode indicar o mesmo dono por trás
-- das duas, mas também é comum quando as empresas usam o mesmo escritório de contabilidade.
-- Ficam de fora os consórcios de empresas, que costumam usar o contato da empresa líder.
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

empresas as (
    select *
    from {{ ref('fornecedores_cnpj') }}
    where natureza_juridica_codigo is distinct from '{{ var("natureza_consorcio") }}'
),

contatos as (
    select cnpj, cnpj_basico, 'telefone' as tipo, telefone as valor
    from empresas
    where length(telefone) >= 10
    union all
    select cnpj, cnpj_basico, 'e-mail', email
    from empresas
    where email like '%@%'
    union all
    select cnpj, cnpj_basico, 'endereço', concat_ws('|', logradouro, numero, complemento, cep)
    from empresas
    where logradouro is not null and numero is not null and numero <> 'S/N' and cep is not null
),

pares as (
    select a.cnpj as cnpj_a, b.cnpj as cnpj_b, string_agg(distinct a.tipo, ' e ') as em_comum
    from contatos a
    join contatos b
      on a.tipo = b.tipo
     and a.valor = b.valor
     and a.cnpj_basico < b.cnpj_basico
    group by a.cnpj, b.cnpj
)

select
    'contato_em_comum' as regra,
    'baixa' as gravidade,
    a.ano, a.orgao, a.id_fornecedor, a.fornecedor,
    a.valor + b.valor as valor,
    b.id_fornecedor as chave,
    format(
        '{} ({}) e {} ({}) têm o mesmo {} na Receita e as duas receberam deste órgão em {}.',
        a.fornecedor, {{ brl('a.valor') }}, b.fornecedor, {{ brl('b.valor') }}, p.em_comum, a.ano
    ) as explicacao,
    a.empenhos || ', ' || b.empenhos as empenhos
from pares p
join recebido a on a.id_fornecedor = p.cnpj_a
join recebido b on b.id_fornecedor = p.cnpj_b and b.ano = a.ano and b.orgao = a.orgao
where a.valor + b.valor >= 100000
