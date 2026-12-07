# Observatório Ubatuba

Fiscalização cidadã e independente dos gastos públicos de Ubatuba (SP).

O projeto coleta dados públicos oficiais sobre as despesas do município, organiza tudo numa base
consultável e aplica regras abertas para apontar despesas que merecem um olhar mais atento.
É inspirado na [Operação Serenata de Amor](https://github.com/okfn-brasil/serenata-de-amor).

> **Não é um órgão oficial.** O Observatório Ubatuba não tem vínculo com a Prefeitura, a Câmara
> ou qualquer partido. Um alerta do projeto é uma hipótese a investigar, nunca a prova de uma
> irregularidade. Toda análise aponta o documento público de origem.
>
> Os dados que identificam pessoas seguem a [política de privacidade](docs/privacidade.md):
> pessoas físicas não aparecem pelo nome, CPFs são mascarados e sócios não são citados.

## Fontes

| Fonte | O que traz | Status |
|---|---|---|
| [TCE-SP: dados abertos](https://transparencia.tce.sp.gov.br/conjunto-de-dados) | Despesas de todos os municípios paulistas, um arquivo por ano (2008 em diante), com histórico, fornecedor, função, programa, elemento e modalidade de licitação | ✅ coletado |
| [TCE-SP: API](https://transparencia.tce.sp.gov.br/api) | Despesas do ano corrente, mês a mês, com cerca de um mês de atraso (sem histórico nem classificação) | ✅ coletado |
| [PNCP](https://pncp.gov.br) | Licitações, contratos, atas e aditivos | planejado |
| [Portal da Transparência de Ubatuba](https://transparencia.ubatuba.sp.gov.br) | Detalhe das despesas da Prefeitura no ano corrente (histórico, elemento, licitação, processo); contratos e atas ainda não | ✅ coletado (despesas) |
| [Receita Federal: CNPJ](https://dados.gov.br/dados/conjuntos-dados/cadastro-nacional-da-pessoa-juridica---cnpj) | Situação cadastral, abertura, atividades, porte, capital, sócios, contato e MEI dos fornecedores | ✅ coletado |
| [Portal do Terceiro Setor](https://terceirosetor.ubatuba.sp.gov.br) | Parcerias com OSCs: o repasse aparece no TCE, a aplicação do dinheiro não | planejado |
| EMDURB | Gastos da empresa municipal, que não vêm no arquivo do TCE | planejado |

## Como rodar

Requer [uv](https://docs.astral.sh/uv/).

```bash
uv sync
uv run observatorio despesas-anuais 2021 2022 2023 2024 2025
```

Cada ano baixa um zip de ~2 GB do TCE (todos os municípios), filtra as linhas de Ubatuba em
cerca de 30 s e apaga o zip. Use `--keep-zip` para mantê-lo e `--ibge CODIGO` para outro município.

Para o ano corrente, que ainda não tem arquivo anual:

```bash
uv run observatorio despesas-mensais 2026   # API do TCE, ~10 min (a API limita as requisições)
uv run playwright install chromium          # só na primeira vez
uv run observatorio portal 2026             # detalhe do Portal da Transparência, ~1 a 8 min por mês
```

A API do TCE traz valores e CNPJ de todas as entidades, mas não traz histórico, elemento nem
modalidade. O portal completa histórico, elemento e licitação dos empenhos da Prefeitura,
cruzando pelo número do empenho. A modalidade de licitação do ano corrente segue desconhecida,
então as regras que dependem dela (`fracionamento`, `dispensa_no_limite`,
`contratacao_direta_recorrente`) ainda não olham para o ano corrente.

Para trazer o cadastro da Receita dos fornecedores (depois das despesas, porque usa a lista de
CNPJs delas):

```bash
uv run observatorio cnpj
```

Baixa o cadastro mais recente da Receita (~7 GB, 37 zips, cerca de 30 min), guarda só as linhas
dos fornecedores e apaga os zips. Use `--mes AAAA-MM` para um mês específico.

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
  bronze/tce/api/ano=2026/mes=10/despesas_ubatuba.jsonl.gz  # API do TCE, como veio
  bronze/portal/despesas/ano=2026/mes=09/detalhe.csv.gz # detalhe do portal, como veio
  bronze/receita/empresas/Empresas0.csv.gz              # linhas dos fornecedores, como vieram
  bronze/receita/referencia.txt                         # mês do cadastro da Receita
  observatorio.duckdb                                   # base gerada pelo dbt
```

| Camada | Tabela | Conteúdo |
|---|---|---|
| silver | `despesas` | Um evento de empenho por linha, com tipos (data, valor) e o elemento separado em código e descrição |
| silver | `portal_empenhos` | Empenhos da Prefeitura no portal, com classificação, licitação e histórico |
| silver | `elementos` | Elementos de despesa dos arquivos anuais, para dar código aos do portal |
| silver | `fornecedores_cnpj` | Um fornecedor PJ por linha, com o cadastro atual da Receita |
| silver | `socios_fornecedores` | Quadro societário atual das empresas fornecedoras |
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

## Regras de alerta

Cada regra é um modelo dbt em `dbt/models/gold/alertas/`, e a tabela `gold.alertas` reúne todas,
com uma explicação em português para cada caso. As regras olham só para pessoas jurídicas e
para despesas contratadas no mercado (ficam de fora folha, dívida, tributos, concessionárias e
repasses a entidades sem fins lucrativos).

| Regra | O que aponta | Gravidade |
|---|---|---|
| `fracionamento` | 3 ou mais dispensas para o mesmo fornecedor e tipo de despesa no ano, cada uma abaixo do limite de dispensa, mas que somadas passam dele (exceto entidades sem fins lucrativos) | média; alta acima de 3x o limite |
| `dispensa_no_limite` | Dispensa com valor entre 90% e 100% do limite (exceto entidades sem fins lucrativos) | baixa |
| `contratacao_direta_recorrente` | Fornecedor contratado sem licitação pelo mesmo órgão em 3 ou mais anos, somando R$ 500 mil ou mais | média |
| `concentracao_fornecedor` | Fornecedor com 60% ou mais do gasto de um tipo de despesa no órgão (gasto acima de R$ 1 milhão, 3 ou mais fornecedores) | baixa |
| `crescimento_atipico` | Tipo de despesa que triplicou em relação à média dos anos anteriores, com aumento de R$ 1 milhão ou mais | média |
| `fornecedor_salto` | Fornecedor que passa a receber R$ 500 mil ou mais num ano, depois de nunca ter passado de 10% disso | baixa; média se a maior parte foi sem licitação |
| `devolucao_convenio` | Devolução de R$ 50 mil ou mais de convênio ou transferência | média |
| `carona_outro_municipio` | Adesão a ata de registro de preços de outro município, a partir de R$ 100 mil | baixa |
| `empresa_recente` | Empresa aberta menos de 1 ano antes do primeiro empenho do ano, recebendo R$ 100 mil ou mais | média; alta com menos de 90 dias |
| `situacao_cadastral` | Empenho emitido depois de a empresa ficar suspensa, inapta, baixada ou nula na Receita | média; alta a partir de R$ 50 mil |
| `mei_acima_limite` | MEI que recebe do município mais que o faturamento máximo anual de um MEI (R$ 81 mil) | baixa; média acima do dobro |
| `capital_social_baixo` | Empresa que recebe R$ 500 mil ou mais no ano com capital social menor que 2% disso | baixa |
| `socios_em_comum` | Duas empresas com sócio em comum (ou uma sócia da outra) que receberam do mesmo órgão no mesmo ano | média |
| `contato_em_comum` | Duas empresas com o mesmo telefone, e-mail ou endereço que receberam do mesmo órgão no mesmo ano | baixa |

As regras com dados da Receita usam o cadastro **atual**, não o da época do empenho: a Receita
publica só a situação, o quadro societário e o período de MEI mais recentes. Os nomes de sócios
ficam fora das explicações, como manda a [política de privacidade](docs/privacidade.md). Consórcios de empresas ficam fora de `empresa_recente`,
`socios_em_comum` e `contato_em_comum`: são criados para um contrato e têm as consorciadas como
sócias.

Os limites de dispensa por ano estão em `dbt/seeds/limites_dispensa.csv`. A regra usa os
valores da Lei 14.133 em todos os anos; até 2023 a Lei 8.666 ainda podia ser usada, com limites
menores, então a regra é conservadora.

```bash
duckdb data/observatorio.duckdb -c "select gravidade, explicacao from gold.alertas order by valor desc limit 20"
```

## Coleta automática

O workflow `.github/workflows/coleta.yml` roda no GitHub Actions:

| Quando | O que coleta |
|---|---|
| Toda segunda, 6h | API do TCE (ano corrente) e os 2 últimos meses do portal |
| Todo dia 16, 7h | Também os arquivos anuais do TCE dos 2 últimos anos, o cadastro da Receita e o portal do ano inteiro |

Depois de coletar, monta a base com o dbt (o que já roda os testes) e escreve no resumo da
execução quantos alertas cada regra gerou. Para rodar na hora, use "Run workflow" na aba
Actions; marque "Coleta completa" para incluir tudo.

A bronze fica no cache do Actions entre as execuções, e não no repositório, porque tem nomes de
pessoas físicas. Se o cache expirar, a execução seguinte baixa de novo o que falta (a primeira
leva cerca de 2 horas).

## Desenvolvimento

```bash
uv run pytest
uv run ruff check . && uv run ruff format --check .
```

## Contato

Correções, manifestações de pessoas ou empresas citadas e sugestões: abra uma
[issue](https://github.com/beatrizvalfranco/observatorio-ubatuba/issues) ou escreva para
[ubatubaobservatorio@gmail.com](mailto:ubatubaobservatorio@gmail.com). Veja a
[política de privacidade](docs/privacidade.md).

## Licença

[MIT](LICENSE)
