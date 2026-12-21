# Contratos do coletor Windows

O coletor usa Socket.IO para as operações de expedição. Por HTTP, testa `/health` na configuração da API e consulta `/expedicao/versaoapp` ao abrir. Consulte o [contrato HTTP](./consulta-http.md) e a [política de versões](../versoes.md).

Esta pasta descreve o contrato **deste app**: o que montamos em Dart, o canal do pedido, a página que o servidor aplica e como o erro chega na tela.

Fonte no servidor: `D:\Developer\Node\expedicao-server\docs\contratos`. Comunicação: `docs/comunicacao.md`. Proteções: `docs/socket/protecoes-cliente.md`. Dois Flutter consomem o mesmo servidor. Mudança de nome de evento ou de envelope quebra os dois.

Para entender o que muda na grade, consulte [F7 e F8 por setor](../separacao/f7-f8-por-setor.md). A recuperação dos lotes e do encerramento do carrinho exige o servidor com [V000029](./separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029). O desktop prepara os comandos em [LoteSeparacao](../../lib/src/service/lote_separacao.dart) e confere a versão e os recibos em [EdicaoCarrinhoSeparacaoRepository](../../lib/src/repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart).

A [bipagem individual e a recuperação do F9](bipagem-separacao.md) exigem a V000051.

