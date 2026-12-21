# Paginação

As consultas de lista **não** devolvem a tabela inteira. O SQL em `src/sql/` do servidor não usa `TOP` para cortar a lista. O corte entra no helper:

```sql
ORDER BY ... OFFSET @__pg_offset ROWS FETCH NEXT @__pg_limit ROWS ONLY
```

Sem `OrderBy` do cliente, a ordenação fica `ORDER BY (SELECT NULL)`, porque o SQL Server recusa `OFFSET/FETCH` sem ordem. Os `TOP 1` que existem no SQL pegam um carrinho ou um percurso ligado ao registro. Eles não limitam a lista.

Em `separar.consulta` o `STRING_AGG` de setor/usuário fica em `OUTER APPLY` **depois** da base paginada. Este desktop não depende disso (não filtra a lista por setor). O helper prefixa `SET LOCK_TIMEOUT` no `SELECT` (padrão 5 s). O teto de `LIMIT` explícito **não** muda.

## Constantes do servidor

| Constante | Valor | Uso |
| --- | --- | --- |
| `DEFAULT_PAGE_LIMIT` | 1500 | Página quando o pedido **não** manda `LIMIT` |
| `MAX_PAGE_LIMIT` | 1500 | Teto só do padrão e do refresh interno |
| `SQL_INT_MAX` | 2147483647 | Teto técnico de um `LIMIT` explícito |

Regras:

- Sem `LIMIT` → 1500.
- `LIMIT` 0 → 1.
- `LIMIT` inválido → 1500.
- `LIMIT` explícito do cliente **não** é cortado em 1500. Cortar num teto **ainda não** está ligado ([proteções](./protecoes-servidor.md)).
- `OFFSET` ausente → 0.
- `PAGE` ausente → 1. O helper de consulta usa `OFFSET`/`LIMIT`; `PAGE` é metadado.

## O que este coletor manda

`Pagination.toQueryString()`:

```text
LIMIT=500&OFFSET=0&PAGE=1
```

`QueryBuilder.paginate(limit:, offset:, page:)` grava o objeto. `buildPagination()` devolve a query string. Se ninguém chamou `.paginate()`, a string é vazia e `queryMapped` **omite** o campo. O servidor então aplica 1500.

Padrão do `QueryBuilder.paginate` em Dart é `limit: 10`. Não confundir com o 1500 do servidor: 10 só vale se o serviço chamar `.paginate()` sem argumento.

`QueryBuilder.allRows()` busca páginas de **500** (`Pagination.fetchPageSize`) até receber uma página menor. O campo padrão de ordenação é `Item`. Antes de usá-lo, confira as colunas expostas pela consulta SQL. Se a projeção usar outros nomes, informe `orderField` e os critérios de desempate em `thenBy`.

`Pagination.create` no Dart usa `limit: 50` — outro padrão local, só se o código chamar essa factory.

Entre `.paginate()` e `.allRows()`, prevalece a última chamada: página explícita desliga a coleta de todas as páginas; `allRows()` limpa a paginação explícita anterior. A ordenação já definida é preservada.

`queryMapped` copia o builder e os valores dos filtros antes de iniciar a consulta. Alterar o builder ou a lista usada em um filtro durante a espera não muda as páginas seguintes. Todas as páginas devem usar o mesmo socket e a mesma sessão; se a conexão mudar, o cliente interrompe a coleta com erro e não entrega o resultado parcial como lista completa.

Isso não oferece um snapshot transacional do banco: inserções ou exclusões concorrentes podem deslocar linhas entre páginas por `OFFSET`, mesmo na mesma sessão. A recuperação de conexão relê o documento e repete a leitura quando recebe mudanças durante o carregamento; o contrato do servidor não garante isolamento entre páginas.

### Onde o coletor manda página explícita hoje

