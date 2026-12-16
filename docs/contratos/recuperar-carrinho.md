# Recuperar carrinho e itens

O [F11 do desktop](../separacao/separacao_estoque_documentation.md#recuperar-carrinho-ou-itens-pelo-f11) recupera os produtos físicos de um uso cancelado do mesmo carrinho na mesma empresa. A origem pode ser a própria separação ou outra integralmente cancelada. O destino aceita OB com `VendaEfetuada` em `S` ou `P` e CP. A conferência não oferece F11.

**Requer o servidor com a V000031 e os canais de prévia, resolução e revisão**, inclusive para recuperar na mesma separação. A V000020 guarda o recibo e os itens inseridos. A V000030 vincula a decisão, a separação de origem e a versão da prévia à operação. A V000031 persiste o plano completo e a ciência do operador. No servidor, consulte `docs/socket/recuperacao-carrinho.md` e as regras 43 e 44 de `docs/expedicao/regras.md`.

## Início pelo F11

| Tela e situação da separação | Cadastro ativo do carrinho | Estágio de origem | Campos de destino na mutação |
| --- | --- | --- | --- |
| Inicial em `AGUARDANDO` | `LIBERADO` | Último uso cancelado | Omitir `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` |
| Inicial em `SEPARANDO` | `LIBERADO` | Último uso cancelado | Apenas `CodCarrinhoPercurso` do único percurso SE aberto |
| Em edição com a separação em `SEPARANDO` | `EM SEPARACAO` | Uso cancelado imediatamente anterior ao aberto | `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` do estágio em edição |

Na tela inicial, `separacao.carrinho.recuperar` abre um novo estágio. Em `AGUARDANDO`, omitir o percurso solicita também o início do documento. Zero, texto numérico e `null` são inválidos. O servidor define o percurso, passa o documento para `SEPARANDO`, abre o estágio, insere os itens, atualiza os totais e grava o recibo na mesma transação. Em caso de recusa, desfaz as alterações da tentativa. Se outra sessão iniciar a separação durante a escolha, o operador precisa revisar a nova situação.

Dentro do carrinho, `separacao.carrinho.recuperar.itens` acrescenta itens ao último estágio em `SEPARANDO`. O operador deve ser o autor desse estágio ou ter `EditaCarrinhoOutroUsuario = S` na empresa. Os dois fluxos preservam o estágio de origem.

### Estágio cancelado e percurso cancelado

O desktop lê todas as páginas de usos da etiqueta por empresa e carrinho. A ordem segue a data e a hora de início. O item numérico só desempata dentro do mesmo percurso. Um empate entre percursos que afete a origem ou o destino impede recuperar. Se o uso exigido for inválido, a busca termina ali.

- **Mesma separação**. O estágio de origem é `SE`, está `CANCELADA` e contém apenas leituras `CA`. No catálogo unificado, o percurso SE aberto pode receber outro estágio. Se o percurso inteiro estiver cancelado e a chave única impedir a criação de outro, a tentativa falha.
- **Outra separação**. O servidor verifica a separação anterior, o percurso e os estágios cancelados, o vínculo das leituras e a auditoria de cancelamento `SE` do documento, incluindo motivo, data, hora e operador. Um cancelamento isolado de carrinho em outra separação aberta é insuficiente. O servidor recusa vínculos incompatíveis, destino ativo, faltas ativas ou retiradas de venda na origem. Com a comprovação integral, aceita físicos `CA` e os `SP` e `FN` que o cancelamento pelo ERP pode ter preservado. Nunca copia `QE`.
- O servidor usa o percurso **do destino** e preserva a origem. Se a nova separação está em `AGUARDANDO` e ainda não tem percurso, cria um na mesma transação. O percurso cancelado da separação antiga pertence a outra chave.
- Um estágio de origem já aproveitado não pode gerar outra recuperação, mesmo após F8, exclusão de leituras ou geração de outro UUID. O operador deve conferir todas as sobras antes da confirmação.

## Quantidade recuperada

O servidor agrupa os físicos de origem por produto e unidade. A linha de pedido deve ser inequívoca. Produtos ausentes, unidades incompatíveis ou grupos fora do [setor permitido](./setor-estoque.md#lotes-e-consultas) não geram novas leituras. As quantidades usam quatro casas decimais.

1. Do físico da origem, desconte o físico já presente no estágio de destino (`SP` e `FN`).
2. Do pedido de destino, desconte os físicos e as faltas (`SP`, `FN` e `QE`) em todos os carrinhos, excluindo estágios cancelados.
3. **Recuperar** é o menor saldo positivo disponível nos dois cálculos, limitado a zero quando não há saldo ou o grupo é inelegível. **Retirar** é a sobra física do primeiro cálculo após a recuperação. Uma falta reduz a demanda disponível sem representar produto dentro do carrinho.

**Exemplo.** A origem tem 6 unidades físicas e o novo pedido solicita 10. O operador já bipou 2 no destino. Outro carrinho tem 4 físicas e 1 falta. Restam 4 da origem e 3 do pedido. A prévia mostra **3 para recuperar e 1 para retirar**. Após o sucesso, a grade mostra 9 separadas e 1 falta. O recibo indica `ItensRecuperados = 1` porque conta grupos gravados.

## Prévia

[PercursoSeparacao.prepararRecuperacao](../../lib/src/service/percurso_separacao.dart) verifica a situação, o cadastro, o histórico e o destino. O desktop consulta `separacao.carrinho.contexto` com `CodEmpresa` e `CodCarrinho` e exige uma linha com ambas as chaves e `VersaoCarrinho`.

[PreviaRecuperacao](../../lib/src/repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart) consulta `separacao.carrinho.recuperar.previa` com `Where` em lista de pares `key` e `value`. Usa as chaves de origem e destino abaixo, o operador e `VersaoCarrinho`. Não envia `Operacao`, `SessionId` nem `VersaoPrevia` nessa consulta.

A única linha de `Data` contém `VersaoPrevia` e `Itens`. Cada grupo tem `CodProduto`, `CodUnidadeMedida`, `QuantidadeRecuperar` e `QuantidadeRetirar`. As quantidades chegam como textos decimais não negativos. Ambas as versões têm 64 dígitos hexadecimais maiúsculos. A tela mantém a precisão, mostra o nome quando presente na grade e destaca as sobras. Sem saldo recuperável, permite apenas fechar. Se a versão mudar, o servidor recusa a tentativa e exige uma prévia nova.

## Pedido e recibo

O envelope usa `Session = socket.id` e `ResponseIn` exclusivo. O desktop interrompe o envio se a sessão mudar durante a consulta de contexto. Os campos da única linha em `Mutation` são os seguintes.

- `CodEmpresa`, `CodSepararEstoque` do destino, `CodSepararEstoqueOrigem`, `CodCarrinho`, `CodUsuario` e `CodCarrinhoPercursoOrigem` inteiros positivos. Incluir `CodCarrinhoPercurso` apenas em `SEPARANDO`.
- `VersaoCarrinho` e `VersaoPrevia` intactas, `Operacao` UUID v4 novo por confirmação e `SessionId` igual ao `Session` do envelope.
- `ItemCarrinhoPercursoOrigem` com cinco dígitos e valor positivo. Apenas o F11 interno acrescenta `ItemCarrinhoPercurso` do destino no mesmo formato.

O pedido não aceita campos extras, inclusive produtos, quantidades e setor. O F11 usa `VersaoCarrinho` do contexto de abertura. A `VersaoEdicao` pertence a outras operações.

O recibo exige uma linha em `Mutation` com a empresa, documento, carrinho, percurso de destino, `ItemCarrinhoPercurso`, `Situacao = SEPARANDO`, `Operacao` original, as três chaves de origem e `ItensRecuperados` entre 1 e 99999. Esse inteiro deve corresponder à contagem de grupos com quantidade positiva a recuperar. O percurso de destino sempre vem como inteiro positivo, inclusive quando omitido no pedido. Se enviado, deve coincidir com o solicitado. O par percurso e estágio de destino deve ser diferente da origem.

Antes da edição, o desktop relê o estágio exato, vínculo, cadastro, documento, percurso e grades. Confere o documento em `SEPARANDO` e o percurso aberto com a chave do recibo. As outras sessões recebem o recibo em `<comando>.listen` após a primeira gravação. Ao iniciar a separação, o servidor também tenta atualizar a lista por [`separar.update.listen`](./listen-situacao.md). Uma falha nesse aviso não desfaz a gravação.

## Falha e revisão

Antes do envio, [PendenciaRecuperacao](../../lib/src/service/pendencia_recuperacao.dart) grava em `%LOCALAPPDATA%/Data7/Expedicao/pendencias` a identificação do servidor, da tentativa, do operador, das duas separações, do carrinho e dos estágios conhecidos, além da contagem e do plano completo da prévia. A trava é compartilhada com F7, F8, salvamento e cancelamento. Após o recibo, guarda o destino efetivo e, após consultar o histórico, as identidades das leituras até confirmar a revisão. A pendência não guarda sessão nem comando para reenvio.

Na reconexão ou reabertura do documento pelo mesmo operador na mesma estação, o desktop resolve a tentativa com `separacao.carrinho.recuperar.resolver`. A única linha de `Mutation` leva `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodUsuario` e `Operacao`.

- `Aplicada=true` exige o recibo completo em `Recibo`. O desktop confere a identidade e o estágio de destino, inclusive em nova sessão.
- `Aplicada=false` exige `Recibo=null`. O servidor impede que a tentativa seja aplicada depois. Se o desktop já tinha um recibo, a divergência mantém o bloqueio.
- A decisão exige nova leitura das grades e ciência do resultado. Se a tentativa foi impedida, a ciência é local, sem retirada. Para iniciar outra recuperação, solicite uma nova prévia.

### Revisão dos produtos

O [repositório de revisão](../../lib/src/repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart) consulta `separacao.carrinho.recuperar.revisao` com `Where` em lista de pares `key` e `value`. Usa `CodEmpresa`, `CodSepararEstoque` de destino e `CodUsuario` para listar as pendências do operador. Com `Operacao` adicional, exige o histórico daquele UUID, mesmo após a ciência. A tela consulta as revisões ao abrir o documento e nas releituras após reconexão ou aviso, depois das decisões locais.

Cada linha de `Data` contém `Recibo`, `Itens`, `Revisada` e `Alterada`. O desktop verifica o recibo e compara a prévia salva por produto, unidade e ambas as quantidades textuais com quatro casas, independentemente da ordem. A revisão inclui todos os grupos, inclusive produtos ausentes no destino e linhas zeradas. O servidor comprova cada leitura gerada com o histórico. O campo `Item` deve ser único, positivo e ter cinco dígitos para cada grupo recuperado. Com quantidade recuperada zero, exige-se `Item: null`. Uma divergência mantém o bloqueio, mesmo com a contagem correta.

A [grade de revisão](../../lib/src/pages/separar/revisao_recuperacao_dialog.dart) aparece depois do sucesso ou da resolução positiva. Com `Alterada=true`, apresenta os dados como históricos. Uma edição posterior, por exemplo a exclusão pelo F8, não autoriza repetir a recuperação nem retirar fisicamente as sobras da operação antiga. Adiar mantém a pendência e bloqueia novas gravações. O F11 volta à revisão.

Após o aceite, o desktop consulta novamente o UUID e compara os itens, identificadores e a indicação de alteração. Se a revisão continuar pendente, envia `separacao.carrinho.recuperar.revisar` com uma única linha em `Mutation` contendo as três chaves de consulta e `Operacao`. A resposta deve repetir as quatro chaves e acrescentar `Revisada=true`. Se a resposta se perder, o desktop consulta a ciência gravada antes de voltar a pedir confirmação. A ciência não altera saldos.

Para pendência local anterior à V000031 sem plano histórico, a consulta por UUID pode devolver `Data=[]`. A tela pede conferência manual e mantém o recibo até a confirmação local. Uma recuperação nova sem plano permanece bloqueada.

### Diagnóstico

| Sinal | O que conferir |
| --- | --- |
| “O documento precisa estar em SEPARANDO” ao usar F11 na tela inicial em `AGUARDANDO` | Confira se a estação executa o desktop atualizado e se o servidor em execução aceita o início pelo F11. O F11 dentro do carrinho continua exigindo `SEPARANDO`. |
| `[50090]` ou origem inválida | Confira a etiqueta, o último uso, o cancelamento integral, a venda da OB, o setor e o saldo. Uma grade vazia por si só não comprova que existe origem cancelada. |
| `[50091]` | Confira a mensagem sobre quantidades, limite de itens ou conflito com uma decisão anterior. |
| `[50092]` | Releia a situação, o histórico e o percurso. Confira se houve uso intermediário, prévia desatualizada, origem já aproveitada ou cancelamento sem comprovação. Preserve o histórico. |
| Queda de conexão, recibo inválido ou falha na atualização | Aguarde a reconexão e confira o estágio, o cadastro e as quantidades nas grades. Se o resultado continuar incerto, solicite a verificação do recibo no servidor antes de confirmar outra operação. |

O mesmo comando com o mesmo UUID na mesma sessão devolve o recibo original sem duplicar leituras ou avisos. O desktop não reenvia o F11 automaticamente, não inicia via F4 e não insere itens individualmente para completar a operação.

## Validação

- [Testes do F11](../../test/src/service/separacao_recuperacao_service_test.dart) com Socket em memória.
- [Diálogo e edição em AGUARDANDO](../../test/src/pages/separar/recuperar_carrinho_test.dart).
- [Eventos de outra sessão](../../test/src/model/cancelamento_quebra_test.dart).
- [Roteiro de homologação Windows](../validacao-windows.md#recuperação-atômica-por-f11).
