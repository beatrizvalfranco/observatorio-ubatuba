# Observatório Ubatuba

Fiscalização cidadã e independente dos gastos públicos de Ubatuba (SP).

O projeto coleta dados públicos oficiais sobre as despesas do município, organiza tudo numa base
consultável e aplica regras abertas para apontar despesas que merecem um olhar mais atento.
É inspirado na [Operação Serenata de Amor](https://github.com/okfn-brasil/serenata-de-amor).

> **Não é um órgão oficial.** O Observatório Ubatuba não tem vínculo com a Prefeitura, a Câmara
> ou qualquer partido. Um alerta do projeto é uma hipótese a investigar, nunca a prova de uma
> irregularidade. Toda análise aponta o documento público de origem.

## Fontes

| Fonte | O que traz | Status |
|---|---|---|
| [TCE-SP: dados abertos](https://transparencia.tce.sp.gov.br/conjunto-de-dados) | Despesas de todos os municípios paulistas, um arquivo por ano (2008 em diante), com histórico, fornecedor, função, programa, elemento e modalidade de licitação | ✅ coletado |
| [TCE-SP: API](https://transparencia.tce.sp.gov.br/api) | Despesas do mês corrente (sem histórico nem classificação) | planejado |
| [PNCP](https://pncp.gov.br) | Licitações, contratos, atas e aditivos | planejado |

## Como rodar

Requer [uv](https://docs.astral.sh/uv/).

```bash
uv sync
uv run observatorio despesas-anuais 2021 2022 2023 2024 2025
```

Cada ano baixa um zip de ~2 GB do TCE (todos os municípios), filtra as linhas de Ubatuba em
cerca de 30 s e apaga o zip. Use `--keep-zip` para mantê-lo e `--ibge CODIGO` para outro município.

Depois, para montar a base (DuckDB, em `data/observatorio.duckdb`):

```bash
cd dbt
uv run dbt deps --profiles-dir .
uv run dbt build --profiles-dir .
```

Para explorar a base, use a CLI do DuckDB (`brew install duckdb`) ou Python:

```bash
duckdb data/observatorio.duckdb -c "select ano, sum(valor_pago) from gold.empenhos group by 1 order by 1"
```

## Organização dos dados

```
data/
  raw/tce/despesas-2025.zip                             # temporário
  bronze/tce/despesas/ano=2025/despesas_3555406.csv.gz  # linhas do município, como vieram
  observatorio.duckdb                                   # base gerada pelo dbt
```

| Camada | Tabela | Conteúdo |
|---|---|---|
| silver | `despesas` | Um evento de empenho por linha, com tipos (data, valor) e o elemento separado em código e descrição |
| gold | `empenhos` | Um empenho por linha, com fornecedor, classificação, histórico e os valores empenhado, anulado, liquidado e pago |

A bronze guarda as linhas exatamente como o TCE publica, só convertidas de Latin-1 para UTF-8.
Cada linha é um **evento** de um empenho:

| Evento | Significado |
|---|---|
| Empenhado | A prefeitura reservou o dinheiro no orçamento para aquela despesa |
| Valor Liquidado | O serviço foi prestado ou o produto entregue, e o direito do fornecedor foi verificado |
| Valor Pago | O dinheiro saiu dos cofres |
| Anulação | Cancelamento total ou parcial de um empenho |

Um mesmo empenho aparece várias vezes (empenhado, liquidado, pago), por isso **não some todas as
linhas** da `silver.despesas`: escolha o evento, ou use a `gold.empenhos`. Liquidações e
pagamentos negativos são estornos.

Limitações conhecidas dos dados do TCE:
- Cada arquivo anual traz só os empenhos do próprio ano; pagamentos de restos a pagar não aparecem.
- Para pessoa física, o identificador é um código interno do município, não o CPF.
- A modalidade é informada pelo município e pode estar errada: em 2025, Ubatuba registrou só 8
  empenhos como "pregão eletrônico" e 1.522 como "pregão presencial".

## Desenvolvimento

```bash
uv run pytest
uv run ruff check . && uv run ruff format --check .
```

## Licença

[MIT](LICENSE)
