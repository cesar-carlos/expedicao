# Conferência

Não há um guia de páginas paralelo ao de [separação](../separacao/separacao_estoque_documentation.md). Regras deste coletor que valem na conferência:

1. [Setor](../contratos/setor-estoque.md) — usuário `CodSetorConferencia`, item `CodSetorEstoque`; `null` ou `0` em qualquer lado libera. **TESTE: validações de setor de conferência comentadas (scan, excluir, ícone). Só descomentar se for pedido explicitamente.**
2. [Listen da situação](../contratos/listen-situacao.md) — insert/quantidade `allEvent: false`; faixa `allEvent: true`. Emergência: [proteções](../contratos/protecoes-servidor.md) (`allEvent: true`, na conexão)
3. [Chave de Item](../contratos/item-chave.md) — `'00001'` na tabela, `'1'` na grade; excluir e conferir tudo
4. [Consultas](../contratos/consultas.md) — `conferir.item.consulta` e `conferencia.item.consulta` exigem `CodCarrinho`
5. [Conversão de unidade](../contratos/conversao-unidade.md) — bip em `ConversaoUnidadeMedida.Codigo`; atalho `X*codigo` no leitor (as mesmas regras de quantidade); carga do conferir inteiro ao abrir o carrinho
6. [Agrupar carrinho](../contratos/agrupar-carrinho.md) — F6 destino `CONFERIDO` / F7 assistente; origem vira `AGRUPADO` e o cadastro `LIBERADO`
7. [Modais](../contratos/modais.md) — não usar `Get.back()` no overlay de carregamento
8. [Conferir tudo / separar tudo](../contratos/separar-conferir-tudo.md) — revisão de saldo com linhas repetidas, unidades e escopos SE/CO; achados ainda não corrigidos
9. [Reconferir tudo](../contratos/reconferir-tudo.md) — exclusão física, falha parcial e recomposição dos saldos; achados ainda não corrigidos
10. [Excluir/cancelar item](../contratos/excluir-cancelar-item.md) — exclusão na UI, CA nos serviços, seleção antiga e falhas posteriores ao DML

Não há **Recuperar Carrinho** / **Recuperar Itens** na conferência. [Recuperar](../contratos/recuperar-carrinho.md) é só da separação. Agrupar é só da conferência.

Falta de estoque **não** entra na conferência: só o físico (`FN`/`SP`). Marca `QE` e `separacao.falta.registro` ficam na [feature](../feature/falta-estoque/README.md); não inventar scan das unidades faltantes.

Código: `lib/src/pages/conferir/`, `lib/src/pages/conferencia/`.
