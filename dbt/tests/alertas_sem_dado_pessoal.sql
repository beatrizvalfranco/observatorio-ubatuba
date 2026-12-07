-- Política de privacidade: nenhum alerta pode citar CPF completo nem ser sobre pessoa física.
select alerta_id, regra, explicacao
from {{ ref('alertas') }}
where regexp_matches(explicacao, '(^|\D)\d{11}(\D|$)|\d{3}\.\d{3}\.\d{3}-\d{2}|\d{3} \d{3} \d{3} \d{2}')
   or id_fornecedor in (select id_fornecedor from {{ ref('empenhos') }} where tipo_fornecedor = 'PF')
