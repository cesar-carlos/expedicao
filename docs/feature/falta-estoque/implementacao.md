# Implementação no coletor — falta de estoque

Pontos levantados em 2026-12-01 e alinhados à resposta do servidor no mesmo dia. Contrato Socket **publicado para build de teste**. Modal na separação ligado só em debug / `--dart-define=FALTA_ESTOQUE_TESTE=true`. **Não** ligar na versão distribuída ao cliente.

Regras: [regras.md](./regras.md). Contratos vigentes deste app: [consulta HTTP](../../contratos/consulta-http.md), [consultas Socket](../../contratos/consultas.md), [erros](../../contratos/erros.md).

## O que este app já cumpre (sem a feature)

| Ponto do servidor | Neste desktop |
| --- | --- |
| Não lançar falta com `separacao.item` / `QE` | Não há `'QE'` no Dart |
| Não criar `Conferir` no Flutter | `addConferir` comentado (`SepararFinalizarService`) |
| `conferir.item.consulta` com `CodCarrinho` | `ConferirConsultaServices` manda o campo |
| Lista vazia ≠ conferência completa | Não usar `every()` em lista vazia como “tudo conferido” |
| Handshake Socket sem token de falta | `handshakeAuth` nulo; falta usa os mesmos eventos Socket, com `CodUsuario` |

Manter isso. Não “preparar” a feature emulando no Socket.

## O que não fazer

1. Botão “Registrar falta” na APK / instalador de cliente.
2. `separacao.item.insert` ou `update` com `Situacao = QE`.
3. Fabricar vínculo scan↔linha (`Item` de `ItemSeparacaoEstoque` é o scan ou a marca `QE`, não a linha pedida).
4. Enviar destinatário, lista de permissões, senha, token ou atestado de venda. `CodUsuario` **sim** (mesmo do processo).
5. Tratar “o evento existe” ou emissão de `/token` HTTP como “feature pronta”.
6. Gerar UUID novo a cada retry. Timeout **não** prova rollback.
7. Somar faltas no `[50092]`. Recarregar `separacao.falta.contexto` e pedir de novo ao operador.
8. Converter `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` em `SEPARADO` / `CONFERIDO`.
9. Inserir scan das unidades faltantes para “fechar” a conferência.
10. Usar `POST /scans` para quantidade faltante (é scan **físico** atômico; escritor único — não mandar o mesmo scan também no Socket).
11. Detectar suporte por versão inventada. Sem flags no servidor: `[NOT_FOUND]`; fluxos legados continuam.

## Contrato Socket publicado (build de teste)

Envelope legado. Canal `${socket.id} <evento>`. Sem JWT. Detalhe: [ajustes-servidor-socket.md](./ajustes-servidor-socket.md).

| Evento | Papel | Coletor |
| --- | --- | --- |
| `separacao.falta.contexto` | `Where` → `Revisao`, saldos, produto/unidade/local | `queryMapped`. Where: `CodEmpresa`, `CodSepararEstoque`, `Item`, `CodUsuario` |
| `separacao.falta.registro` | Um objeto em `Mutation` | `mutateMapped`. Servidor grava ocorrência + `QE` no mesmo commit |
| HTTP `/token` `/registros` | Teste interno da API | **Não** usar neste desktop |
| `POST /scans` | Scan físico + vínculo | Desligado; não usar para falta |

Quantidades: **string** decimal (`"3.0000"`), até 14 + 4 casas, sem vírgula/expoente.

Registro: `CodEmpresa`, `CodSepararEstoque`, `Item` (5 dígitos), `Operacao` (UUID), `Total`, `RevisaoEsperada`, `Motivo` (1–1000), `CodUsuario`. Campos extras recusados (`[INVALID_PAYLOAD]`).

Erros: `[50090]` permissão/estágio/`QE` no item; `[50091]` UUID divergente ou excesso; `[50092]` revisão mudou (recarregar); `[NOT_FOUND]` flag desligada.

