# Implementação no coletor — falta de estoque

Consulte as [regras de negócio](./regras.md), o [histórico da integração](./ajustes-servidor-socket.md), o [envelope de consulta](../../contratos/consultas.md) e o [tratamento de erros](../../contratos/erros.md).

O botão **Registrar falta** e o atalho F9 estão disponíveis no carrinho da separação em todas as compilações desde a versão 1.2.10+20. Não emular `QE` no insert/update de `separacao.item`. Excluir a marca: lixeira (`separacao.item.delete`) com o carrinho aberto.

Antes de distribuir, confira a [compatibilidade da API](./README.md#compatibilidade-do-f9-por-base) e execute o [roteiro de validação](../../validacao-windows.md).

## O que já está neste desktop

| Ponto | Onde |
| --- | --- |
| Acesso ao F9 | `SeparacaoController.podeRegistrarFalta` bloqueia consulta e separação encerrada |
| Botão + F9 no carrinho | `SeparacaoPage` / `SeparacaoController.btnRegistrarFalta` |
| Modal: código, produto, saldos, quantidade, observação | `FaltaEstoqueDialogView` |
| F12 confirma, ESC fecha (sem badge de F12) | `FaltaEstoqueDialogController.handleKeyEvent` |
| Enter: código → quantidade → observação → confirmar | `_onEnter`. No registro, a quantidade recebe o restante (`pedida − separado − falta`). Na correção, recebe o total atual da ocorrência. Enter na observação solicita a confirmação |
| Lookup do item na lista + bind de setor | `FaltaEstoqueItemLookup` / `AppHelper.setorPermitido` |
| Contexto + registro Socket | `SeparacaoFaltaEstoqueService` → `SeparacaoFaltaRepository` |
| `SessionId` na Mutation | `AppSocketConfig.sessionId` (igual aos scans `SP`) |
| [Resolução da tentativa por UUID](../../contratos/bipagem-separacao.md) após interrupção, inclusive ao reabrir | `PendenciaLeitura` |
| Teto no modal (`falta ≤ pedida − separado`) | `FaltaEstoqueQuantidade.cabeNaLinha` |
| Teto no scan e no F12 do carrinho | `SeparacaoController` / `SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque` |
| Confere o saldo antes da baixa | [Cobertura da linha](../../contratos/bipagem-separacao.md#cobertura-antes-de-liberar-a-próxima-ação), `SocketRecovery.relerGrades` e validação da grade do pedido |
| Foco no leitor ao sair do F9 | `SeparacaoController._retomarLeitor` (cancelar, ESC, F12 e após gravar) |
| Não criar `Conferir` no Flutter | `addConferir` comentado |
| Situação `QE` | `ExpedicaoItemSituacaoModel.quebraEstoque` / `isQuebra` |
| `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` | `ExpedicaoSituacaoModel`; faixa indigo / deepOrange; `fechadaComFalta` / `encerrada` bloqueiam novo carrinho e Recuperar Carrinho (F11) |
| Cancelar o carrinho | O desktop confirma a lista de faltas e envia uma única operação `separacao.carrinho.cancelar`, inclusive com lista vazia. |
| Lixeira da linha `QE` | Consulta o contexto, valida o vínculo e mostra o total. Envia `separacao.item.delete` com uma única marca e `VersaoQuebra`. Relê documento e grade. |
| Bloqueio por ocorrência da linha | `FaltaEstoqueDialogController`: chave `CodEmpresa + CodSepararEstoque + Item`. Se `QuantidadeFaltaEstoque > 0`, não chama `separacao.falta.contexto` nem `separacao.falta.registro`. Com suporte à correção consulta `separacao.falta.correcao.contexto` e abre **Alterar falta**. Sem suporte à correção (`[NOT_FOUND]` / timeout): aviso “Linha já possui ocorrência.”; Enter/Confirmar/F12 só fecham. `[50090]` do contexto inicial (grade desatualizada) marca ocorrência e tenta a correção **uma** vez; **não** é `[50092]`. Outro `[50090]` (setor, autoria) **não** vira correção. **Não** bloqueia pelo produto/`QE` de outra linha |
| Correção do total (V15) | `separacao.falta.correcao.contexto` + `separacao.falta.correcao`. Título **Alterar falta de estoque**. Quantidade = total atual (substitui, não soma). Destino da `QE` vem do contexto. Total igual não envia. Zero recusa (lixeira). `[50092]` recarrega o contexto de correção |

Handshake Socket **sem** token. A falta usa Socket.IO. O HTTP do coletor atende a configuração da API e a [consulta de versões](../../versoes.md).

## Cancelamento com controle de versão

A partir da 1.2.11+21, o desktop exige `VersaoQuebra` retornada por `separacao.falta.correcao.contexto`. É uma string hexadecimal de 18 caracteres, distinta de `Revisao` e do UUID. A API aceita clientes legados sem a versão, mas o desktop atualizado bloqueia a exclusão se ela estiver ausente ou inválida.

A consulta usa o item solicitado, o operador atual e o setor. Produto seleciona candidatos. O vínculo é confirmado por `ItemMarca`, empresa, documento, produto, unidade, quantidade, carrinho, percurso e estágio. Somente o autor pode cancelar. A lixeira envia o item da marca e a versão confirmada. Após a exclusão ou perda da resposta, exigir a [comprovação da exclusão de QE](../../contratos/excluir-cancelar-item.md#comprovação-da-exclusão-de-qe).

**Cancelamento integral do carrinho.** A partir da revisão transacional de 1.2.11+21, o desktop envia `separacao.carrinho.cancelar` uma vez. O servidor deve oferecer o evento antes da atualização do desktop. A versão da migração por si só não confirma essa capacidade.

O objeto `Mutation` contém `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` com cinco dígitos, `CodUsuario` e `Quebras`. Cada elemento de `Quebras` contém `ItemMarca`, `CodProduto` e `VersaoQuebra`. A lista vazia indica que o operador não confirmou nenhuma falta. Se aparecer uma depois, o servidor deve recusar a operação inteira.

O cliente valida que a única linha do recibo corresponde ao estágio solicitado e tem `Situacao = CANCELADA`. Após a tentativa, relê o documento e os carrinhos. O evento `separacao.carrinho.cancelar.listen` de outra sessão dispara a atualização do documento aberto correspondente. A situação do recibo pertence ao estágio. Não aplique essa situação ao documento.

Em caso de conflito, resposta perdida ou servidor sem o evento, o app não repete a operação, não exclui as marcas individualmente e não tenta fechar o estágio por outro caminho. Confira o estado atualizado antes de nova confirmação. A lixeira de uma única falta continua usando `separacao.item.delete`.

## Tela

1. No **carrinho da separação**, botão **Registrar falta** (F9, com badge). Desligado se o carrinho estiver em visualização ou a separação `encerrada` (`SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`).
2. Modal: código do item (item da separação, produto ou barras). Só segue se existir na lista e passar no bind de setor.
3. Enter no código valida, destaca a linha, preenche a quantidade com o restante (`pedida − separado − falta`) e foca a quantidade. Com ocorrência ativa e V15, preenche o **total atual** da falta e o título vira **Alterar falta de estoque**. Enter na quantidade vai para a observação. Enter na observação solicita a confirmação. Tab percorre os campos na ordem do formulário.
4. Depois da validação: **código + nome** do produto. Sem linha de Item / UN / Local.
5. Saldos do contexto (registro ou correção): `Pedida · Separada · Falta`. O campo quantidade permanece visível (borda) mesmo desabilitado.
6. Quantidade faltando (registro: restante; correção: total atual, que **substitui**) e observação obrigatória. O desktop valida de 1 a 1000 caracteres após remover espaços nas extremidades. Uma observação inválida mantém o modal aberto e recebe foco. Se a API devolver `[INVALID_PAYLOAD]` referente ao motivo, a orientação aparece junto ao campo.
7. Confirmar: um envio, sem duplo toque. Sucesso só após a resposta. F12 confirma, ESC fecha. Se a linha já tem ocorrência e a consulta de correção respondeu, Confirmar grava a correção (total diferente). Sem suporte à correção, Confirmar/Enter/F12 só fecham.
8. Depois: relê consultas. `QE` aparece no carrinho com linha âmbar e o triângulo do F9; **não** soma no físico.
9. A lixeira da `QE` solicita confirmação com **Cancelar falta de estoque?**. Com o estágio original `SEPARANDO` e as demais condições atendidas, `separacao.item.delete` cancela a falta. A releitura mantém o físico. Com o estágio fechado, a API recusa a exclusão. Após cancelamento confirmado, um novo registro pode reativar a ocorrência conforme a [regra 36](./regras.md#regras-2839-servidor--coletor). Reconferir tudo preserva a `QE`.

Ao sair, o foco retorna ao leitor do carrinho. Se a API recusar a correção por migração ausente, o F9 mostra a mensagem do servidor. Se indicar vínculo comercial divergente, solicite revisão do vínculo e consulte novamente após o reparo. Não tente outro item para contornar a recusa.

### Integridade do F9

- O modal descarta respostas de consultas anteriores após troca de código ou fechamento. Antes de enviar, confere empresa, documento e item contra a linha ativa.
- Ao corrigir, o F9 sugere o último `Motivo` disponível e mantém o texto já editado durante uma recarga. Trocar de código limpa o motivo.
- O campo aceita quatro casas decimais. A sugestão mostra a quarta casa quando significativa. Confirmar o total original, inclusive `2,1234`, fecha sem alterar a falta.
- O coletor exige uma única resposta por operação e verifica empresa, documento, item, UUID da operação, quantidade e ocorrência. Uma resposta divergente deixa o resultado incerto. Resolva o UUID e confira as grades antes de decidir se outra operação é necessária.

## Contrato Socket (o que este app manda)

Envelope legado. Canal `${socket.id} <evento>`. Sem JWT.

| Evento | Papel | Coletor |
| --- | --- | --- |
| `separacao.falta.contexto` | `Where` → `Revisao`, saldos, produto | `queryMapped`. Where: `CodEmpresa`, `CodSepararEstoque`, `Item`, `CodUsuario`, `CodSetorEstoqueUsuario`. Não chamar se a linha já tem ocorrência |
| `separacao.falta.registro` | Um objeto em `Mutation` | `mutateMapped`. Servidor grava ocorrência + `QE` no mesmo commit. Linha com ocorrência ativa: o modal **não** chama |
| `separacao.falta.correcao.contexto` | `Where` → ocorrência, `ItemMarca`, destino da QE, saldos | `queryMapped`. Mesmo Where do contexto inicial. V15; `[NOT_FOUND]`/timeout → fluxo legado |
| `separacao.falta.correcao` | Um objeto em `Mutation` | `mutateMapped`. Substitui o total; preserva ocorrência/`QE`. Destino copiado do contexto. Avisa por `separacao.falta.correcao.listen` |
| `separacao.item.delete` (linha `QE`) | Lixeira do carrinho | Mesmo evento do scan. Servidor lê a situação no banco: estágio `SEPARANDO` cancela ocorrência + `DELETE` da marca; depois do F12 → `[50090]`. Flag desligada também `[50090]`. Sem `separacao.falta.delete` |
| HTTP `/token` `/registros` | Teste interno da API | **Não** usar |
| `POST /scans` | Scan físico + vínculo | Desligado; não usar para falta |

Quantidades: **string** decimal (`"3.0000"`), até 14 + 4 casas, sem vírgula/expoente.

Registro: `CodEmpresa`, `CodSepararEstoque`, `Item` (5 dígitos, linha pedida), `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` (5 dígitos, estágio do carrinho aberto), `Operacao` (UUID), `Total`, `RevisaoEsperada`, `Motivo` (1–1000), `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId` (sessão do operador). Os três campos do carrinho vão juntos (regra 38). Sem `SessionId` o servidor usa `Session` do envelope; sem os dois → `[INVALID_PAYLOAD]`. Sem os três do carrinho o servidor cai na regra 34 (estágio inequívoco). Não enviar `Situacao`, `QE` nem o `CodSetorEstoque` do produto.

**Correção.** A `Mutation` inclui também `Ocorrencia` e `ItemMarca`. Copie esses campos, `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` e a revisão do contexto de correção. `Item` continua identificando a linha pedida. `RevisaoEsperada` controla a alteração do total. `VersaoQuebra` controla o cancelamento. A correção preserva a chave e a autoria da marca.

### Como tratar a resposta

| Resposta | Conduta |
| --- | --- |
| `[50090] Linha já possui ocorrência.` no contexto inicial | Consultar o contexto de correção uma vez para a mesma linha. Não repetir o contexto inicial. |
| `[NOT_FOUND]` ou timeout na consulta de correção | Manter o aviso de ocorrência. Fechar o aviso não grava nada. |
| Outro `[50090]` | Exibir a causa específica. Verificar setor, autor, estágio, conferência, armazenagem, retirada da venda, vínculo comercial ou migração conforme a mensagem. |
| `[50092]` ao gravar | Recarregar o contexto da operação e aguardar nova confirmação com outro UUID. Não somar os totais. |
| `[50091]` | Conferir excesso na linha ou reutilização do UUID com conteúdo diferente. |
| Resposta perdida na gravação do F9 | Se ainda faltar a decisão, resolver o UUID original sem reenviar a gravação. Com a decisão salva, reler apenas o estado atual. Uma nova alteração exige novo contexto e novo UUID. |

Essa reutilização se aplica ao registro e à correção do F9. O [salvamento](../../contratos/salvamento-carrinho.md) e o [cancelamento integral](../../contratos/cancelamento-carrinho.md) do carrinho não têm reenvio automático.

## O que não fazer

1. Ignorar o modo de consulta ou permitir o registro em separações encerradas.
2. `separacao.item.insert` ou `update` com `Situacao = QE`. Excluir a marca é o `delete` legado, não insert/update.
3. Fabricar vínculo scan↔linha (`Item` de `ItemSeparacaoEstoque` é o scan ou a marca `QE`, não a linha pedida).
4. Enviar destinatário, permissões, senha, token ou atestado. `CodUsuario`, `SessionId` e os três campos do carrinho (regra 38) **sim**.
5. Tratar “o evento existe” ou `/token` HTTP como “feature pronta”.
6. Reenviar o lançamento após timeout. Resolva primeiro o UUID original. Uma nova decisão exige outro UUID.
7. Somar faltas no `[50092]`. Não tratar `[50090] Linha já possui ocorrência.` como concorrência nem repetir o contexto.
8. Converter `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` em `SEPARADO` / `CONFERIDO`.
9. Inserir scan das unidades faltantes para “fechar” a conferência.
10. Usar `POST /scans` para quantidade faltante.
11. Omitir `QE` no [F12 transacional](../../contratos/salvamento-carrinho.md) ou convertê-la em `FN`.
12. Inventar `separacao.falta.delete` ou mandar `CA` na `QE` para “limpar” a falta. Exclusão = lixeira (`separacao.item.delete`) com o carrinho aberto; o servidor faz `DELETE`.
13. Subtrair a quantidade da `QE` de `quantidadeSeparacao` da demanda ao excluir: a marca **não** entra no físico. A grade é recarregada do servidor.
14. Usar `separacao.item.update` ou `separacao.falta.registro` para mudar quantidade de falta ativa. Correção = `separacao.falta.correcao.*`. Total zero não é correção.

## Lacunas que ainda valem

Os pontos abaixo distinguem o comportamento local das capacidades da API e dos testes ainda necessários.

| Ponto | Hoje | Risco / pendência |
| --- | --- | --- |
| `QuantidadeFaltaEstoque` em `separar.item.consulta` | Mapeada (0 se a coluna não vier) | No F9, a falta positiva da linha direciona à correção. Com zero, o contexto inicial verifica a ocorrência no servidor. O scan usa o saldo individual. Se a coluna estiver ausente, a grade local não consegue antecipar a falta daquela linha. |
| `separar.progresso.consulta` | Este app **não** emite | Totais na tela são da grade (por linha). O progresso Socket soma o documento: excesso cobre na UI, não no F12 |
| F12 do documento com ocorrência **ativa** (regra 33) | Coletor não cria `Conferir` | Com V000006: silêncio, documento fica `SEPARANDO`. V000013 (Carpello) e V000014 (Estacao) reconhecem o cabeçalho `SEPARANDO`. No Carpello, o ensaio SQL fechou 7+3 e gerou conferência das 7. Relê documento/listen; silêncio sem situação nova **não** é sucesso |
| Conferência | Continua só com físico | Falta total não deve abrir conferência vazia; `[50014]` já recusa carrinho sem `ItemConferir` |
| Homologação neste repo | Não executada | Aceite 7+3, falta total, duplo toque, dois operadores: nenhum cenário de tela rodou aqui. O SQL da V000013 no Carpello não substitui o teste do coletor |
| Correção V15 na tela | Código e testes unitários | Homologação do servidor foi nas cópias Estacao/Carpello; falta o teste manual do F9 **Alterar falta** nas linhagens homologadas (V000015 ou V000016) |
| Devolução comercial | O servidor avalia a retirada da venda e o físico separado. | Verificar as migrações na base atendida. O coletor não aplica SQL. |

`aplicarSituacao` grava a string do listen. **Não** traduzir para `SEPARADO`. Desconhecido = incompatível, não concluído.

## Código

| Papel | Dart |
| --- | --- |
| Botão e atalho | `SeparacaoPage` e `SeparacaoController` |
| Situação do documento | `ExpedicaoSituacaoModel` (`separadoParcial`, `pendenciaEstoque`, `fechadaComFalta`) |
| Situação do item | `ExpedicaoItemSituacaoModel` (`quebraEstoque`, `isQuebra`) |
| Lookup + setor | `FaltaEstoqueItemLookup` / `AppHelper.setorPermitido` |
| Quantidades / teto | `FaltaEstoqueQuantidade` |
| Modal | `FaltaEstoqueDialogView` / `FaltaEstoqueDialogController` |
| Socket | `SeparacaoFaltaRepository` / `SeparacaoFaltaEstoqueService` (`consultar`/`registrar` e `consultarCorrecao`/`corrigir`) |
| Correção V15 | `ExpedicaoSeparacaoFaltaCorrecaoContextoModel` / `ExpedicaoSeparacaoFaltaCorrecaoModel` |
| Validação no salvar | `SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque` |
| Excluir `QE` sem descontar físico | `SeparacaoCarrinhoValidacao.quantidadeSeparacaoAposRemover` |
| Lixeira / reconferir | `SeparacaoRemoverItemService.prepararQuebras` e `cancelarQuebra` usam `CancelamentoQuebra`. `removeAllItensCart` preserva `QE` ao reconferir. |
| Grade: linha `QE` âmbar + triângulo F9; só lixeira | `SeparacaoCarrinhoGridController.rowColor` / `SeparacaoCarrinhoGridSource._actions` |
| Finalizar (não cria Conferir) | `SepararFinalizarService` |
| HTTP atual | `/health` e `/expedicao/versaoapp` |
