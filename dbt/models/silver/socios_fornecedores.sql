-- Sócios das empresas fornecedoras, segundo a Receita. Para pessoa física, o CPF vem mascarado
-- (***123456**); nome e CPF mascarado juntos identificam o sócio com boa confiança.
select
    s.cnpj_basico,
    case s.tipo_socio
        when '1' then 'PJ'
        when '2' then 'PF'
        when '3' then 'estrangeiro'
    end                                                          as tipo_socio,
    trim(s.nome_socio)                                           as nome_socio,
    nullif(s.cnpj_cpf_socio, '')                                 as cnpj_cpf_socio,
    q.descricao                                                  as qualificacao,
    {{ receita_data('s.data_entrada') }}                         as data_entrada
from {{ source('bronze', 'receita_socios') }} s
left join {{ source('bronze', 'receita_qualificacoes') }} q on q.codigo = s.qualificacao_socio
