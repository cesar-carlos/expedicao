# Chave de `Item`

A tabela guarda `Item` e `ItemCarrinhoPercurso` com **5 dígitos** (`FORMAT(..., '00000')` no insert). A grade mostra `1`. São a mesma linha.

```dart
AppHelper.gridItemKey('00001')     // '1'   — só comparar na grade
AppHelper.sameGridItem('1', '00001') // true
AppHelper.itemSequenceKey('1')     // '00001' — select / delete / update / toJson
AppHelper.itemSequenceKey('')      // '00000' — solicita numeração ao servidor
```

| Uso | Helper | Se errar |
| --- | --- | --- |
| `addGrid` / `updateGrid` / `removeGrid` / `alreadyInGrid` | `sameGridItem` | Linha duplicada **ou** `updateGrid` não acha a linha |
| `QueryBuilder.equals('Item', …)` / `'ItemCarrinhoPercurso'` | `itemSequenceKey` | `select` vazio; mutação não grava |
| `toJson` / `fromConsulta` do DTO da **tabela** | `itemSequenceKey` | `DELETE … Item = '1'` não apaga `'00001'` |
| `fromJson` da **consulta** (view da grade) | `gridItemKey` | Grade compara `6` com `00006` e duplica |

Não usar `==` em `Item` vindo de consulta vs tabela. Não “consertar” com `allEvent: true` no listen: a mutação local é que tem de achar a linha.

## Onde o SQL gera a sequência

Na separação, o servidor gera a sequência de `ItemSeparacaoEstoque` por empresa e documento. A V000028 reserva o maior número de leitura física removida pelo F8 ou pela lixeira de SP. A próxima inclusão considera tanto os itens existentes como essa reserva. Se o F8 excluir `00003`, o novo F7 pode gerar `00004` mesmo que o último item visível seja `00002`.

A reserva cobre remoções registradas a partir da V28. A tentativa de inserir uma chave reservada gera `[50092]`. Ao esgotar `99999`, a inclusão falha com `[50091]`. O coletor nunca renumera leituras. Essa regra é específica de `ItemSeparacaoEstoque`.

`DELETE` / `UPDATE` comparam `Item = @Item` **sem** `CAST`. `'1'` ≠ `'00001'`.

## Fluxos deste coletor

### Excluir item (separação e conferência)

Revisão detalhada: [exclusão/cancelamento individual](./excluir-cancelar-item.md). Identificar a linha pela chave não resolve versão, vínculo de estágio ou saldo por unidade; o cancelamento CA é distinto do botão excluir.

Na separação, a [lixeira individual](./excluir-cancelar-item.md) consulta `separacao.item.consulta` pela empresa, separação e `Item` de cinco dígitos. Para remover uma SP, o serviço exige uma única linha igual à selecionada e setor permitido. Depois da confirmação, relê as grades e os totais. A exclusão de uma QE usa a versão da falta.

### Separar tudo e reconferir tudo

- **F7** envia os saldos por produto e unidade. O servidor numera as novas SP. O desktop confere o recibo e relê as novas leituras do estágio e da sessão.
- **F8** envia o `Item` de cada SP permitida em cinco dígitos. O `ItemCarrinhoPercurso` identifica o estágio no comando. O desktop compara as leituras exibidas antes da confirmação e as preservadas depois da resposta.
- Outras sessões recebem [um aviso por lote](./listen-situacao.md). A sessão de origem relê o estado após a resposta. Veja o [exemplo com dois carrinhos](../separacao/f7-f8-por-setor.md).
- Na [conferência](./leituras-conferencia.md), a lixeira e o F8 identificam a leitura original com cinco dígitos. O servidor mantém o item como CA.

### Cancelar carrinho

O [cancelamento de separação](./cancelamento-carrinho.md) identifica o estágio por empresa, documento, carrinho, percurso e `ItemCarrinhoPercurso`. Cada falta confirmada usa seu próprio `ItemMarca`. O [agrupamento de conferência](./agrupar-carrinho.md) usa chaves próprias para o estágio e o vínculo.

## Itens ao reabrir o carrinho de separação

Ao recarregar a grade ou listar os itens do estágio selecionado, `pertenceAoEstagio` exige a mesma empresa e o mesmo percurso. Dentro desse percurso, aceita o item cujo `ItemCarrinhoPercurso` equivale ao `Item` do estágio (`1` e `00001` são equivalentes). Uma sequência presente e diferente exclui a leitura. Só quando a sequência está ausente ou é `0` a grade usa o `CodCarrinho` positivo como alternativa. O F8 exige a correspondência exata do estágio.

## Código

| Papel | Dart |
| --- | --- |
| Helpers | `lib/src/app/app_helper.dart` |
| Teste | `test/src/app/app_helper_grid_item_test.dart` |
| DTO tabela separação | `ExpedicaoSeparacaoItemModel` `fromJson` / `toJson` / `fromConsulta` |
| DTO tabela conferência | `ExpedicaoConferenciaItemModel`, `ExpedicaoConferirItemModel` |
| Consulta da grade | `ExpedicaSeparacaoItemConsultaModel.fromJson`, `ExpedicaConferenciaItemConsultaModel.fromJson` (`gridItemKey` em `Item`) |

Listen e `allEvent`: [listen da situação](./listen-situacao.md). `WHERE`: [where](./where.md). Setor: [setor de estoque](./setor-estoque.md).

## Teste manual

1. Bipar um item, excluir, fechar e abrir o carrinho: a linha **não** volta.
2. Separar tudo: Qtd. Separada e a grade do carrinho mudam **sem** fechar o app. O mesmo em Conferir tudo.
3. Ao reconferir tudo na separação, verifique se saíram apenas as SP permitidas do estágio e se as demais leituras e as marcas `QE` foram preservadas.
4. Cancelar um carrinho com itens: reabrir não traz os itens no estágio cancelado.
