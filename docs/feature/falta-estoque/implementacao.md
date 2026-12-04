# Implementação no coletor — falta de estoque

O que **já está** neste desktop de teste e o que ainda falta. Regras: [regras.md](./regras.md). Contrato Socket: [ajustes-servidor-socket.md](./ajustes-servidor-socket.md). Envelope e erros: [consultas](../../contratos/consultas.md), [erros](../../contratos/erros.md).

Modal **Registrar falta** (F9) no carrinho da separação, só em debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`. **Não** ligar na versão distribuída ao cliente. Não emular `QE` no insert/update de `separacao.item`. Excluir a marca: lixeira (`separacao.item.delete`) com o carrinho aberto.

Revisão: 2026-12-04 (regras 28–33 alinhadas ao servidor; V000013 é SQL no Carpello, não muda o par Socket).

## O que já está neste desktop

| Ponto | Onde |
| --- | --- |
| Gate de teste | `FaltaEstoqueFeature.habilitada` (`kDebugMode` ou `FALTA_ESTOQUE_TESTE`) |
| Botão + F9 no carrinho | `SeparacaoPage` / `SeparacaoController.btnRegistrarFalta` |
| Modal: código, produto, saldos, quantidade, observação | `FaltaEstoqueDialogView` |
| F12 confirma, ESC fecha (sem badge de F12) | `FaltaEstoqueDialogController.handleKeyEvent` |
| Lookup do item na lista + bind de setor | `FaltaEstoqueItemLookup` / `AppHelper.setorPermitido` |
| Contexto + registro Socket | `SeparacaoFaltaEstoqueService` → `SeparacaoFaltaRepository` |
| `SessionId` na Mutation | `AppSocketConfig.sessionId` (igual aos scans `SP`) |
| Retry com o mesmo UUID; `[50092]` gera UUID novo | `SeparacaoFaltaEstoqueService` |
| Teto no modal (`falta ≤ pedida − separado`) | `FaltaEstoqueQuantidade.cabeNaLinha` |
| Teto no scan e no F12 do carrinho | `SeparacaoController` / `SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque` |
| Relê documento e grade depois do sucesso | `SepararController.recarregarDocumento` + `_fillGridSeparacaoItens` |
| Não criar `Conferir` no Flutter | `addConferir` comentado |
| Situação `QE` | `ExpedicaoItemSituacaoModel.quebraEstoque` / `isQuebra` |
| `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` | `ExpedicaoSituacaoModel`; faixa indigo / deepOrange; `fechadaComFalta` bloqueia novo carrinho |
| Cancelar / reconferir **não** manda `CA` nem `delete` em `QE` | `SeparacaoCancelarItemService` / `SeparacaoReabrirItemService` / `SeparacaoRemoverItemService.removeAllItensCart` |
| Lixeira da linha `QE` | Confirmação **Excluir falta de estoque?**; `SeparacaoRemoverItemService.remove` → `separacao.item.delete`; `quantidadeSeparacaoAposRemover` (não desconta o físico); relê documento e grade. Linha âmbar + triângulo F9. Sem lápis. Sem evento `separacao.falta.delete` |

Handshake Socket **sem** token. HTTP da falta **não** entra em `AppClientHttp` (só `GET /health`).

## Tela (build de teste)

1. No **carrinho da separação**, botão **Registrar falta** (F9, com badge). Desligado se o carrinho estiver em visualização ou a separação `encerrada` (`SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`).
2. Modal: código do item (item da separação, produto ou barras). Só segue se existir na lista e passar no bind de setor.
3. Depois da validação: **código + nome** do produto. Sem linha de Item / UN / Local.
4. Saldos do contexto: `Pedida · Separada · Falta`.
5. Quantidade faltando (pode ser parcial; sugere o restante) e observação (motivo, 1–1000).
6. Confirmar: um envio, sem duplo toque. Sucesso só após a resposta. F12 confirma, ESC fecha.
7. Depois: relê consultas. `QE` aparece no carrinho com linha âmbar e o triângulo do F9; **não** soma no físico.
8. Lixeira da `QE` com o carrinho ainda `SEPARANDO`: confirmação **Excluir falta de estoque?**, `separacao.item.delete`, relê documento e grade. Não desconta o físico. Depois do F12 a lixeira continua `[50090]`. F9 de novo revive a mesma ocorrência. Reconferir tudo deixa a `QE` no carrinho.

## Contrato Socket (o que este app manda)

Envelope legado. Canal `${socket.id} <evento>`. Sem JWT.

| Evento | Papel | Coletor |
| --- | --- | --- |
| `separacao.falta.contexto` | `Where` → `Revisao`, saldos, produto | `queryMapped`. Where: `CodEmpresa`, `CodSepararEstoque`, `Item`, `CodUsuario`, `CodSetorEstoqueUsuario` |
| `separacao.falta.registro` | Um objeto em `Mutation` | `mutateMapped`. Servidor grava ocorrência + `QE` no mesmo commit |
| `separacao.item.delete` (linha `QE`) | Lixeira do carrinho | Mesmo evento do scan. Servidor lê a situação no banco: estágio `SEPARANDO` cancela ocorrência + `DELETE` da marca; depois do F12 → `[50090]`. Flag desligada também `[50090]`. Sem `separacao.falta.delete` |
| HTTP `/token` `/registros` | Teste interno da API | **Não** usar |
| `POST /scans` | Scan físico + vínculo | Desligado; não usar para falta |

Quantidades: **string** decimal (`"3.0000"`), até 14 + 4 casas, sem vírgula/expoente.

Registro: `CodEmpresa`, `CodSepararEstoque`, `Item` (5 dígitos), `Operacao` (UUID), `Total`, `RevisaoEsperada`, `Motivo` (1–1000), `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId` (sessão do operador). Sem `SessionId` o servidor usa `Session` do envelope; sem os dois → `[INVALID_PAYLOAD]`. Não enviar `Situacao`, `QE` nem o `CodSetorEstoque` do produto.

Erros na UI: `AppError.display` / `MessageDialogView.showError`. `[50092]` recarrega o contexto e pede de novo; **não** soma. `[50090]` permissão/estágio/já tem ocorrência/`QE` no insert/update, ou lixeira depois do F12 / flag desligada / ocorrência ambígua / autor diverge. `[50091]` UUID divergente ou excesso; `[NOT_FOUND]` flag desligada no par `separacao.falta.*`.

## O que não fazer

1. Botão “Registrar falta” na APK / instalador de cliente.
2. `separacao.item.insert` ou `update` com `Situacao = QE`. Excluir a marca é o `delete` legado, não insert/update.
3. Fabricar vínculo scan↔linha (`Item` de `ItemSeparacaoEstoque` é o scan ou a marca `QE`, não a linha pedida).
4. Enviar destinatário, permissões, senha, token ou atestado. `CodUsuario` e `SessionId` **sim**.
5. Tratar “o evento existe” ou `/token` HTTP como “feature pronta”.
6. Gerar UUID novo a cada retry. Timeout **não** prova rollback.
7. Somar faltas no `[50092]`.
8. Converter `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` em `SEPARADO` / `CONFERIDO`.
9. Inserir scan das unidades faltantes para “fechar” a conferência.
10. Usar `POST /scans` para quantidade faltante.
11. Filtrar `QE` no F12 do lote `FN` para “ajudar”; o servidor preserva.
12. Inventar `separacao.falta.delete` ou mandar `CA` na `QE` para “limpar” a falta. Exclusão = lixeira (`separacao.item.delete`) com o carrinho aberto; o servidor faz `DELETE`.
13. Subtrair a quantidade da `QE` de `quantidadeSeparacao` da demanda ao excluir: a marca **não** entra no físico. A lixeira já usa `quantidadeSeparacaoAposRemover`.

## Lacunas que ainda valem

O Socket não quebra se o servidor devolver o alfabeto novo. Falta o que está abaixo.

| Ponto | Hoje | Risco / pendência |
| --- | --- | --- |
| `QuantidadeFaltaEstoque` em `separar.item.consulta` | Mapeada (0 se a coluna não vier) | Teto do scan e o lookup usam a coluna por linha quando `> 0`; senão caem na `QE` do carrinho. F12 continua na grade de `QE`. Sem a coluna (outras linhagens) o teto local não muda |
| `separar.progresso.consulta` | Este app **não** emite | Totais na tela são da grade (por linha). O progresso Socket soma o documento: excesso cobre na UI, não no F12 |
| F12 do documento com ocorrência **ativa** (regra 33) | Coletor não cria `Conferir` | Com V000006: silêncio, documento fica `SEPARANDO`. Com V000013 (Carpello): o ensaio SQL fechou 7+3 e gerou conferência das 7. Relê documento/listen; silêncio sem situação nova **não** é sucesso |
| Conferência | Continua só com físico | Falta total não deve abrir conferência vazia; `[50014]` já recusa carrinho sem `ItemConferir` |
| Homologação neste repo | Não executada | Aceite 7+3, falta total, duplo toque, dois operadores: nenhum cenário de tela rodou aqui. O SQL da V000013 no Carpello não substitui o teste do coletor |
| V000010 | Rascunho no servidor | Devolução comercial / `ItemOrcamentoBalcaoAlterado`. O agente Flutter **não** aplica migração |

`aplicarSituacao` grava a string do listen. **Não** traduzir para `SEPARADO`. Desconhecido = incompatível, não concluído.

## Código

| Papel | Dart |
| --- | --- |
| Gate | `FaltaEstoqueFeature` |
| Situação do documento | `ExpedicaoSituacaoModel` (`separadoParcial`, `pendenciaEstoque`, `fechadaComFalta`) |
| Situação do item | `ExpedicaoItemSituacaoModel` (`quebraEstoque`, `isQuebra`) |
| Lookup + setor | `FaltaEstoqueItemLookup` / `AppHelper.setorPermitido` |
| Quantidades / teto | `FaltaEstoqueQuantidade` |
| Modal | `FaltaEstoqueDialogView` / `FaltaEstoqueDialogController` |
| Socket | `SeparacaoFaltaRepository` / `SeparacaoFaltaEstoqueService` |
| Validação no salvar | `SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque` |
| Excluir `QE` sem descontar físico | `SeparacaoCarrinhoValidacao.quantidadeSeparacaoAposRemover` |
| Lixeira / reconferir | `SeparacaoRemoverItemService.remove` (inclui `QE`); `removeAllItensCart` **exclui** `QE`; cancelar o carrinho chama `removeQuebrasDoCarrinho` **antes** de fechar o estágio |
| Grade: linha `QE` âmbar + triângulo F9; só lixeira | `SeparacaoCarrinhoGridController.rowColor` / `SeparacaoCarrinhoGridSource._actions` |
| Finalizar (não cria Conferir) | `SepararFinalizarService` |
| HTTP atual | `AppClientHttp.ping` → `/health` |
