# Política de privacidade

O Observatório Ubatuba trabalha só com dados públicos oficiais (TCE-SP, Portal da Transparência de
Ubatuba, Receita Federal). Mesmo públicos, alguns desses dados identificam pessoas. Esta política
diz o que o projeto publica e o que não publica.

## Princípios

1. **A finalidade é fiscalizar o gasto público.** O foco são as empresas que recebem dinheiro
   público e os órgãos que gastam. Ninguém é alvo por ter recebido um benefício, uma indenização
   ou um prêmio.
2. **Alerta é hipótese, não acusação.** Um alerta aponta um padrão que merece um olhar mais
   atento, explica por que foi gerado e aponta o documento público de origem. A gravidade indica
   a prioridade de checagem, não um grau de culpa. O projeto não usa palavras como "fraude" ou
   "desvio" nos alertas.
3. **Publicar só o necessário.** Se um dado pessoal não ajuda a fiscalizar o gasto, ele não é
   publicado.

A Lei Geral de Proteção de Dados permite tratar dados de acesso público, desde que de acordo com
a finalidade, a boa-fé e o interesse público que justificaram sua publicação (Lei 13.709/2018,
art. 7º, § 3º). As regras abaixo seguem essa ideia e as recomendações do guia de transparência
e proteção de dados da ANPD e da CGU.

## O que é publicado

| Dado | Como aparece |
|---|---|
| Empresas (CNPJ) | Nome, CNPJ, valores recebidos, histórico das despesas e alertas |
| MEI e empresário individual | Nome e CNPJ, **sem o CPF** que a Receita põe na razão social |
| Fornecedores pessoa física (beneficiários de auxílio, credores de processos judiciais, autônomos, servidores com diárias, premiados de editais) | **Só totais**, somados por tipo de despesa e órgão; nunca o nome |
| Sócios das empresas | **Não aparecem pelo nome.** Os alertas dizem só que há vínculo ("as duas empresas têm sócio em comum"), com link para a consulta oficial do CNPJ |
| CPF escrito no histórico de uma despesa | Mascarado como no Portal da Transparência federal: `***.456.789-**` |

## Onde essas regras são aplicadas

- **Repositório:** tem só o código. Os dados coletados não são commitados; na coleta automática
  eles ficam no cache privado do GitHub Actions.
- **Base:** a camada silver guarda os dados como vieram, para uso local. A camada gold, de onde
  saem os alertas e o que for publicado, já segue esta política (`dbt/macros/privacidade.sql`).
- **Testes:** o `dbt build` falha se algum alerta tiver CPF completo ou for sobre pessoa física
  (`dbt/tests/alertas_sem_dado_pessoal.sql`), ou se a gold tiver CPF completo
  (`dbt/tests/empenhos_sem_cpf.sql`).

Quem roda o projeto na própria máquina tem acesso aos dados como as fontes publicam, e é
responsável pelo uso que fizer deles.

## Correções e manifestações

Qualquer empresa ou pessoa citada pode pedir correção ou enviar uma manifestação:

- abrindo uma [issue no GitHub](https://github.com/beatrizvalfranco/observatorio-ubatuba/issues), ou
- por e-mail, sem precisar de conta: [ubatubaobservatorio@gmail.com](mailto:ubatubaobservatorio@gmail.com).

O projeto responde em até 10 dias úteis. Erros nos dados ou nas regras são corrigidos, e toda
correção fica registrada publicamente, com data e motivo. Uma manifestação sobre um alerta pode
ser publicada junto com ele, se a pessoa ou empresa quiser.

## Revisão

Esta política vale a partir de dezembro de 2026 e é revista sempre que o projeto passar a
publicar um dado novo.