O F4 e o F12 da conferência exigem a V000054 para [identificar a pausa e resolver tentativas interrompidas](./finalizacao-conferencia.md#recuperação-do-f4-e-do-f12). O histórico detalhado exige a V000055 em todas as instâncias da API.

## Leia nesta ordem

1. [Consulta Socket.IO](./consulta-socket.md) — envelope, canal `${socket.id} <evento>`, `Data` / `Error`
2. [Paginação](./paginacao.md) — sem `LIMIT` o servidor corta em 1500
3. [Where](./where.md) — `QueryBuilder.buildWhereList()` e operadores
4. [Consultas](./consultas.md) — eventos `*.consulta` / `*.select` / `*.listen` usados aqui
5. [Conversão de unidade](./conversao-unidade.md) — `Codigo` no banco, `CodigoBarras` no JSON; carga do documento; bip
6. [Listen da situação](./listen-situacao.md) — inventário de todos os `*.listen`; insert/quantidade `allEvent: false`; faixa `allEvent: true`
7. [Proteções do servidor](./protecoes-servidor.md) — já no ar; emergência **já neste desktop**; ainda não. Fonte: `docs/socket/protecoes-cliente.md`. Regras 26–27. Falta de estoque (28–39) **não** é proteção de lista: [feature](../feature/falta-estoque/README.md)
8. [Chave de Item](./item-chave.md) — `itemSequenceKey` / `sameGridItem`; excluir e separar/conferir tudo
9. [Setor de estoque](./setor-estoque.md) — bind `CodSetorEstoque` usuário × produto; só se os dois forem `> 0`; `null`/`0` libera. Vale no scan, na exclusão, no registro de falta e nos lotes F7/F8 da separação
10. [Recuperar carrinho e itens](./recuperar-carrinho.md) — F11 da V000032 na tela inicial e em edição, reserva por sessão, contagem física na retomada e autorização de supervisão
11. [Agrupar carrinho](./agrupar-carrinho.md) — F6 destino / F7 assistente; só conferência; não move item
12. [Modais](./modais.md) — `Navigator.pop` / `DialogCloseGuard`; `Get.back()` não fecha loading. Bloqueio de falta por ocorrência da linha: fonte `docs/socket/falta-estoque-cliente.md#bloqueio-por-ocorrência-da-linha-contrato-do-coletor` no servidor.
13. [Erros](./erros.md) — `AppError.fromSocket` / `display`
14. [Consulta HTTP](./consulta-http.md) — `Page`, `Offset`, `Limit`
15. [Estudo de novembro de 2026 — Concorrência e idempotência](./concorrencia-idempotencia.md) — dois coletores, autocommit, riscos de duplicação e proposta de contrato
16. [Estudo de novembro de 2026 — Item e totais sob concorrência](./item-totais-concorrencia.md) — contador monotônico, recomposição transacional, versões e ajustes propostos no desktop
17. [Separar tudo / conferir tudo](./separar-conferir-tudo.md) — F7 por setor, versão de edição e saldo por produto e unidade
18. [Reconferir tudo](./reconferir-tudo.md) — F8 transacional por setor na separação, preservação de faltas e releitura
19. [Excluir/cancelar item](./excluir-cancelar-item.md) — saldo individual, seleção antiga, unidades e erro após commit
20. [Estudo de novembro de 2026 — Erros após gravação](./erros-pos-gravacao.md) — commit sem resposta de sucesso, lacuna em erro de negócio individual e política proposta
21. [Estudo de novembro de 2026 — Recuperação de grades e totais](./recuperacao-grades-totais.md) — limites da validação estrutural e liberação com agregado persistido inconsistente
22. [Cancelamento integral](./cancelamento-carrinho.md) — condições de abertura, diagnóstico após F6 e auditoria
23. [Salvamento do carrinho](./salvamento-carrinho.md) — F12 transacional, histórico, recibo e recuperação
24. [F12 do documento de separação](./finalizacao-separacao.md) — comando único, recibo e recuperação com V000026

## Código neste app

| Contrato | Dart |
| --- | --- |
| Envelope de consulta | `AppSocketConfig.queryMapped` (`Where` lista). `SendQuerySocketModel` é DTO legado (Where string) |
| Envelope de mutação | `lib/src/model/send_mutation_socket_model.dart`, `send_mutations_socket_model.dart` |
| `Where` / `OrderBy` / página | `lib/src/model/pagination/query_builder.dart` |
| `LIMIT` / `OFFSET` / `PAGE` | `lib/src/model/pagination/pagination.dart` |
| Junta páginas de 500 | `lib/src/model/pagination/paged_query.dart` (`QueryBuilder.allRows`) |
| Conexão | `lib/src/app/app_socket_config.dart` (`queryMapped` / `mutateMapped`) |
| HTTP | `lib/src/app/app_client_http.dart` |
| Erro | `lib/src/app/app_error.dart` |
| Pedido de lista | `lib/src/repository/**/*_repository.dart` — `queryMapped` / `mutateMapped` |
| Broadcast | `lib/src/repository/socket_event_repository.dart` — `*_event_repository.dart` escuta `<evento>.listen` |
| Emergência do servidor | `ServidorEmergenciaService` — `servidor.emergencia.listen`, `allEvent: true` |
| Situação + `allEvent` | `lib/src/app/app_socket_listen_log.dart`, `aplicarSituacao` em `SepararController` / `ConferirController` |
| `Item` `00001` vs `1` | `lib/src/app/app_helper.dart` (`itemSequenceKey`, `sameGridItem`) |
| Conversão `Codigo` | `AppHelper.conversaoCodigo` / `sameBarCode`; `_itemUnids` no grid; atalho `X*codigo` em `AppScanQuantidade` |
| Setor estoque / conferência | `AppHelper.setorPermitido`; separação por setor de estoque e conferência por responsabilidade no servidor; falta: `FaltaEstoqueItemLookup` |
| Recuperar carrinho / itens | [PercursoSeparacao.prepararRecuperacao](../../lib/src/service/percurso_separacao.dart) valida a origem e relê o destino. [PreviaRecuperacao e TentativaRecuperacao](../../lib/src/repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart) consultam as versões, enviam o comando e conferem o recibo. |
| Agrupar carrinho | `CarrinhoPercursoEstagioAgruparService`; F6 destino, F7 assistente |
| Fechar modal | `lib/src/app/app_dialog_close.dart` — não usar `Get.back()` no loading |
| Snackbar | `LoadingProcessDialogGenericWidget` usa `AppError.display` |

## Três papéis

| Papel | Sufixo | Canal de pedido | Resposta |
| --- | --- | --- | --- |
| Consulta | `*.consulta`, `*.select` ou consulta específica como `separacao.carrinho.contexto` | `${socket.id} <evento>` | `Session`, `ResponseIn`, `Data` |
| Mutação | Comando como `separacao.carrinho.recuperar` ou `*.insert` / `*.update` / `*.delete` | `${socket.id} <evento>` | `Session`, `ResponseIn`, `Mutation` e avisos `*.listen` previstos para cada operação |
| Escuta | `*.listen` | o coletor **não** emite; só escuta o nome do canal | payload da família daquele canal |

`consulta` lê a view (joins, nomes, totais). `select` lê a tabela física. Os dois usam o mesmo envelope.

A conexão **não** exige token (regra 26). HTTP e Socket.IO aceitam qualquer origem. Não preencher `handshakeAuth` até o servidor migrar. Emergência: [proteções](./protecoes-servidor.md).

## Conferência

[Bipagem, lixeira, F7, F8 e F5 da conferência](./leituras-conferencia.md)

[Finalização do documento pelo F12 e consulta do recibo](./finalizacao-conferencia.md)

[Cancelamento transacional do carrinho e recuperação após queda](./cancelamento-conferencia.md)

[Salvamento transacional do carrinho e recuperação do F10](./salvamento-conferencia.md)

## Falta de estoque e cancelamento

Consulte o [fluxo do F9](../feature/falta-estoque/README.md) e o [contrato de cancelamento](./cancelamento-carrinho.md).

- O F9 usa `separacao.falta.*` com a sessão do operador. A correção substitui o total da linha. O desktop não lança `QE` pelo CRUD de itens nem por HTTP.
- A lixeira envia uma marca por `separacao.item.delete` com a `VersaoQuebra` original e o estágio em `SEPARANDO`. A releitura preserva a quantidade física.
- O cancelamento integral envia uma única mutação por `separacao.carrinho.cancelar`, inclusive com `Quebras: []`. A outra sessão recebe o [evento de atualização](./listen-situacao.md).
- O F12 relê a situação do documento. O servidor decide o fechamento e a criação da conferência. Reconferir tudo preserva as marcas de falta.
