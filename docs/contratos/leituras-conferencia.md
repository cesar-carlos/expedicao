# Leituras e observações de conferência

Atualize todas as instâncias do servidor e confirme a migração V000053 antes de usar este desktop. O ERP controla a fila e a transferência de responsabilidade. Consulte [responsabilidade e pausa](../conferencia/README.md).

## Leituras

[LeituraConferencia](../../lib/src/service/leitura_conferencia.dart) envia `conferencia.item.registrar` com `Session` do socket atual, `ResponseIn` e uma única linha em `Mutation`.

- A linha contém `CodEmpresa`, `CodConferir`, `CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso` do CO em cinco dígitos, `CodUsuario`, `Operacao` UUID v4 por confirmação, `Acao` e `Itens`.
- Em `BIPAR`, cada item tem `CodProduto`, `CodUnidadeMedida` e `Quantidade` textual positiva com até 14 inteiros e exatamente quatro decimais. O F7 envia os saldos positivos do carrinho em uma transação. Uma combinação repetida de produto e unidade na demanda impede a operação.
- Em `EXCLUIR`, a lixeira e o F8 incluem também `Item` da leitura em cinco dígitos, `CodConferente` e `SessionId` originais. O servidor preserva CA e recalcula os totais. O coletor ignora CA no saldo e nas confirmações.
- O lote comporta de 1 a 99.999 leituras, sujeito ao limite de 8 MiB do pacote Socket.IO. O coletor verifica o tamanho com o canal de resolução e não divide o lote.
- O recibo e o aviso `conferencia.item.registrar.listen` repetem a chave, o operador, o UUID e a ação. No lugar de `Itens` vem `Aplicada` verdadeira. A origem relê as grades após o recibo. Outras sessões do documento fazem a releitura ao receber o aviso. A demanda identifica o estágio SE e as leituras identificam o estágio CO. Compare por carrinho, percurso, produto e unidade.

## Queda ou resposta divergente

Antes do envio, o desktop grava o comando em arquivo `.co` na pasta de pendências do usuário, separado por servidor, empresa, conferência e operador. Preserve o arquivo se houver falha. Ao reabrir o documento ou recuperar a conexão, o coletor usa exclusivamente `conferencia.item.registrar.resolver` com o comando original e a sessão atual.

O servidor confirma o UUID aplicado ou encerra a tentativa ausente com `Aplicada` falsa. Nesse caso uma mensagem atrasada não pode aplicar a operação. O coletor relê e valida as telas após a decisão. A próxima tentativa de gravação informa o resultado e exige revisão do físico e da grade. Uma falha de resolução mantém o bloqueio. Não há reenvio automático nem gravação complementar por CRUD.

## Histórico e observação

O F5 usa `conferencia.observacao` em EM CONFERENCIA ou EM ANDAMENTO. A linha única contém `CodEmpresa`, `CodConferir`, `CodUsuario`, `Historico` (até 50 caracteres) e `Observacao` (até 2001). Os textos admitem vazio. O retorno repete os cinco campos. O aviso de documento continua em `conferir.update.listen`. Após uma queda, consulte os textos atuais antes de editar novamente.
