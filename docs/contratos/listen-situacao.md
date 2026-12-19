# Listen da situação e da grade

O servidor **não** tem canal `*.situacao.listen`. A situação viaja no payload (`Situacao` em `Mutation` / `Data`).

O cliente **não** emite `*.listen`. Só escuta o nome do canal, sem `socket.id`. O corpo no fio é JSON string. Catálogo no servidor: `docs/socket/listen.md`.

Três famílias coexistem. `BasicEventModel.parse` lê `Mutation` ou `Data` na mesma lista. `Session` vazio não filtra o emissor; `Session` igual ao `socket.id` é ignorado, salvo `allEvent: true`.

| Família | JSON | Neste coletor |
| --- | --- | --- |
| `ExpedicaoMutationListenEvent` | `{ "Mutation": [ … ] }` | `separar.*.listen` |
| `ExpedicaoMutationBasicEvent` | `{ "Session", "ResponseIn", "Mutation": [ … ] }` | conferir, conferência, estágio, `separacao.item` |
| `ExpedicaoBasicListenEvent` | `{ "Data": [ … ] }` | `POST /expedicao/separacao/notify` → `separar.update.listen`; **`servidor.emergencia.listen`** (sem `Session`) |

Não unificar as três. Canal de emergência: [proteções](./protecoes-servidor.md) (regra 27).

O servidor emite `*.listen` para **todos** os sockets, inclusive quem gravou. O coletor, por padrão, **ignora a própria sessão**.

```dart
// SocketEventRepository.dispatch
if (basicEvent.session == sessionId && !listener.allEvent) continue;
```

`allEvent` default é `false`.

## Regra

A mutação **já atualizou a tela** na resposta? Então o listen da própria sessão **não** entra (`allEvent: false`).

A tela **não** aplicou o campo (faixa de situação)? Então o próprio update entra (`allEvent: true`).

| Já fez na resposta da mutação | `allEvent` | Se ligar `true` |
| --- | --- | --- |
| `addGrid` / `removeGrid` | `false` | Linha duplicada. Fecha e abre a tela e a quantidade volta a bater. |
| Soma `quantidadeConferida` | `false` | Quantidade dobrada (listen chega antes; a soma local usa o total já atualizado). |
| Só `updateGrid` de situação (faixa / linha do carrinho) | `true` | Sem isso a faixa fica `SEPARANDO` até reabrir. |

Insert/delete/update de **outro** coletor no mesmo documento continuam chegando com `allEvent: false`.

Não “consertar” duplicata só com `alreadyInGrid` no listen de insert e deixar `allEvent: true`: o listen pode chegar **antes** do `addCart` local.

`Item` `6` vs `00006`: [chave de Item](./item-chave.md). Grade: `sameGridItem`. Mutação/`WHERE`: `itemSequenceKey`.

No `for` da mutation: `continue`, nunca `return`.

Dialog “finalizado/cancelado por outro usuário”: só se `!AppSocketListenLog.isOwnSession`.

## Inventário neste coletor

### Separação

