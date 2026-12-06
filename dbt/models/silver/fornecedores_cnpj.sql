-- Um fornecedor pessoa jurídica por linha (CNPJ completo), com o cadastro da Receita. Os
-- fornecedores que não estão no cadastro (CNPJ errado no TCE, por exemplo) ficam com os campos
-- da Receita vazios.
with fornecedores as (
    select distinct id_fornecedor as cnpj
    from {{ ref('despesas') }}
    where tipo_fornecedor = 'PJ'
),

estabelecimentos as (
    select *, cnpj_basico || cnpj_ordem || cnpj_dv as cnpj
    from {{ source('bronze', 'receita_estabelecimentos') }}
),

matrizes as (
    select cnpj_basico, {{ receita_data('data_inicio_atividade') }} as data_abertura_empresa
    from estabelecimentos
    where matriz_filial = '1'
),

cnaes_secundarios as (
    select cnpj, count(*) as n
    from estabelecimentos, unnest(string_split(nullif(cnaes_secundarios, ''), ',')) as t(cnae)
    group by cnpj
)

select
    f.cnpj,
    left(f.cnpj, 8)                                              as cnpj_basico,
    e.cnpj is not null                                           as encontrado_receita,
    emp.razao_social,
    nullif(e.nome_fantasia, '')                                  as nome_fantasia,
    emp.natureza_juridica                                        as natureza_juridica_codigo,
    nat.descricao                                                as natureza_juridica,
    replace(emp.capital_social, ',', '.')::decimal(18, 2)        as capital_social,
    case emp.porte
        when '01' then 'micro empresa'
        when '03' then 'empresa de pequeno porte'
        when '05' then 'demais'
        else 'não informado'
    end                                                          as porte,
    e.matriz_filial = '1'                                        as matriz,
    case e.situacao_cadastral
        when '01' then 'nula'
        when '02' then 'ativa'
        when '03' then 'suspensa'
        when '04' then 'inapta'
        when '08' then 'baixada'
    end                                                          as situacao_cadastral,
    {{ receita_data('e.data_situacao_cadastral') }}              as data_situacao_cadastral,
    mot.descricao                                                as motivo_situacao,
    -- Abertura deste estabelecimento e da empresa (matriz); para filiais, a empresa é mais velha.
    {{ receita_data('e.data_inicio_atividade') }}                as data_inicio_atividade,
    m.data_abertura_empresa,
    e.cnae_principal,
    cnae.descricao                                               as atividade_principal,
    nullif(e.cnaes_secundarios, '')                              as cnaes_secundarios,
    1 + coalesce(cs.n, 0)                                        as qtd_atividades,
    concat_ws(' ', nullif(e.tipo_logradouro, ''), nullif(e.logradouro, ''))
                                                                 as logradouro,
    nullif(e.numero, '')                                         as numero,
    nullif(e.complemento, '')                                    as complemento,
    nullif(e.bairro, '')                                         as bairro,
    nullif(e.cep, '')                                            as cep,
    mun.descricao                                                as municipio,
    nullif(e.uf, '')                                             as uf,
    nullif(e.ddd_1 || e.telefone_1, '')                          as telefone,
    nullif(lower(trim(e.email)), '')                             as email,
    s.opcao_simples = 'S'                                        as simples,
    s.opcao_mei = 'S'                                            as mei,
    {{ receita_data('s.data_opcao_mei') }}                       as data_opcao_mei,
    {{ receita_data('s.data_exclusao_mei') }}                    as data_exclusao_mei
from fornecedores f
left join estabelecimentos e on e.cnpj = f.cnpj
left join {{ source('bronze', 'receita_empresas') }} emp on emp.cnpj_basico = left(f.cnpj, 8)
left join matrizes m on m.cnpj_basico = left(f.cnpj, 8)
left join cnaes_secundarios cs on cs.cnpj = f.cnpj
left join {{ source('bronze', 'receita_simples') }} s on s.cnpj_basico = left(f.cnpj, 8)
left join {{ source('bronze', 'receita_naturezas') }} nat on nat.codigo = emp.natureza_juridica
left join {{ source('bronze', 'receita_motivos') }} mot on mot.codigo = e.motivo_situacao
left join {{ source('bronze', 'receita_cnaes') }} cnae on cnae.codigo = e.cnae_principal
left join {{ source('bronze', 'receita_municipios') }} mun on mun.codigo = e.municipio
