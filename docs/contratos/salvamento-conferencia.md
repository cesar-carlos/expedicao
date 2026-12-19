# Salvar carrinho na conferência

O F10 da grade e o F12 dentro do carrinho usam o mesmo serviço. O F12 da tela principal fecha o documento. Atualize servidor e coletores em conjunto e aplique a migração V000022 do servidor antes de usar o novo comando. Referência no servidor em `docs/socket/salvamento-conferencia.md`.

## Envio e recibo

Antes de salvar, confira o número do carrinho, o percurso e o estágio. A confirmação mostra quantas leituras ativas serão salvas e avisa que o carrinho ficará em modo de consulta. Cada leitura conta uma vez, independentemente da quantidade de unidades. Sem leituras, o coletor bloqueia o salvamento antes de abrir a confirmação.

O coletor aguarda o fim das leituras, bloqueia confirmações simultâneas e verifica operador, cadastro e demanda do percurso. Para salvar o carrinho de outro operador, consulta `SalvaCarrinhoOutroUsuario` na empresa do documento. O [cancelamento](./cancelamento-conferencia.md) exige permissão de exclusão. Preserva as leituras ativas do estágio CO exato antes de abrir a confirmação. Após a confirmação, verifica o último uso e envia uma única `Mutation` em `conferencia.carrinho.salvar`, com a sessão do socket.

- Um objeto com `CodEmpresa`, `CodConferir`, `CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`, `Operacao` (UUID v4) e `Itens`.
- De 1 a 99.999 leituras CO em até 8 MiB, sem dividir o lote. Cada uma preserva `Item`, `CodProduto`, `CodUnidadeMedida`, `Quantidade` textual positiva com quatro casas, `CodConferente` e `SessionId` original. Os números de item e estágio têm cinco dígitos e são diferentes de zero. O item da demanda SE não identifica o CO.
- O servidor confirma cadastro, estágio, leituras FN, totais e registro da operação na mesma transação. O recibo contém a chave completa do comando, inclusive o UUID, sem `Itens`, e acrescenta `Situacao` igual a `CONFERIDO` e `ItensFinalizados` igual ao número de leituras.
- O primeiro commit emite `conferencia.carrinho.salvar.listen`. As outras sessões do documento atualizam as grades e os modais abertos. A sessão de origem valida o recibo e relê os dados. Repetir o mesmo comando e UUID no servidor retorna o recibo original sem novo aviso.

## Interrupção e diagnóstico

Não há reenvio automático nem alternativa por CRUD. Após conflito, timeout ou desconexão, o coletor solicita releitura e revisão. Na perda de resposta, o coletor conserva em memória a lista confirmada e verifica se o estado original permanece integral ou se o operador finalizou todas as leituras. Com recibo válido exige finalização integral. Compara as chaves, autor, sessão, produto, unidade e quantidade de cada leitura. Uma divergência mantém o bloqueio. A verificação em memória não sobrevive ao encerramento do aplicativo.

Ao abrir ou reconectar, o coletor também verifica o histórico, o cadastro, o percurso, os vínculos e a situação das leituras. CO em `CONFERIDO` ou `AGRUPADO` exige data de finalização e pelo menos uma leitura ativa, todas FN. Leituras CA não contam. Uma leitura ativa sem estágio, um estado parcial antigo ou cadastro incompatível exigem revisão no servidor. Registre empresa, documento, carrinho, percurso e item do CO para diagnóstico. Não exclua leituras nem altere o cadastro manualmente para liberar a grade.

O [F12 do documento](./finalizacao-conferencia.md) usa `conferencia.finalizar` e consulta o recibo persistente em caso de resposta perdida.

[Testes de salvamento e reconexão](../../test/src/service/salvamento_conferencia_test.dart) · [Validação dos estágios](../../test/src/service/carrinho_recovery_validation_test.dart)