| Canal | Controller | Evento | `allEvent` | O que faz |
| --- | --- | --- | --- | --- |
| `separacao.finalizar.listen` | `SepararController` | update | `true` | [Fechamento manual ou automático](./finalizacao-separacao.md) atualiza documento, percurso e grades. Ao concluir um percurso observado, confira o recibo persistido. |
| `separar.update.listen` | `SepararController`, `SeparacaoController` | update | `true` | Faixa de situação e [bloqueio do documento cancelado](#cancelamento-da-separação-pelo-erp) |
| `separar.item.consulta.update.listen` | `SepararController` | update | `false` | `updateGrid` quantidade a separar. A bipagem local já releu o saldo do produto. |
| `carrinho.percurso.estagio.insert.listen` | `SeparadoCarrinhosController` | insert | `false` | `addGrid` na lista de carrinhos. `addCart` local já fez. |
| `carrinho.percurso.estagio.update.listen` | `SeparadoCarrinhosController`, `SeparacaoController` | update | `true` | Situação do carrinho (`SEPARANDO`/`SEPARADO`) |
| `carrinho.percurso.estagio.delete.listen` | `SeparadoCarrinhosController` | delete | `false` | `removeGrid`. Cancelar local já fez. |
| `separacao.carrinho.separarTudo.listen` | `SepararController` | update | `false` | `ItensAdicionados` solicita releitura do documento e carrinho sem eventos individuais. |
| `separacao.carrinho.reconferirTudo.listen` | `SepararController` | update | `false` | `ItensRemovidos` solicita releitura de grades e totais na mesma empresa e separação, inclusive em outro setor ou carrinho. |
| `separacao.item.insert.listen` | `SeparacaoController` | insert | `false` | `addGrid` no carrinho. Exigir SP, empresa, separação, carrinho, percurso e estágio exatos. Ignorar a própria sessão. |
| `separacao.carrinho.abrir.listen` e `separacao.carrinho.reabrir.listen` | `SepararController` | update | `false` | Outra sessão relê o documento e a grade após o commit de `SEPARANDO` na mesma empresa e separação. A origem confere o recibo e relê o estágio. |
| `separacao.iniciar.listen` | `SepararController` | update | `false` | Outra sessão iniciou o documento pelo [F4](./consultas.md#f4-da-separação). Reconsultar cabeçalho, percurso e grades. Confirmar um percurso existente sem alteração não gera novo aviso. |
| `separacao.carrinho.recuperar.listen` e `separacao.carrinho.recuperar.itens.listen` | `SepararController` | update | `false` | Outra sessão relê documento, percurso, carrinhos e grades após o [F11](./recuperar-carrinho.md). Ao iniciar em `AGUARDANDO`, o servidor também tenta avisar a lista por `separar.update.listen` após o commit. A tela de origem relê o documento pelo recibo, mesmo se o aviso da lista falhar. |
| `separacao.carrinho.salvar.listen` | `SepararController` | update | `false` | A outra sessão relê o documento e o carrinho. `SEPARADO` é a situação do estágio. A sessão de origem relê após o recibo. |
| `separacao.carrinho.cancelar.listen` | `SepararController` | update | `false` | A outra sessão relê o documento e o carrinho se empresa e separação coincidirem. `CANCELADA` refere-se ao estágio. |
| `separacao.item.delete.listen` | `SeparacaoController` | delete | `false` | `removeGrid`. Remover local já fez. |
| `separacao.item.update.listen` | — | update | bound, **sem listener** | Edição de item na separação não está implementada. |

Não escutar `separar.item.update.listen`. O picking usa `separar.item.consulta.update.listen`.

### Conferência

| Canal | Controller | Evento | `allEvent` | O que faz |
| --- | --- | --- | --- | --- |
| `conferencia.finalizar.listen` | `ConferirController` | update | `true` | [F12](./finalizacao-conferencia.md) relê documento, percurso, grades e modais após commit. A origem trata avisos tardios após timeout. |
| `conferir.update.listen` | `ConferirController`, `ConferirCarrinhosController`, `ConferenciaController` | update | `true` | `aplicarSituacao`. A faixa é `ConferirCarrinhosController`. |
| `conferir.item.update.listen` | `ConferenciaController` | update | `false` | Quantidade a conferir. O bip / conferir tudo já somou. |
| `conferencia.carrinho.agrupar.listen` e `conferencia.carrinho.desagrupar.listen` | `ConferirController` | update | `false` | Recarrega a conferência, as grades e o destino do modal aberto. A própria sessão usa o recibo. |
| `conferencia.carrinho.cancelar.listen` | `ConferirController` | update | `false` | [Cancelamento CO](./cancelamento-conferencia.md) relê documento, grades e modais. |
| `conferencia.carrinho.salvar.listen` | `ConferirController` | update | `false` | [F10](./salvamento-conferencia.md) relê o documento, as grades e os modais abertos. |
| `conferencia.carrinho.abrir.listen` | `ConferirController` | insert | `false` | Relê documento, percurso e ambas as listas da conferência. A sessão local relê após o recibo. |
| `carrinho.percurso.estagio.update.listen` | `ConferidoCarrinhosController`, `ConferirCarrinhosController`, `ConferenciaController` | update | `true` | Situação do carrinho. Sem `addGrid` se a linha já existe; própria sessão não insere linha nova. |
| `carrinho.percurso.estagio.delete.listen` | `ConferidoCarrinhosController` | delete | `false` | `removeGrid` |
| `conferencia.item.insert.listen` | `ConferenciaController` | insert | `false` | `addGrid`. O bip / conferir tudo já fez. Ignora `SessionId` da linha. |
| `conferencia.item.update.listen` | `ConferenciaController` | update | `false` | `updateGrid` (não `addGrid`) |
| `conferencia.item.delete.listen` | `ConferenciaController` | delete | `false` | `removeGrid` |

### Bound no repositório, **sem** listener de tela

Estes binds existem (`*_event_repository.dart`) e o servidor emite. Nenhuma tela deste coletor registra callback hoje.

| Repositório | Canais |
| --- | --- |
| `CarrinhoPercursoAgrupamentoEventRepository` | `carrinho.percurso.agrupamento.*.listen` — canal legado sem uso nos comandos de agrupamento. [Agrupar](./agrupar-carrinho.md) |
| `CarrinhoEventRepository` | `carrinho.*.listen` |
| `ArmazenarEventRepository` / `ArmazenarItemEventRepository` | `armazenar.*.listen` |
| `CancelamentoEventRepository` | `expedicao.cancelamento.*.listen` |
| `UsuarioEventRepository` | `usuario.*.listen` |
| `SepararEventRepository` insert/delete | `separar.insert.listen`, `separar.delete.listen` (só o **update** tem listener) |
| `ConferirEventRepository` insert/delete | idem |
| `SepararItemEventRepository` insert/delete | só o **consulta.update** tem listener |

Se ligar listener nestes canais: insert/delete `allEvent: false`; situação `allEvent: true`; nunca `addGrid` na própria sessão.

### Emergência (global, não é tela)

| Canal | Serviço | `allEvent` | O que faz |
| --- | --- | --- | --- |
| `servidor.emergencia.listen` | `ServidorEmergenciaService` | `true` | **Já neste desktop.** Mostra `Mensagem`. `Acao=desconectar` para tráfego e pede reconectar. Sem `Session`. [Proteções](./protecoes-servidor.md) |

## Erros que já aconteceram

| Sintoma | Causa | Contrato |
| --- | --- | --- |
| Dois carrinhos iguais | insert de estágio `allEvent: true` + `addCart` | esta página |
| Item bipado duas vezes | `separacao.item.insert` próprio **ou** `separar.item.consulta.update` `allEvent: true` aplicando novamente a leitura | esta página |
| Faixa não muda | `separar.update` / `conferir.update` `allEvent: false`, ou `fromJson` da tabela na view | esta página |
| Excluir item some e volta ao reabrir | `Item = '1'` no `select`; tabela `'00001'`; `removeGrid` local | [chave de Item](./item-chave.md) |
| Conferir tudo não atualiza | `inserted.item == consulta.item`; listen próprio ignorado | [chave de Item](./item-chave.md) |

Payload da situação: só `CodEmpresa`, `CodSepararEstoque` / `CodConferir`, `Situacao`. Não usar `ExpedicaoSepararModel.fromJson` no listen.

## Código

| Papel | Dart |
| --- | --- |
| Bind + filtro de sessão | `lib/src/repository/socket_event_repository.dart` |
| Log `[SOCKET-LISTEN]` | `lib/src/app/app_socket_listen_log.dart` (`isOwnSession`) |
| Situação da separação | `SepararController.aplicarSituacao` |
| Situação da conferência | `ConferirController.aplicarSituacao` → cabeçalho em `ConferirCarrinhosController` |
| Grade sem duplicar | `addGrid` recusa chave repetida (`sameGridItem` / `codCarrinhoPercurso` + `item`) |
| Emergência | `ServidorEmergenciaService` — `servidor.emergencia.listen`, `allEvent: true` |

Depois de salvar/reabrir carrinho a tela consulta o documento (`separar.consulta` / `conferir.consulta`).

Este coletor **não** escuta `separar.consulta.listen` (timer periódico do servidor). Não disparar `separar.consulta` no mesmo tick — a grade usa o `Data`/`Mutation` dos listens de situação e item.

### Limites da sincronização

A trigger 02 cria `Conferir` / `ConferirResumo` / `ItemConferir` diretamente no SQL e **não** emite `conferir.insert.listen` nem `conferir.item.insert.listen`. Também não existe `conferir.consulta.listen` periódico. Para enxergar uma conferência recém-criada, consultar novamente `conferir.consulta` ou `carrinho.conferir.consulta` no fluxo de atualização da lista; não voltar a criar a conferência no cliente.

O desktop escuta `separacao.falta.registro.listen` e `separacao.falta.correcao.listen`. O aviso informa `Session`, `ResponseIn` e `Mutation` com empresa, separação, item e operação. O desktop guarda até 256 avisos recentes por servidor, canal, empresa, documento e UUID, mesmo se a sessão mudar. Na exclusão usa a sessão emissora e `ResponseIn` no lugar do UUID. Uma falha de releitura permite processar o aviso novamente. O socket ignora a sessão local e filtra pelo servidor, empresa e documento monitorados. Também trata `separacao.item.delete.listen` com situação `QE`. Os três avisos remotos acionam a releitura coordenada do documento, saldos e carrinhos, preservando validações, pendências e bloqueios do ERP. Falha na leitura mantém a revisão pendente. Receber um aviso nunca repete a gravação.

O cancelamento integral do carrinho tem canal próprio. `separacao.falta.registro` grava `QE` no SQL e **não** emite `separacao.item.insert.listen`. Depois do sucesso este desktop relê o documento e a grade do carrinho. A lixeira da `QE` (`separacao.item.delete`) emite os **mesmos** listens do scan (`separacao.item.delete.listen`, `separar.item.consulta.update.listen`, `allEvent: false`); o coletor de origem **relê** documento e grade, em vez de só `removeGrid`. `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` viajam em `Situacao` no listen já existente (`separar.update.listen`) — `aplicarSituacao` grava o texto; a faixa usa indigo / deepOrange. **Não** traduzir para `SEPARADO`. `fechadaComFalta` / `encerrada` impedem novo carrinho e **Recuperar Carrinho** (F11). [Falta de estoque](../feature/falta-estoque/README.md).

Insert de estágio emite `separar.update.listen`, mas não `carrinho.percurso.update.listen`; este último sai no **update** do estágio. Delete de estágio não emite `separar.update.listen`. Ao abrir estágio `CO`, o reload de separação filtra origem `SE` e pode emitir `Mutation` vazia; isso não é ordem para apagar a grade.

## Cancelamento da separação pelo ERP

Antes de cancelar, o ERP pode reservar a separação por **10 segundos**. A faixa laranja avisa o operador na separação e no carrinho. A grade continua visível. A edição, a abertura e o leitor ficam bloqueados. Em caso de erro, clique na faixa para consultar novamente.

- Na entrada, na reconexão e antes de cada gravação da separação em edição, o desktop chama `separacao.cancelamento.consulta` com `Session` igual a `socket.id`, `ResponseIn` e `Where` com as duas chaves inteiras positivas `CodEmpresa` e `CodSepararEstoque` em pares `key` e `value`.
- A resposta tem uma linha em `Data` com as duas chaves, `Situacao`, `Bloqueado` booleano e `SegundosRestantes` inteiro de 0 a 10. Se o documento estiver ausente (`Data: []`), a resposta for inválida ou a consulta falhar, a edição permanece bloqueada.
- A consulta atual precisa confirmar `Bloqueado=false` **e** uma situação editável. Em `AGUARDANDO`, o F4 pode iniciar, o F11 inicial pode iniciar e recuperar e o F5 segue a regra de observação. A bipagem, as alterações do carrinho e o fechamento exigem `SEPARANDO`. Continuam valendo as validações de percurso, estágio, operador e setor.
- Após aborto, expiração ou reconexão, a situação confirmada atualiza o cabeçalho compartilhado. Em `EM PAUSA`, `SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CONFERIDO` ou outra situação sem edição, o operador pode consultar o carrinho. O leitor e os atalhos de alteração permanecem bloqueados. Para reconsultar, clique na faixa. Um aviso atrasado não reabre um documento encerrado. `CANCELADA` é definitiva.
- A revisão física de uma recuperação F11 já confirmada permanece disponível no histórico, respeitando a reserva e as permissões do servidor. Resolver uma pendência pelo UUID ou confirmar a revisão não autoriza novas bipagens nem repete a recuperação.
- O aviso `separacao.cancelamento.listen` é JSON textual com a mesma lista em `Data`, sem sessão, mutação ou token. O monitor filtra endereço, empresa e separação. Uma reserva interrompe a bipagem e impede novos envios, inclusive pedidos que aguardam conexão. A liberação e o fim do prazo disparam consulta. O relógio local nunca autoriza a edição. Uma resposta anterior a outro aviso ou à desconexão não libera a tela.
- Antes de emitir uma gravação, o coletor consulta cada documento uma vez por pedido e confere novamente o bloqueio local, a sessão e a conexão. Uma consulta sem resposta impede o envio. A reserva, o progresso e a confirmação da revisão física F11 também passam pela consulta preventiva. A liberação da revisão e as consultas de conciliação continuam disponíveis. O SQL decide qualquer disputa entre a leitura e a gravação.
- Avisos repetidos de bloqueio não prolongam o prazo local. Liberações simultâneas compartilham uma consulta. Uma confirmação de `CANCELADA` da mesma conexão prevalece inclusive quando chega depois de uma leitura mais recente. Respostas de uma conexão encerrada são descartadas.
- A partir da V000046, o servidor mantém pendentes os avisos finais até a emissão por instância. Uma interrupção pode repetir a emissão. O protocolo não confirma o recebimento por cada coletor. A releitura na reconexão e a verificação antes de gravar continuam necessárias.
- O servidor precisa oferecer esse contrato antes de atualizar o desktop. Gravações já enviadas dependem da validação transacional do servidor. Não há reenvio automático.

O ERP só chama `POST /expedicao/separacao/notify` depois de confirmar a transação. O desktop recebe a confirmação em `separar.update.listen`. O aviso é uma string JSON com `Data` contendo as linhas de `separar.consulta`, sem `Session` nem `Mutation`. Cada linha deve corresponder à empresa e à separação abertas.

O ERP bloqueia o cancelamento enquanto houver um estágio SE salvo, inclusive agrupado. Um estágio reaberto pelo F6 deixa de contar como salvo. O cancelamento individual em `separacao.carrinho.cancelar.listen` só indica a situação do estágio. O desktop consulta o cabeçalho para decidir a situação do documento.

Ao receber `CANCELADA` no documento, a tela principal e o carrinho mostram **Separação cancelada. Apenas consulta.** O leitor perde o foco e o coletor bloqueia edições, inclusive o F5. O bloqueio persiste diante de avisos atrasados de estágio ou documento. Antes de emitir uma gravação, o coletor verifica o endereço da API, a empresa e a separação. Outra sessão na mesma API mantém a proteção. Um comando já enviado depende da decisão do servidor.

Na notificação e na reconexão, o desktop relê o cabeçalho, os produtos, os carrinhos e o estágio e itens da janela aberta. Uma separação cancelada dispensa percurso aberto e recibo de finalização. Se a leitura falhar, os dados podem continuar desatualizados e a edição permanece bloqueada. O coletor mantém o histórico e as pendências de conciliação, sem repetir a gravação nem deduzir seu resultado do cancelamento.

## Reconexão e demais avisos

Reassociar listeners não recupera, por si só, alterações ocorridas enquanto o app estava desconectado. `AppSocketConfig` agora aciona `SocketRecovery` após reconexão: relê o documento e o carrinho aberto, substitui as grades e bloqueia gravação até a conferência do estado. Mudanças recebidas durante a leitura permitem até três passagens para evitar aplicar snapshot desatualizado; falha mantém a pendência. Não há polling por tick do listen. [Recuperação e limites](./consulta-socket.md#recuperação-da-conexão-e-gravação-incerta).

Canal de emergência: [proteções do servidor](./protecoes-servidor.md). `allEvent: true`. Sem prefixar `socket.id`.

Cruzado no servidor: insert/update de estágio também emite `separar.update.listen`. `conferir.update.listen` sai de `conferir.update` e de `PUT /expedicao/conferir/notify`. Envelope: [consulta Socket.IO](./consulta-socket.md). Catálogo: [consultas](./consultas.md). Overlay: [modais](./modais.md). `Item`: [chave de Item](./item-chave.md). Setor: [setor de estoque](./setor-estoque.md).

## Log no console

Filtro: `SOCKET-LISTEN`. Canais: situação, estágio, `separacao.item`, `conferencia.item`, `separar.item.consulta.update`, `conferir.item.update`, `servidor.emergencia`.

| Linha | Significado |
| --- | --- |
| `RECEBIDO canal=…` | O pacote chegou neste socket |
| `PARSE … propriaSessao=true` | Decodificado |
| `APLICADO origem=…` | A UI aplicou (situação) |
| `IGNORADO propria sessao` | Esperado em insert/delete/quantidade. **Bug** em update de situação |
| `MUTATION_VAZIA` / `ERRO` | Canal chegou; JSON não deu para aplicar |

## Teste manual

1. Adicionar carrinho: **uma** linha. Insert próprio: `IGNORADO`.
2. Bipar um item: **uma** linha e quantidade somada **uma** vez. Insert e `*.item.consulta.update` / `conferir.item.update` próprios: `IGNORADO`.
3. Outro coletor no mesmo documento: carrinho e item aparecem lá.
4. Salvar o último carrinho: a faixa muda sem fechar. `APLICADO origem=SepararController` (ou `ConferirCarrinhosController`).
5. Separar tudo / conferir tudo: grade e totais mudam **sem** fechar. Listen próprio continua `IGNORADO`.
6. Excluir item, fechar e abrir o carrinho: a linha não volta.
7. Fechar e abrir o documento: totais iguais aos da tela.
