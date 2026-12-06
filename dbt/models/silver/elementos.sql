-- Elementos de despesa (com subelemento, 8 dígitos) que já apareceram nos arquivos anuais do
-- TCE. Serve para dar código aos elementos do Portal da Transparência, que mostra só os 6
-- primeiros dígitos e a descrição do subelemento.
select distinct
    split_part(ds_elemento, ' - ', 1)                                    as elemento_codigo,
    left(split_part(ds_elemento, ' - ', 1), 6)                           as prefixo,
    trim(substr(ds_elemento, strpos(ds_elemento, ' - ') + 3))            as elemento,
    {{ texto_normalizado("trim(substr(ds_elemento, strpos(ds_elemento, ' - ') + 3))") }}
                                                                         as elemento_normalizado
from {{ source('bronze', 'tce_despesas') }}
