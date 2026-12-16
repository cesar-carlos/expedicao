# Setor de estoque e conferência

O usuário só opera itens do **próprio setor**. Item de outro setor entra só se o **usuário não tem setor** ou o **item não tem setor**.

A recusa é a mesma nos dois fluxos. O que muda é o campo do **usuário**.

```dart
AppHelper.setorPermitido(setorUsuario, setorItem)
```

Setor válido é **maior que zero**. `null` e `0` (default SQL) são “não definido”.

`true` se qualquer lado for indefinido, ou se os códigos definidos forem iguais. Recusa só com os **dois** `> 0` e diferentes.

Não usar `item != usuario` sozinho: `null != 5` e `0 != 5` recusam item sem setor.

| Fluxo | `setorUsuario` | `setorItem` |
| --- | --- | --- |
| Separação | `ProcessoExecutavelModel.codSetorEstoque` | `codSetorEstoque` do item |
| Conferência | `ProcessoExecutavelModel.codSetorConferencia` | `codSetorEstoque` do item |

O produto na view continua com `CodSetorEstoque`. Conferência **não** compara `codSetorEstoque` do usuário.

## Origem

| Quem | Campo JSON | Quem preenche | Indefinido (`null` ou `0`) |
| --- | --- | --- | --- |
| Usuário (separação) | `CodSetorEstoque` | `processo.executavel.select` → `ProcessoExecutavelService.executar` | Sem recorte |
| Usuário (conferência) | `CodSetorConferencia` | O mesmo processo | Sem recorte |
| Item a separar | `CodSetorEstoque` | `separar.item.consulta` na grade e `separar.item.select` nos lotes | Livre para qualquer usuário |
| Leitura exibida na separação | `CodSetorEstoque` | `separacao.item.consulta` | Livre para qualquer usuário |
| Item a conferir | `CodSetorEstoque` | `conferir.item.consulta` | Livre para qualquer usuário |
| Item já conferido no carrinho | — | `conferencia.item.consulta` **não** traz setor | Na exclusão, buscar o produto na lista a conferir |

O splash grava `ProcessoExecutavelModel` permanente. `UsuarioConsultaMoldel` tem os dois setores e **não** entra na recusa. `tipo.operacao.expedicao.select` tem `CodSetorConferencia` e também **não** entra.

Eventos do servidor que este coletor **não** emite: `separar.usuario.setor.consulta` / `select`, `setor.estoque.select`.

## Quando pode operar

| Usuário | Item | Resultado |
| --- | --- | --- |
| `null` | qualquer | Pode |
| `0` | qualquer | Pode. Zero não é setor |
| qualquer | `null` | Pode |
| qualquer | `0` | Pode. Zero não é setor |
| `5` | `5` | Pode |
| `5` | `7` | **Não** |

`AppHelper.setorDefinido(setor)` é `setor != null && setor > 0`. O JSON costuma vir `0` em vez de `null`.

## Onde o coletor aplica

| Ação | Dart | Dialog se recusar |
| --- | --- | --- |
| Bipar na separação | `SeparacaoController._addItemSeparacao` | *Produto fora do setor estoque!* / *Este produto não esta no seu setor de setor estoque!* |
| Excluir na separação | `SeparacaoController._onRemoveItemSeparacaoGrid` | *Não é possivel remover!* / *O produto não esta no seu setor estoque!* |
| Ícone da grade a separar | `SepararGridController.iconIndicator` | Ícone `ban` vermelho (não impede sozinho) |
| Registrar falta (modal do carrinho) | `FaltaEstoqueItemLookup` | *Este item não pertence ao setor do processo.* — bind só se usuário **e** produto tiverem `CodSetorEstoque` **> 0** |
| Bipar na conferência | `ConferenciaController._addItemConferencia` | *Produto fora do setor conferência!* / *Este produto não esta no seu setor de conferência!* — **TESTE: comentada. Só descomentar se for pedido explicitamente.** |
| Excluir na conferência | `ConferenciaController._onRemoveItemConferenciaGrid` | *Não é possivel remover!* / *O produto não esta no seu setor conferência!* — **TESTE: comentada. Só descomentar se for pedido explicitamente.** |
| Ícone da grade a conferir | `ConferirGridController.iconIndicator` | Ícone `ban` vermelho (não impede sozinho) — **TESTE: comentada. Só descomentar se for pedido explicitamente.** |

A lista da tela mostra **todos** os itens. A separação aplica a regra ao bipar, excluir, registrar falta e preparar os lotes do F7 e do F8.

## Lotes e consultas

