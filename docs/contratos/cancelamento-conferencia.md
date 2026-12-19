# Cancelamento do carrinho na conferência

O botão da grade e a tecla Delete chamam a mesma operação. O servidor precisa da migração V000024. O cancelamento mantém o documento aberto e devolve o carrinho à lista de disponíveis para conferir.

## Confirmação

O desktop bloqueia outro acionamento antes das consultas. Confere empresa, operador, documento, cadastro em `EM CONFERENCIA` e estágio CO em `CONFERINDO`. Somente o autor da abertura ou um operador com `ExcluiCarrinhoOutroUsuario = S` na empresa pode cancelar. O servidor valida também percurso, último uso, vínculos e permissões sob trava.

A confirmação identifica o carrinho, o percurso e o estágio. Mostra quantas leituras ativas serão canceladas ou informa que não há leituras. O carrinho poderá ser conferido novamente. O pedido usa a lista preservada antes do diálogo, que pode estar vazia ou parcial. Se outra sessão alterar as leituras, o servidor recusa a lista desatualizada.

## Transação e recibo

O canal `conferencia.carrinho.cancelar` recebe um objeto na lista `Mutation`, no mesmo formato do [F10](./salvamento-conferencia.md). Inclui `CodEmpresa`, `CodConferir`, `CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`, `Operacao` (UUID v4 por confirmação) e `Itens` (0 a 99.999 leituras CO em até 8 MiB, sem dividir). A sessão atual identifica o envio. Cada leitura preserva seu próprio autor e sessão.

A transação grava auditoria CP com motivo 1, estágio `CANCELADA`, cadastro `SEPARADO`, leituras `CA` e quantidade conferida zero na demanda desse carrinho. O recibo devolve a mesma identidade, inclusive o UUID, substitui `Itens` por `ItensCancelados` e inclui `Situacao` igual a `CANCELADA`. Somente a primeira gravação emite `conferencia.carrinho.cancelar.listen`. As outras sessões do documento releem as grades e os modais abertos. Um carrinho cancelado fica em modo de consulta.

## Queda de conexão

O coletor nunca repete o comando automaticamente nem complementa a gravação via CRUD. Após conflito ou falha, solicita releitura. Se perder a resposta, compara o estado com a lista confirmada em memória. Aceita o estágio original aberto sem CP e com todas as leituras originais, ou o cancelamento integral pelo operador. Com recibo válido, exige o cancelamento integral.

A conferência verifica o último uso, o cadastro, a auditoria CP única pelo percurso e item originais, o autor da finalização, as leituras canceladas e os totais zerados. Divergência mantém o bloqueio. Reiniciar o aplicativo descarta a lista em memória. Na abertura e reconexão, a validação geral ainda verifica cadastro, histórico, vínculos, leituras e auditoria de estágios CO abertos e cancelados. Em caso de bloqueio, registre empresa, conferência, carrinho, percurso e item e solicite revisão no servidor.

[Testes de cancelamento e recuperação](../../test/src/service/salvamento_conferencia_test.dart)