| Chamada | Limit | Motivo |
| --- | --- | --- |
| `itensSaparar` / `itensSeparacao` / `itensConferir` / `itensConferencia` | `allRows()` em páginas de 500 | Documento grande sem cortar em 1500 nem travar a fila |
| Unidade de medida (`itensSapararUnidades` / `itensConferirUnidades`) | `allRows(thenBy: ItemUnidadeMedida)` | Documento inteiro (sem `CodCarrinho`). Sem página o servidor devolve tudo num payload; com `allRows` busca 500 a 500, junta e guarda em `_itemUnids`. [Conversão](./conversao-unidade.md) |
| Listas de item do documento (`addAll`, cancelar/remover, armazenar, conferir da separação) | `allRows()` | Mesmo risco de corte em 1500 |
| [F4 da conferência](./consultas.md#f4-da-conferência) e grade de carrinhos | `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` | A consulta individual inclui o filtro de carrinho e rejeita ambiguidade após a leitura de todas as páginas. |
| [Agrupamento](./agrupar-carrinho.md) | `ItemCarrinhoPercurso` na consulta | A tabela física do vínculo tem `Item`. A consulta expõe esse campo como `ItemAgrupamento`. |
| Estágio — view e tabela (`carrinhosPercurso`, cancelar/editar/recuperar, `_liberarCarrinhos`) | `allRows()` / `withAllRows(CodCarrinhoPercurso, Item)` | Grade e linha de gravação sem cortar em 1500 |
| Wrappers (`CarrinhoService`, `CarrinhoPercursoServices`, `CarrinhoPercursoEstagioServices`, `consulta` do agrupar) | `withAllRows()` | Clona o builder para não vazar `OrderBy` quando o mesmo `QueryBuilder` vai para outra tabela |
| Cadastro e consulta de carrinhos pelo `CarrinhoService` | `withAllRows(orderField: 'CodCarrinho')` | Preserva paginação explícita. |
| Lookup (processo `paginate(limit: 1)`, usuário, produto, cabeçalho) | uma página, ou omite | `allRows` no repositório puxa a tabela inteira e estoura o teto de 200 páginas |

### Unidade de medida

No servidor, `KEEP_EVERY_UNIT_ROW` tira o `OFFSET/FETCH` da unidade de medida do item **somente** quando o cliente **não** manda página. Sem página, um documento grande manda todas as conversões de uma vez e trava a fila.

Este coletor manda `Pagination` via `allRows()`, com `OrderBy` em `Item, ItemUnidadeMedida`. Aí o `KEEP_EVERY_UNIT_ROW` não vale, o `OFFSET/FETCH` corta em 500, e o socket junta as páginas até a lista acabar. O segundo campo evita pular linha quando o mesmo `Item` tem várias conversões.

Eventos:

- `separar.item.unidade.medida.consulta`
- `conferir.item.unidade.medida.consulta`

Não chamar `.paginate()` sozinho nesses eventos: uma página isolada corta conversões no meio do item.

O `Where` é o documento (`CodSepararEstoque` / `CodConferir`), não o carrinho. Depois de juntar as páginas a lista fica em memória (`_itemUnids`). Separação carrega na tela inicial e o carrinho reusa; conferência busca ao abrir o carrinho.

## Janela do carrinho (regra 14)

A janela de conferência deve mandar `CodCarrinho` no `WHERE` de:

- `conferir.item.consulta`
- `conferencia.item.consulta`

Sem o filtro, a página de 1500 pode cortar o carrinho aberto. Filtrar só na memória perde item.

`ConferirConsultaServices.itensConferir` / `itensConferencia` já aceitam `codCarrinho`. Na tela do carrinho, passar o código. `ItemConferir` **não** tem essa coluna — ela vem do join com o estágio da **separação**.

## Refresh depois de gravar

Insert, update e delete no servidor **não** recarregam a lista inteira. O coletor deve atualizar pelo `*.listen` (quantidade do item, estágio) em vez de consultar de novo a view completa.

| Leitura no refresh do servidor | Linhas por chave |
| --- | --- |
| Separar e conferir | 2 |
| Carrinho, usuário e estágio do percurso | 5 |
| Itens da conferência | 5, ou 20 na leitura do item a conferir |
| Itens a separar | 20 na consulta; 5 na atualização de quantidade |
| Itens já separados | 5 |

## Escuta periódica

`separar.consulta.listen` **não** usa 1500. Padrão 20, `SEPARAR_LISTEN_LIMIT` entre 1 e 500. Este desktop não pede essa página e **não** dispara `separar.consulta` no tick do listen. [Proteções](./protecoes-servidor.md).

## HTTP

Query `Page`, `Offset`, `Limit` — as mesmas constantes. [Consulta HTTP](./consulta-http.md).