- [Separar tudo](./separar-conferir-tudo.md) inclui todos os saldos positivos permitidos. [Reconferir tudo](./reconferir-tudo.md) remove as leituras físicas permitidas do estágio atual. Se houver setores diferentes, as demais linhas permanecem na grade. A identificação administrativa mantém o setor do operador do processo.
- Nos dois fluxos do [F11](./recuperar-carrinho.md#quantidade-recuperada), o servidor consulta o setor do operador em `CaixaOperador` na empresa e o setor do produto no pedido atual. O desktop envia a origem cancelada sem setor ou quantidades. Se os dois setores forem positivos e diferentes, o servidor mostra a sobra desse grupo em **Retirar**. Se nenhum grupo permitido tiver saldo, o desktop permite apenas fechar a prévia. Não há abertura nem início do documento.
- **Conferir tudo** na conferência mantém o fluxo anterior.
- `SepararGridController.getItensSort` / `itensSortSetor` usa `setorPermitido`. **Ninguém chama.** A tela mostra todos os itens.
- `separar.consulta`, `separar.item.consulta` e `conferir.item.consulta` **não** mandam o setor do usuário no `WHERE`. A grade vem completa.

Se o servidor filtrar `separar.consulta` por setor: `CodSetorEstoque =` vira `EXISTS` em `ItemSepararEstoque`. `LIKE` em `CodSetoresEstoque` (`STRING_AGG`) **não** entra nesse `EXISTS`. O servidor **ainda não** recusa esse `LIKE` — reescreve (regra 26). [Where](./where.md). [Proteções](./protecoes-servidor.md).

## Código

| Papel | Dart |
| --- | --- |
| Helper | `AppHelper.setorDefinido`, `AppHelper.setorPermitido` |
| Teste | `test/src/app/app_helper_grid_item_test.dart`, `test/src/model/falta_estoque_item_lookup_test.dart` |
| Processo | `ProcessoExecutavelModel.codSetorEstoque` / `codSetorConferencia` |
| Item a separar | `ExpedicaoSepararItemConsultaModel.codSetorEstoque` |
| Item no carrinho (separação) | `ExpedicaSeparacaoItemConsultaModel.codSetorEstoque` |
| Item a conferir | `ExpedicaoConferirItemConsultaModel.codSetorEstoque` |
| Scan / excluir | `separacao_controller.dart`, `conferencia_controller.dart` |
| Registrar falta | `FaltaEstoqueItemLookup` no modal; `CodSetorEstoqueUsuario` no Socket (`0` se o processo não tiver setor). Bind usuário × produto só se os dois forem `> 0` |
| Ícone | `SepararGridController`, `ConferirGridController` |

Páginas: [Separação](../separacao/separacao_estoque_documentation.md). Conferência: [conferência](../conferencia/README.md). Falta: [regras](../feature/falta-estoque/regras.md#setor-bind). Listen: [listen da situação](./listen-situacao.md). `Item`: [chave de Item](./item-chave.md).

## Teste manual

1. Separação, usuário **com** `CodSetorEstoque`, item **do mesmo** setor: bipar, separar, excluir. Registrar falta no carrinho também.
2. Separação, item **de outro** setor: bipar recusa. Excluir recusa. Ícone `ban`. Registrar falta recusa.
3. Separação, usuário **sem** setor (`null` ou `0`): bipar qualquer setor. Registrar falta também não recorta.
4. Na conferência, as verificações locais de setor estão comentadas. Os resultados de F7 e F8 descritos aqui são exclusivos da separação.
5. Na separação, testar um produto sem setor (`null` ou `0`) com operador setorizado. A bipagem, o registro de falta e os lotes permitem o produto.
6. Com dois setores no mesmo documento, usar F7 e conferir que só as pendências permitidas foram separadas. Repetir sem setor no usuário e verificar todos os saldos.
7. Misturar leituras de dois setores, produto sem setor e falta no mesmo carrinho. Após F8, confirmar que as SP de outro setor e as QE permaneceram. As leituras nos demais carrinhos continuam no total. Verificar também a atualização na outra sessão.

## Diagnóstico no desktop

Procure por `[SETOR]` no log. `AppSetorLog` registra os argumentos do processo, compara os setores com os dados da consulta do usuário na inicialização e resume os itens da grade de separação. `DIVERGE_ESTOQUE` e `DIVERGE_CONFERENCIA` indicam diferenças entre as duas fontes. Confira o setor do processo antes de investigar o cadastro do produto. O registro de diagnóstico não altera permissões. Oculte os dados do operador ao compartilhar o log.
