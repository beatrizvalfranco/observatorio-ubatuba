# Portal da Transparência de Ubatuba: mapa para o extrator

Mapeado em 06/12/2026. O portal (`transparencia.ubatuba.sp.gov.br`) redireciona para um sistema
Oracle APEX 23.2 da Prescon (GPMOD):

    https://gpmodubatuba.presconinformatica.com.br/gpmodubt/f?p=104:<página>:<sessão>:...

## Como acessar

- A sessão é criada ao abrir qualquer página (`f?p=104:1:::::ID_ENTIDADE:1`). O número da
  sessão está no campo oculto `pInstance`.
- Cada consulta é uma página com parâmetros na URL:
  `f?p=104:<página>:<sessão>::NO:RIR:P<página>_CONSULTA,ID_ENTIDADE,INT_EXERCICIO:<consulta>,1,<ano>:`
  (`ID_ENTIDADE=1` é a Prefeitura; Fundart e outras entidades têm outros IDs, ainda não mapeados).
- Os relatórios interativos exportam CSV (separador `;`, Latin-1) com
  `f?p=104:<página>:<sessão>:IR[<id do relatório>]_CSV::::`, na mesma sessão. Funciona com HTTP
  simples, sem navegador.
- As páginas de despesa levam de 11 a 25 s para carregar. O portal fica lento com muitas
  consultas seguidas: espaçar as requisições.

## Páginas

| Página | Consulta | Nome | Exportação (`IR[...]_CSV`) | Detalhamento |
|---|---|---|---|---|
| 5 | 0 | Despesa por Unidade Orçamentária | `ir_5_unidadeOrcamentaria` | sim |
| 5 | 1 | Com Adiantamento | `ir_5_adiantamento` (já com histórico) | — |
| 5 | 2 | Com Publicidade | `ir_5_publicidade` (já com histórico) | — |
| 5 | 3 | Com Passagens e Hospedagem | `ir_5_passagens` (já com histórico) | — |
| 5 | 19 | Com Diárias | `ir_5_passagens` (já com histórico) | — |
| 5 | 4 | Por Fornecedor | `ir_5_fornecedor` | sim |
| 5 | 5 | Por Programa | `ir_5_programa` | sim |
| 5 | 6 | Por Órgão | `ir_5_orgao` | sim (o órgão inteiro não carrega: estoura o tempo) |
| 5 | 7 | Por Elemento | `ir_5_elemento` | sim |
| 5 | 8 | Mensal | `ir_5_mensal` | sim |
| 5 | 9 | Por Projeto | `ir_5_projeto` | sim |
| 5 | 10 | Por Função | `ir_5_funcao` | — |
| 5 | 14 | Por Fonte de Recurso | `ir_5_fonte` | — |
| 5 | 17 | Balancete Extra-Orçamentário | `ir_5_contasExtras` | — |
| 5 | 18 | Covid-19 por Fornecedor | `ir_5_covidfornecedor` | — |
| 5 | 105 | Emergenciais COVID-19 | `ir_105_mensal` | — |
| 5 | 20 | Restos a Pagar | não | — |
| 442020 | — | Emendas parlamentares | não | — |
| 15 | 0, 1, 4, 7, 105 | Receitas (classificação, fonte, mensal, diária, COVID) | `ir_15_*`, `ir_105_mensal` | — |
| 7 | 2, 6 | Folha por cargo e por mês | não | — |
| 3 | 0, 1, 2, 4, 6, 8, 10 | Compras: aquisições, contratos, atas de registro de preço, licitações e dispensas, bens | não (ler o HTML) | página 4 |
| 461010 | — | Contratos | não (ler o HTML) | — |

Páginas PHP antigas, sem APEX: `transparencia.ubatuba.sp.gov.br/licitacao/{contratos,editais,adesoes}.php`
aceitam busca por texto (`?dados=...`); `contrato.php?id=N` devolve o PDF do contrato.

## Detalhamento (página 6)

O clique na lupa de uma linha (fornecedor, elemento, mês...) chama o processo APEX
`RedirectProcess` por AJAX, que grava os filtros na sessão, e depois abre a página 6. Não foi
possível reproduzir a chamada com HTTP simples (a página 6 responde `ORA-00936`); com navegador
automatizado (Playwright) funciona.

A página 6 traz um movimento por linha, com: órgão, unidade orçamentária, função, subfunção,
fonte de recurso, despesa, projeto, programa, **empenho, data, licitação, fornecedor, processo,
histórico**, elemento, subelemento, empenhado, liquidado e pago. Exporta CSV com
`IR[ir_6_totalizador]_CSV`.

O detalhe de um mês inteiro (lupa da consulta "Mensal") carrega em 1 a 8 minutos (janeiro, com
os empenhos anuais, é o mais pesado). É o que `observatorio portal ANO` usa. Os números de
empenho casam com os da API do TCE ("00033/2026" no portal, "33-2026" no TCE): em setembro de
2026, 2.801 de 2.802.

## Atualização

Em 06/12/2026, o total mensal do portal tinha outubro incompleto (R$ 8,9 milhões empenhados,
contra R$ 30 a 100 milhões nos outros meses) e novembro vazio, enquanto a API do TCE já tinha
outubro completo. Ou seja, o portal estava mais atrasado que o TCE, apesar de a LC 131/2009
exigir a publicação em tempo real.

## Pendências

- Modalidade de licitação do ano corrente: o detalhe traz só o número da licitação. A página 3
  (licitações e dispensas) deve permitir cruzar o número com a modalidade.
- IDs das outras entidades (Fundart, Fundac, Câmara, IPMU).
