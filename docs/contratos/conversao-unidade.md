# Conversão de unidade

O bip no carrinho (separação e conferência) usa a conversão cadastrada em `ConversaoUnidadeMedida`. A coluna no banco é **`Codigo`**, não `CodigoBarras`.

A conversão do código de barras é aplicada na bipagem individual. O [F7 da separação](./separar-conferir-tudo.md) calcula o saldo na unidade do pedido com quatro casas decimais. O [F8](./reconferir-tudo.md) compara a unidade e a quantidade originais de cada leitura. Os dois recusam unidades divergentes ou mais de uma linha do mesmo produto no pedido. A ação Conferir tudo da conferência tem fluxo próprio.

## Coluna no banco vs campo no app

| Camada | Nome |
| --- | --- |
| Tabela `ConversaoUnidadeMedida` | `Codigo` |
| SQL da view (`cum.Codigo AS CodigoBarras`) | `CodigoBarras` |
| JSON | `CodigoBarras` (às vezes `Codigo`) |
| Dart | `codigoBarras` |

`AppHelper.conversaoCodigo(json)` lê `CodigoBarras` ou `Codigo` e faz `trim`. Comparar com `AppHelper.sameBarCode` (ignora espaço nas pontas — `CHAR` no SQL).

A view manda **duas famílias** de linha:

| Linha | Origem | `UnidadeMedidaPadrao` | `codigoBarras` | Fator |
| --- | --- | --- | --- | --- |
| Padrão | `Produto` | `S` | `Produto.CodigoBarras1` | `1`, tipo `M` |
| Conversão | `ConversaoUnidadeMedida` | `N` | `ConversaoUnidadeMedida.Codigo` | `TipoFatorConversao` + `FatorConversao` |

SQL: `src/sql/expedicao/expedicao.item.separar.unidade.medida.consulta.sql` e `…conferir.unidade.medida.consulta.sql` no servidor.

## Modelos neste app

| Modelo | Arquivo | Evento |
| --- | --- | --- |
| `ExpedicaoSepararItemUnidadeMedidaConsultaModel` | `lib/src/model/expedicao_separar_item_unidade_medida_consulta_model.dart` | `separar.item.unidade.medida.consulta` |
| `ExpedicaoConferirItemUnidadeMedidaConsultaModel` | `lib/src/model/expedicao_conferir_item_unidade_medida_consulta_model.dart` | `conferir.item.unidade.medida.consulta` |
| `EstoqueProdutoConversaoUnidadeConsultaModel` | `lib/src/model/estoque_produto_conversao_unidade_consulta_model.dart` | `produto.conversao.unidade.consulta` |

O bip do carrinho **não** usa `produto.conversao.unidade.consulta`. Esse evento é lookup avulso de estoque (`Where` na coluna `Codigo`).

## Carga — documento inteiro, páginas de 500, memória

Não filtra por carrinho. `CodEmpresa` + documento (`CodSepararEstoque` ou `CodConferir`). A view não tem `CodCarrinho`.

`allRows(thenBy: ['ItemUnidadeMedida'])` busca **500** por vez e junta. Sem `Pagination` o servidor devolve tudo num payload (`KEEP_EVERY_UNIT_ROW`). [Paginação](./paginacao.md).

O resultado inteiro fica em `_itemUnids` no grid controller.

| Fluxo | Quando busca | Onde guarda | Reuso |
| --- | --- | --- | --- |
| Separação | Tela inicial (`SepararController._fillGridSepararItens`) | `SepararGridController._itemUnids` | O carrinho **reusa**. Não busca de novo |
| Conferência | Ao abrir o carrinho (`ConferenciaController.onReady`) | `ConferirGridController._itemUnids` da janela | Busca de novo, ainda o **conferir inteiro** |

Na conferência a carga termina **antes** do foco no scan.

## Bip

Não usar `AppHelper.isBarCode` (tamanho > 6) para decidir se é conversão. `Codigo` pode ser curto (`43174`).

### Precisão da separação

O campo Quantidade e o atalho aceitam até 14 dígitos inteiros e quatro casas decimais. A bipagem preserva o texto e calcula em unidades de 0,0001. O fator decimal original é aplicado como fração com inteiros de precisão arbitrária. Se o resultado exigir arredondamento, exceder o limite ou o fator for inválido, a leitura é recusada antes do envio. Por exemplo, 1 dividido por 3 exige revisão e 0,3 dividido por 0,1 produz 3,0000.

A leitura SP envia `Quantidade` textual com quatro casas. A grade soma a leitura confirmada em escala inteira. Se houver produto repetido ou a linha mudar durante a operação, o coletor relê a demanda. O F9 sugere o saldo exato da linha e valida o total pelo contexto do servidor.

### Atalho `quantidade*codigo`

No leitor do carrinho (separação e conferência) o operador pode digitar `5*12345` ou `5*codigoDeBarras`. `AppScanQuantidade.parse` separa **antes** da busca. A quantidade `5` segue as validações do processo. Na separação, o leitor verifica setor e saldo da linha, incluindo a falta. Na [conferência](../conferencia/README.md), o servidor valida a responsabilidade pelo documento. Sem `*`, o campo Quantidade continua valendo. Com `*`, o atalho vence o campo.

Não vale em separar/conferir tudo, agrupar carrinho nem no F9. Esquerda que não é quantidade (`ABC*123`) permanece código inteiro.

## Busca no leitor

1. O leitor separa a quantidade do código. A busca por conversão em `findUnidadeByCodigo` dá preferência à unidade com `UnidadeMedidaPadrao != 'S'`.
2. Se houver conversão, a grade procura pelo produto associado. Sem conversão, procura por `CodigoBarras` ou `CodigoBarras2`. Sem correspondência nas barras, tenta o código numérico do produto.
3. Para validar o saldo, use a quantidade convertida. O tipo `M` multiplica pelo fator. Os demais tipos dividem pelo fator.

## Mesmo produto em várias linhas

Na **separação**, `SepararGridController.linhaParaScan(codigo, quantidadeEscala4)` prioriza a linha selecionada se o setor permitir e o saldo comportar toda a leitura. Caso contrário, procura a primeira permitida com saldo suficiente. Se nenhuma atender, o controller ainda valida setor e limite antes de gravar. Uma leitura não divide a quantidade entre linhas.

O saldo de cada linha é `Quantidade − QuantidadeSeparacao − QuantidadeFaltaEstoque`. Por exemplo, se a primeira pede 5 e tem 3 físicas e 2 de falta, seu saldo é zero. Se a segunda pede 4 e tem 1 física e nenhuma falta, ela aceita uma leitura de até 3.

A linha destacada orienta o operador. A leitura `SP` identifica produto e unidade. A gravação no servidor exige uma única linha de pedido para o produto, mesmo que a grade encontre uma candidata.

Na **conferência**, `ConferirGridController.linhaParaScan(codigo)` exige uma linha inequívoca. Com várias unidades do mesmo produto, o código da unidade identifica a linha correspondente. A conversão só é necessária quando a unidade lida difere da unidade da demanda. O resultado deve ser exato em quatro casas. O atalho de quantidade segue a mesma ordem de busca de código nos dois processos.

Veja também o [roteiro de validação](../validacao-windows.md) e as [regras de falta](../feature/falta-estoque/regras.md).
