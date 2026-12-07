-- Política de privacidade: a gold não tem CPF completo em nome de fornecedor nem em histórico.
select ano, orgao, empenho, fornecedor
from {{ ref('empenhos') }}
where regexp_matches(fornecedor, '\d{11}|\d{3}\.\d{3}\.\d{3}-\d{2}|\d{3} \d{3} \d{3} \d{2}')
   or regexp_matches(historico, '(^|\D)\d{11}(\D|$)|\d{3}\.\d{3}\.\d{3}-\d{2}|\d{3} \d{3} \d{3} \d{2}')
