# Recuperar carrinho e itens

O [F11 do desktop](../separacao/separacao_estoque_documentation.md#recuperar-carrinho-ou-itens-pelo-f11) recupera os produtos físicos de um uso cancelado do mesmo carrinho na mesma empresa. A origem pode ser a própria separação ou outra integralmente cancelada. O destino aceita OB com `VendaEfetuada` em `S` ou `P` e CP. A conferência não oferece F11.

**Requer o servidor com a V000032 e os canais de prévia, resolução, reserva, revisão e bloqueios (tabelas V000050)**, inclusive para recuperar na mesma separação. A V000020 guarda o recibo e os itens inseridos. A V000030 vincula a decisão, a separação de origem e a versão da prévia à operação. A V000031 persiste o plano completo e a ciência do operador. A V000032 controla a reserva por sessão, a versão, o progresso e os bloqueios enquanto houver sobras pendentes. No servidor, consulte `docs/socket/recuperacao-carrinho.md` e as regras 43 e 44 de `docs/expedicao/regras.md`.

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

Os dois comandos exigem `CodSepararEstoqueOrigem` e `VersaoPrevia` para novas gravações, inclusive na mesma separação. A compatibilidade com recibos antigos não autoriza uma nova cópia. O desktop nunca repete a gravação para buscar um recibo.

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

O [repositório de revisão](../../lib/src/repository/expedicao_carrinho_percurso/revisao_recuperacao_repository.dart) consulta `separacao.carrinho.recuperar.revisao` com `Where` em lista de pares `key` e `value`. Usa `CodEmpresa`, `CodSepararEstoque` de destino e `CodUsuario` para listar as pendências do operador. Com `Operacao` adicional, exige o histórico daquele UUID, mesmo após a ciência. A tela consulta as revisões ao abrir o documento e nas releituras após reconexão ou aviso, depois das decisões locais. Se houver um plano já adiado nesta estação, use F11 para retomar essa revisão antes de outra recuperação.

Cada linha de `Data` contém `Recibo`, `Itens`, `Revisada`, `Alterada`, `VersaoRevisao`, `EmUso`, `MinhaSessao`, `TeveReserva`, `SegundosReserva`, `PodeRevisar` e `Retiradas`. O desktop verifica o recibo e compara a prévia salva por produto, unidade e ambas as quantidades textuais com quatro casas, independentemente da ordem. A revisão inclui todos os grupos, inclusive produtos ausentes no destino e linhas zeradas. O servidor comprova cada leitura gerada com o histórico. O campo `Item` deve ser único, positivo e ter cinco dígitos para cada grupo recuperado. Com quantidade recuperada zero, exige-se `Item: null`. Uma divergência mantém o bloqueio, mesmo com a contagem correta.

A [grade de revisão](../../lib/src/pages/separar/revisao_recuperacao_dialog.dart) aparece depois do sucesso ou da resolução positiva. Com `Alterada=true`, apresenta os dados como históricos. Uma edição posterior, por exemplo a exclusão pelo F8, não autoriza repetir a recuperação nem retirar fisicamente as sobras da operação antiga. Depois de validar a decisão e o plano, adiar preserva o arquivo `.f11.adiada`. O F11 volta à revisão. Uma tentativa sem decisão, uma divergência no plano ou uma ciência incerta continuam sob a proteção da recuperação técnica.

## Restrições por carrinho

Consultar `separacao.carrinho.recuperar.bloqueios` por empresa e separação na entrada, na reconexão, após avisos e antes de editar ou enviar comandos. A [resposta direta](./consulta-socket.md#resposta-de-consulta) precisa identificar a sessão e o pedido. Exija uma única linha em `Data` com as duas chaves exatas, `CarrinhosBloqueados` e `FechamentoBloqueado`. A lixeira identifica o carrinho pelo percurso e estágio da grade.

- Os códigos de empresa, separação e carrinho são inteiros entre 1 e 2147483647. O desktop valida a empresa e a separação antes da consulta e confere também o carrinho localizado na grade para a lixeira.
- A lista de carrinhos deve estar em ordem crescente e sem repetição.
- `FechamentoBloqueado=true` exige lista não vazia. Com `false`, ainda pode haver carrinhos bloqueados por sobras de outra separação.
- Uma resposta ausente ou inválida suspende a edição de carrinhos e o fechamento até nova consulta válida. O F5 continua disponível conforme as regras do ERP.

Uma revisão adiada com sobras impede editar os carrinhos indicados e concluir o documento sinalizado. F5, consultas e demais carrinhos continuam disponíveis, respeitados os bloqueios do ERP. Sem sobra, ainda é preciso dar ciência. A ciência não emite aviso. Na edição, clique na faixa de situação para reconsultar o bloqueio. O servidor também verifica o fechamento automático na transação de salvar ou cancelar.

Nos dois F11, quando o servidor confirma o destino e o plano mas informa `Alterada=true`, sobras previstas e `PodeRevisar=false`, o coletor orienta chamar a supervisão. A revisão fica em `.f11.adiada`, inclusive ao consultar uma recuperação da mesma pessoa em outra estação. Se já havia reserva própria, exige a confirmação da liberação. Não libera a reserva alheia, não registra novas retiradas nem dá ciência. O F11 retoma a consulta do UUID. Uma resposta perdida ao liberar, um plano divergente ou uma ciência de supervisão incerta continuam pendentes de confirmação.

### Reserva e retiradas na V000032

A [sessão de revisão](../../lib/src/service/sessao_revisao_recuperacao.dart) reserva a operação antes de exibir o plano, inclusive quando não há sobras. Uma reserva de outra sessão impede a abertura da grade de retiradas. A reserva dura 120 segundos. O desktop tenta renová-la a cada 40 segundos enquanto o diálogo está aberto. Falha na renovação, troca de sessão, alteração do documento ou perda de conexão interrompem a revisão. Ao adiar, o coletor libera a reserva e conserva o progresso. Uma queda pode exigir esperar o vencimento da reserva anterior.

`TeveReserva` é um booleano obrigatório na lista e na consulta por UUID, inclusive com supervisão. Na V000032 o servidor usa os eventos da revisão para indicar se já houve reserva. A liberação e o vencimento mantêm `TeveReserva=true`, mesmo sem retirada registrada. A primeira consulta após o F11 pode encontrar esse histórico se outra estação já assumiu e liberou a revisão. Nesse caso, os dois fluxos exigem contagem para planos intactos com sobras. O coletor recusa uma resposta sem o campo ou com `TeveReserva=false` e reserva ativa ou progresso positivo.

O servidor informa `SegundosReserva` inteiro de 1 a 120 durante a reserva e zero quando livre. O [diálogo de espera](../../lib/src/pages/separar/reserva_recuperacao_dialog.dart) exibe uma estimativa. **Atualizar** ou F12 consulta o UUID original na sessão atual, confere o plano e só solicita a reserva quando o servidor a libera. O relógio local nunca libera o carrinho. Se outra estação já confirmou, nenhuma retirada é repetida.

`PodeRevisar` é a permissão do operador, independente da reserva e do progresso. A consulta é obrigatória nos dois fluxos. Sem autorização, a tela orienta solicitar supervisão e não oferece confirmação. Se a autorização mudar antes da ciência, o coletor libera a própria reserva quando possível. O servidor revalida a operação mesmo após a consulta.

Os quatro canais abaixo usam o prefixo `separacao.carrinho.recuperar.`, a sessão Socket.IO atual e uma linha em `Mutation` com `CodEmpresa`, `CodSepararEstoque`, `CodUsuario`, `Operacao` e a última `VersaoRevisao` de 64 dígitos hexadecimais maiúsculos. A versão identifica o estado conferido pelo servidor dentro da transação. Nunca substituir pela versão da prévia.

| Canal | Quando usar | Retorno em Mutation |
| --- | --- | --- |
| `reservar` | Abrir ou renovar a revisão na mesma sessão | Quatro chaves e nova versão |
| `progresso` | Acrescentar ao pedido `CodProduto`, `CodUnidadeMedida` e `QuantidadeRetirada` acumulada | Quatro chaves e nova versão |
| `liberar` | Adiar a revisão sem encerrar a pendência | Quatro chaves e nova versão |
| `revisar` | Registrar a ciência explícita depois de consultar novamente o UUID | Quatro chaves e `Revisada=true` |

`Retiradas` contém esses três campos do progresso para cada grupo com sobra, inclusive com quantidade inicial `0.0000`. O [cálculo exato](../../lib/src/model/retirada_recuperacao.dart) usa quatro casas decimais, sem ponto flutuante. O novo total deve aumentar e respeitar a sobra planejada. A tela exibe o restante após o retorno da gravação. Uma resposta perdida exige nova consulta antes de continuar. Nunca repetir o avanço automaticamente. A ciência exige a mesma reserva, versão, plano e progresso e todas as sobras registradas. A ciência e o progresso não criam leituras SP.

### Contagem física na retomada

Na retomada local, remota ou supervisionada de uma revisão com sobras e histórico intacto, cada produto e unidade exige **Contar** antes de novas retiradas ou da ciência. O operador informa somente a sobra ainda presente, inclusive zero. O desktop calcula o total já retirado subtraindo essa contagem da sobra prevista. Uma contagem acima do pendente é recusada. Se o total não mudou, a conferência é local. Se aumentou, o desktop envia apenas o novo acumulado por `.progresso` e aguarda o retorno válido. A conferência vale apenas para a revisão aberta. Uma nova interrupção exige outra contagem. O servidor guarda o progresso, sem inventar movimentos físicos ou criar leituras adicionais.

Enquanto houver revisão de sobras pendente, o servidor impede alterações incompatíveis no carrinho e o encerramento da separação por outros operadores. **Supervisão F11** consulta `.revisao` com `Supervisao=S` no `Where`, inclusive na releitura por UUID. A autorização exige editar e salvar carrinhos de outros usuários na empresa. O supervisor assume uma reserva livre ou vencida com o próprio `CodUsuario`. Se `Alterada=true` e houver sobras, a grade é histórica, sem registro de progresso. A ciência exige conferência física supervisionada.

### Resposta da supervisão

A regra vale para **Supervisão F11** e para o próprio autor quando o histórico mudou (`Alterada=true`), há pelo menos uma sobra prevista (`QuantidadeRetirar > 0`) e o servidor autoriza a revisão (`PodeRevisar=true`). Nos dois fluxos, o desktop usa a última consulta antes da ciência, inclusive ao retomar a revisão em outra estação. Uma revisão comum do autor ou uma ciência já concluída em outra estação sem tentativa local não gera aviso de supervisão.

Antes de enviar `.revisar`, o desktop grava uma pendência `.f11.supervisao` no diretório do servidor, por empresa, documento e supervisor. Guarda o UUID, a origem, o destino e o plano com os itens gerados. O arquivo não contém a sessão nem a versão de gravação. O bloqueio de arquivo é compartilhado com as demais operações do carrinho.

Se o próprio autor tem o registro `.f11.confirmado` da recuperação, o desktop o substitui pelo registro com `Supervisao=true` e o renomeia para `.f11.supervisao`. Uma interrupção entre essas etapas deixa um único arquivo. Na retomada, o marcador permite terminar a troca e consultar a revisão pelo UUID.

Se a resposta se perder, a reconexão ou a reabertura do documento na mesma estação consulta `.revisao` com o UUID, `Supervisao=S` e o código do supervisor. O desktop verifica a identidade do carrinho e o plano. Se a revisão continua aberta, exige nova confirmação explícita. A falta de permissão, a ausência do histórico ou uma divergência mantêm o bloqueio. A consulta de supervisão não aciona `.resolver` em nome do autor nem reenvia o F11.

Quando recebe a confirmação de `.revisar` ou encontra `Revisada=true` após uma interrupção, o desktop renomeia o arquivo para `.f11.supervisao.aviso` antes de exibir **Revisão confirmada**. A troca ocorre sob o mesmo bloqueio de arquivo. Se o aplicativo fechar antes da troca, ainda poderá consultar o UUID. Depois da troca, o resultado já está confirmado e a leitura do aviso é local. A reabertura do aviso não repete a reserva, a retirada, a ciência nem o F11.

Nos dois fluxos do F11, somente **Li o aviso** ou F12 no contexto do mesmo supervisor, empresa, servidor e separação remove o arquivo do aviso. **Ler depois**, Esc, o fechamento do aplicativo e a troca de operador preservam o arquivo. Antes de uma nova gravação, retome pelo F11 ou reabra a separação na mesma estação. A leitura não apaga a pendência do autor em outra estação.

Após perda da resposta de `.revisar`, conferir `Revisada` pelo UUID antes de pedir nova confirmação. A retirada física feita antes de registrar o total não é detectável pelo sistema. Contar o conteúdo real antes de continuar.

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
