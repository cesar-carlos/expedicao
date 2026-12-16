# Recuperar carrinho e itens

O F11 da tela inicial aceita separações OB e CP em `AGUARDANDO` ou `SEPARANDO`. O carrinho precisa estar ativo. Dentro do carrinho, o F11 exige uma separação já iniciada. A conferência não oferece F11.

## Início pelo F11

Em `AGUARDANDO`, selecione **Recuperar Carrinho**, informe a etiqueta e confirme em **Recuperar**. Desistir com Esc mantém o documento como estava. Se a situação mudar durante a escolha, o desktop pede para conferir novamente.

O desktop omite a chave de destino `CodCarrinhoPercurso` no pedido. Enviar zero ou `null` é inválido. A origem cancelada continua obrigatória, inclusive o código do percurso de origem. O servidor cria ou reutiliza o único percurso SE compatível em `EM SEPARACAO`, inicia a separação, abre o estágio, recupera os itens e grava o recibo em uma transação. Se a operação for recusada, inclusive por falta de saldo ou setor incompatível, todas as alterações da tentativa são desfeitas.

Em `SEPARANDO`, os dois comandos exigem o código positivo do único percurso SE em `EM SEPARACAO`. O servidor precisa ter suporte ao F11 em `AGUARDANDO` antes de liberar o novo desktop. Uma recusa de versão antiga não autoriza iniciar a separação em chamadas separadas.

### Estágio cancelado e percurso cancelado

O F11 preserva o estágio cancelado e grava um novo estágio. No esquema unificado, a chave de empresa, origem e documento permite um único percurso. Nesse caso, o percurso original deve estar em `EM SEPARACAO` e pode receber o novo estágio. Se o próprio percurso estiver cancelado e a chave impedir outro percurso, o servidor recusa com `[50092]` e mantém o histórico. Confira o percurso antes de continuar. A criação de um novo percurso com histórico cancelado só é possível em bases que admitem esse histórico.

| Tela | Cadastro | Origem cancelada | Comando |
| --- | --- | --- | --- |
| Inicial | `LIBERADO` | Último uso | `separacao.carrinho.recuperar` abre o estágio e insere os grupos na mesma transação |
| Carrinho | `EM SEPARACAO` | Penúltimo uso | `separacao.carrinho.recuperar.itens` insere no último estágio, já em `SEPARANDO` |

A origem deve estar `CANCELADA` e pertencer ao mesmo carrinho, empresa e documento de separação. O percurso de origem pode ser diferente. O desktop lê o histórico completo por data e hora de início. No mesmo percurso desempata pelo item numérico. Entre percursos, bloqueia empate que afete uma posição necessária à operação. Um estágio aberto anterior ao último continua inválido.

## Pedido e recibo

`PercursoSeparacao.recuperar` confere o cadastro, o histórico e, no carrinho aberto, a chave, o estágio e o autor da seleção. `AberturaCarrinhoRepository` consulta `separacao.carrinho.contexto` com `Where` em lista de pares `key` e `value` para `CodEmpresa` e `CodCarrinho`. A resposta exige uma linha em `Data` com a mesma chave e `VersaoCarrinho` de 64 caracteres hexadecimais maiúsculos.

O envelope Socket mantém `Session` e `ResponseIn`. A única linha em `Mutation` contém

- `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodUsuario` e `CodCarrinhoPercursoOrigem` inteiros positivos. Incluir `CodCarrinhoPercurso` apenas em `SEPARANDO`.
- `VersaoCarrinho` intacta, `Operacao` UUID v4 novo por confirmação e `SessionId` da sessão do operador.
- `ItemCarrinhoPercursoOrigem` com cinco dígitos e valor positivo. Apenas o F11 interno acrescenta `ItemCarrinhoPercurso` do destino no mesmo formato.

O servidor determina os grupos e as quantidades. O cliente não envia produtos, setores ou saldo. O servidor verifica cancelamento completo da origem, saldo, setor, elegibilidade, situação da OB (S/P) e permissão para editar o destino de outro operador. Sem grupos elegíveis, recusa a operação. O F11 não recria marcas QE. A bipagem manual, o F6 e o F12 seguem seus próprios fluxos.

O recibo exige uma linha em `Mutation` com a empresa, documento, carrinho, percurso de destino, `ItemCarrinhoPercurso`, `Situacao = SEPARANDO`, `Operacao` original, as duas chaves de origem e `ItensRecuperados` entre 1 e 99999. Esse inteiro conta grupos gravados. O percurso de destino sempre vem como inteiro positivo, inclusive quando omitido no pedido. Se enviado, deve coincidir com o solicitado. O par percurso e estágio de destino deve ser diferente da origem.

Antes da edição, o desktop relê o estágio exato, vínculo, cadastro, documento, percurso e grades. Confere o documento em `SEPARANDO` e o percurso aberto com a chave do recibo. As outras sessões recebem o mesmo recibo em `<comando>.listen` e recarregam o documento correspondente.

## Falha e revisão

Em [50090] ou [50092], confira a mensagem e os dados atualizados. Perda de resposta, recibo incompatível ou falha de releitura após gravação exigem reconciliação das telas e revisão antes de nova ação. A releitura mostra o estado persistido. Sem recibo válido, ela não comprova qual operação produziu o saldo. Não há reenvio automático, abertura F4 complementar nem inserção por item.

## Validação

- [Testes do F11](../../test/src/service/separacao_recuperacao_service_test.dart) com Socket em memória.
- [Diálogo e edição em AGUARDANDO](../../test/src/pages/separar/recuperar_carrinho_test.dart).
- [Eventos de outra sessão](../../test/src/model/cancelamento_quebra_test.dart).
- [Roteiro de homologação Windows](../validacao-windows.md).