HTTP da falta **não** entra em `AppClientHttp`. Este desktop hoje só usa HTTP em `GET /health`.

## Lacunas deste código se o servidor já gravar falta

O listen e a grade atuais **não** conhecem o alfabeto novo. Se um servidor de teste devolver essas situações, o app não quebra o Socket, mas a UI fica incompleta.

| Ponto | Hoje | Risco |
| --- | --- | --- |
| `ExpedicaoItemSituacaoModel` | Sem `QE` | Marca sem descrição; F12/cancelar não devem transformar `QE` em `FN`/`CA` — o servidor recusa, mas a tela pode tentar |
| `ExpedicaoSituacaoModel` | Sem `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` | Faixa mostra o texto cru; `colorIndicator` cai no default (laranja) |
| Comparar só `== SEPARADO` | Finalizar, recusar ação, cor verde | Documento parcial parece “ainda aberto” ou a ação segue quando o servidor já fechou parcial |
| `docs/contratos/erros.md` | `[50090]` / `[50091]` / `[50092]` / `[NOT_FOUND]` documentados | O Dart ainda não trata esses prefixos na UI da falta |
| `separar.progresso` / resumo | Este app **não** emite `separar.progresso.consulta` | Totais na tela são da grade local; `QE` não deve somar no físico |

`aplicarSituacao` grava a string que veio no listen. **Não** traduzir para `SEPARADO`. Quando implementar, acrescentar constantes e rótulos; tratar desconhecido como incompatível, não como concluído.

## Pontos para a implementação futura (primeira entrega)

Ordem sugerida, só após contrato **liberado**:

1. Modelos: `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`. Display separado de físico e falta. Não reusar `NÃO LOCALIZADO`.
2. `queryMapped` / `mutateMapped` nos eventos `separacao.falta.*` (mesmo `AppSocketConfig`). Guardar UUID + conteúdo da operação em trânsito (retry). Sem fila offline nesta entrega.
3. UI na **separação** (linha do pedido, não no scan do carrinho): modal com total + motivo. F12 confirma, ESC fecha. Impedir duplo toque.
4. `[50092]`: recarregar contexto e mostrar estado novo; o operador confirma de novo.
5. Depois do sucesso: reler consulta Socket (`separacao.item.consulta` / documento). Não depender de listen novo — o servidor **não** emite `separacao.item.insert.listen` neste comando.
6. Conferência: continuar só com físico. Carrinho sem `ItemConferir` já recusa `[50014]`; falta total não deve abrir conferência vazia.
7. F12 do carrinho: lote `FN` como hoje. Não filtrar `QE` no cliente para “ajudar”; o servidor preserva.
8. Erros: `AppError.display` / prefixos. Documentar `[50090]` / `[50091]` / `[50092]` / `[NOT_FOUND]` em [erros](../../contratos/erros.md) quando o código tratar.
9. Gate: flag/build de teste interno, **desligada** no instalador de cliente. Sem o toggle no servidor, `[NOT_FOUND]` e UI ocultada.

Fora desta lista: correção da ocorrência, histórico paginado, `/scans` como escritor do picking, atendimento posterior.

## Homologação (ainda não executada neste repo)

O servidor lista aceite dos coletores em `docs/socket/falta-estoque-cliente.md` (7+3, falta total, duplo toque, 409, dois operadores, venda reduzida, sem atendimento posterior). Nenhum cenário rodou neste desktop.

Dependência SQL: sem V000010, 7+3 com `QE` **não fecha**. O agente Flutter **não** aplica migração.

## Código relacionado (legado, não é a feature)

| Papel | Dart |
| --- | --- |
| Situação do documento | `ExpedicaoSituacaoModel` |
| Situação do item | `ExpedicaoItemSituacaoModel` |
| Finalizar separação (não cria Conferir) | `SepararFinalizarService` |
| Itens a conferir com `CodCarrinho` | `ConferirConsultaServices` |
| HTTP atual | `AppClientHttp.ping` → `/health` |
