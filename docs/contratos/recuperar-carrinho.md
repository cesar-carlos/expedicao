# Recuperar carrinho e itens

O F11 da separação exige documento `SEPARANDO`, um único percurso `SE` em `EM SEPARACAO` e cadastro ativo. Vale também para documentos OB e CP. A conferência não oferece F11.

| Tela | Cadastro | Origem cancelada | Comando |
| --- | --- | --- | --- |
| Inicial | `LIBERADO` | Último uso | `separacao.carrinho.recuperar` abre o estágio e insere os grupos na mesma transação |
| Carrinho | `EM SEPARACAO` | Penúltimo uso | `separacao.carrinho.recuperar.itens` insere no último estágio, já em `SEPARANDO` |

A origem deve estar `CANCELADA` e pertencer ao mesmo carrinho, empresa e documento de separação. O percurso de origem pode ser diferente. O desktop lê o histórico completo por data e hora de início. No mesmo percurso desempata pelo item numérico. Entre percursos, bloqueia empate que afete uma posição necessária à operação. Um estágio aberto anterior ao último continua inválido.

## Pedido e recibo

`PercursoSeparacao.recuperar` confere o cadastro, o histórico e, no carrinho aberto, a chave, o estágio e o autor da seleção. `AberturaCarrinhoRepository` consulta `separacao.carrinho.contexto` com `Where` em lista de pares `key` e `value` para `CodEmpresa` e `CodCarrinho`. A resposta exige uma linha em `Data` com a mesma chave e `VersaoCarrinho` de 64 caracteres hexadecimais maiúsculos.

O envelope Socket mantém `Session` e `ResponseIn`. A única linha em `Mutation` contém

- `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`, `CodUsuario` e `CodCarrinhoPercursoOrigem` inteiros positivos.
- `VersaoCarrinho` intacta, `Operacao` UUID v4 novo por confirmação e `SessionId` da sessão do operador.
- `ItemCarrinhoPercursoOrigem` com cinco dígitos e valor positivo. Apenas o F11 interno acrescenta `ItemCarrinhoPercurso` do destino no mesmo formato.

O servidor determina os grupos e as quantidades. O cliente não envia produtos, setores ou saldo. O servidor verifica cancelamento completo da origem, saldo, setor, elegibilidade, situação da OB (S/P) e permissão para editar o destino de outro operador. Sem grupos elegíveis, recusa a operação. O F11 não recria marcas QE. A bipagem manual, o F6 e o F12 seguem seus próprios fluxos.

O recibo exige uma linha em `Mutation` com a empresa, documento, carrinho, percurso de destino, `ItemCarrinhoPercurso`, `Situacao = SEPARANDO`, `Operacao` original, as duas chaves de origem e `ItensRecuperados` inteiro positivo. Esse número conta grupos gravados. O desktop relê o estágio exato, seu vínculo, cadastro, percurso e grades. As outras sessões recebem o mesmo recibo em `<comando>.listen` e recarregam o documento correspondente.

## Falha e revisão

Em [50090] ou [50092], confira a mensagem e os dados atualizados. Perda de resposta, recibo incompatível ou falha de releitura após gravação exigem reconciliação das telas e revisão antes de nova ação. A releitura mostra o estado persistido. Sem recibo válido, ela não comprova qual operação produziu o saldo. Não há reenvio automático, abertura F4 complementar nem inserção por item.

## Validação

- [Testes do F11](../../test/src/service/separacao_recuperacao_service_test.dart) com Socket em memória.
- [Eventos de outra sessão](../../test/src/model/cancelamento_quebra_test.dart).
- [Roteiro de homologação Windows](../validacao-windows.md).
