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

## Organização dos dados

```
data/
  raw/tce/despesas-2025.zip                             # temporário
  bronze/tce/despesas/ano=2025/despesas_3555406.csv.gz  # linhas do município, como vieram
```

A bronze guarda as linhas exatamente como o TCE publica, só convertidas de Latin-1 para UTF-8.
Cada linha é um **evento** de um empenho:

| Evento | Significado |
|---|---|
| Empenhado | A prefeitura reservou o dinheiro no orçamento para aquela despesa |
| Valor Liquidado | O serviço foi prestado ou o produto entregue, e o direito do fornecedor foi verificado |
| Valor Pago | O dinheiro saiu dos cofres |
| Anulação | Cancelamento total ou parcial de um empenho |

Um mesmo empenho aparece várias vezes (empenhado, liquidado, pago), por isso **não some todas as
linhas**: escolha o evento. Liquidações e pagamentos negativos são estornos.

## Desenvolvimento

```bash
uv run pytest
uv run ruff check . && uv run ruff format --check .
```

## Licença

[MIT](LICENSE)
