-- Devolução de recursos de convênio ou transferência (estadual ou federal): dinheiro que o
-- município recebeu para uma finalidade e teve de devolver, em geral por não executar o
-- objeto no prazo ou por sobra. Vale saber o motivo. A partir de R$ 50 mil: abaixo disso são,
-- em geral, sobras de centavos e rendimentos da conta do convênio.
select
    'devolucao_convenio' as regra,
    'media' as gravidade,
    ano, orgao, id_fornecedor, fornecedor,
    valor_empenhado_liquido as valor,
    empenho as chave,
    format(
        'Devolução de {} a {} em {}. Histórico: {}',
        {{ brl('valor_empenhado_liquido') }}, fornecedor, strftime(data_empenho, '%d/%m/%Y'),
        historico
    ) as explicacao,
    empenho as empenhos
from {{ ref('empenhos') }}
where valor_empenhado_liquido >= 50000
  and elemento_codigo like '339093%'
  and regexp_matches(lower(strip_accents(historico)), 'devolu')
  and regexp_matches(lower(strip_accents(historico)), 'conveni|repasse|transferencia')
