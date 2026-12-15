# Salvar carrinho na conferência

O F10 da grade e o F12 dentro do carrinho usam o mesmo serviço. O F12 da tela principal fecha o documento. Atualize servidor e coletores em conjunto e aplique a migração V000022 do servidor antes de usar o novo comando. Referência no servidor em `docs/socket/salvamento-conferencia.md`.

## Envio e recibo

O coletor aguarda o fim das leituras, bloqueia confirmações simultâneas e verifica operador, cadastro e demanda do percurso. Para salvar o carrinho de outro operador, consulta `SalvaCarrinhoOutroUsuario` na empresa do documento. O [cancelamento](./cancelamento-conferencia.md) exige permissão de exclusão. Preserva as leituras ativas do estágio CO exato antes de abrir a confirmação. Após a confirmação, verifica o último uso e envia uma única `Mutation` em `conferencia.carrinho.salvar`, com a sessão do socket.

- Um objeto com `CodEmpresa`, `CodConferir`, `CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`, `Operacao` (UUID v4) e `Itens`.
- De 1 a 1500 leituras CO, sem dividir o lote. Cada uma preserva `Item`, `CodProduto`, `CodUnidadeMedida`, `Quantidade` positiva com até quatro casas, `CodConferente` e `SessionId` original. Os números de item e estágio têm cinco dígitos e são diferentes de zero. O item da demanda SE não identifica o CO.
- O servidor confirma cadastro, estágio, leituras FN, totais e registro da operação na mesma transação. O recibo contém a chave completa do comando, inclusive o UUID, sem `Itens`, e acrescenta `Situacao` igual a `CONFERIDO` e `ItensFinalizados` igual ao número de leituras.
- O primeiro commit emite `conferencia.carrinho.salvar.listen`. As outras sessões do documento atualizam as grades e os modais abertos. A sessão de origem valida o recibo e relê os dados. Repetir o mesmo comando e UUID no servidor retorna o recibo original sem novo aviso.

## Interrupção e diagnóstico

Não há reenvio automático nem alternativa por CRUD. Após conflito, timeout ou desconexão, o coletor solicita releitura e revisão. Na perda de resposta, o coletor conserva em memória a lista confirmada e verifica se o estado original permanece integral ou se o operador finalizou todas as leituras. Com recibo válido exige finalização integral. Compara as chaves, autor, sessão, produto, unidade e quantidade de cada leitura. Uma divergência mantém o bloqueio. A verificação em memória não sobrevive ao encerramento do aplicativo.

Ao abrir ou reconectar, o coletor também verifica o histórico, o cadastro, o percurso, os vínculos e a situação das leituras. CO em `CONFERIDO` ou `AGRUPADO` exige data de finalização e pelo menos uma leitura ativa, todas FN. Leituras CA não contam. Uma leitura ativa sem estágio, um estado parcial antigo ou cadastro incompatível exigem revisão no servidor. Registre empresa, documento, carrinho, percurso e item do CO para diagnóstico. Não exclua leituras nem altere o cadastro manualmente para liberar a grade.

Antes do F12 do documento, o desktop repete as verificações e rejeita estágios abertos ou ausentes. O desktop envia apenas `conferir.update` com `Situacao` igual a `CONFERIDO`. O servidor confere as leituras FN e as quantidades por carrinho, produto e unidade. Documento e percurso SE fecham na mesma transação. O desktop relê os dois antes de indicar sucesso. Se perder a resposta, exige que ambos permaneçam abertos ou ambos estejam fechados. Não envia `carrinho.percurso.update` complementar.

[Testes de salvamento e reconexão](../../test/src/service/salvamento_conferencia_test.dart) · [Validação dos estágios](../../test/src/service/carrinho_recovery_validation_test.dart)
