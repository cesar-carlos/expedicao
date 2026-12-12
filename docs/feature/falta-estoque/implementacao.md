# Implementação no coletor — falta de estoque

O que **já está** neste desktop e o que ainda falta. Regras: [regras.md](./regras.md). Contrato Socket: [ajustes-servidor-socket.md](./ajustes-servidor-socket.md). Envelope e erros: [consultas](../../contratos/consultas.md), [erros](../../contratos/erros.md).

O botão **Registrar falta** e o atalho F9 estão disponíveis no carrinho da separação em todas as compilações desde a versão 1.2.10+20. Não emular `QE` no insert/update de `separacao.item`. Excluir a marca: lixeira (`separacao.item.delete`) com o carrinho aberto.

Revisão do desktop em 12/12/2026. Veja o [roteiro de validação](../../validacao-windows.md).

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
| Retry com o mesmo UUID; `[50092]` gera UUID novo | `SeparacaoFaltaEstoqueService` |
| Teto no modal (`falta ≤ pedida − separado`) | `FaltaEstoqueQuantidade.cabeNaLinha` |
| Teto no scan e no F12 do carrinho | `SeparacaoController` / `SeparacaoCarrinhoValidacao.inconsistenciaFaltaEstoque` |
| Relê documento e grade depois do sucesso | `SepararController.recarregarDocumento` + `_fillGridSeparacaoItens` |
| Foco no leitor ao sair do F9 | `SeparacaoController._retomarLeitor` (cancelar, ESC, F12 e após gravar) |
| Não criar `Conferir` no Flutter | `addConferir` comentado |
| Situação `QE` | `ExpedicaoItemSituacaoModel.quebraEstoque` / `isQuebra` |
| `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` | `ExpedicaoSituacaoModel`; faixa indigo / deepOrange; `fechadaComFalta` / `encerrada` bloqueiam novo carrinho e Recuperar Carrinho (F11) |
| Cancelar o carrinho | `removeQuebrasDoCarrinho` exclui as marcas `QE` antes de fechar o estágio. O lote de cancelamento dos scans físicos ignora `QE` |
| Lixeira da linha `QE` | Confirmação **Excluir falta de estoque?**; `SeparacaoRemoverItemService.remove` → `separacao.item.delete`; `quantidadeSeparacaoAposRemover` (não desconta o físico); relê documento e grade. Linha âmbar + triângulo F9. Sem lápis. Sem evento `separacao.falta.delete` |
| Bloqueio por ocorrência da linha | `FaltaEstoqueDialogController`: chave `CodEmpresa + CodSepararEstoque + Item`. Se `QuantidadeFaltaEstoque > 0`, não chama `separacao.falta.contexto` nem `separacao.falta.registro`. Com suporte à correção consulta `separacao.falta.correcao.contexto` e abre **Alterar falta**. Sem suporte à correção (`[NOT_FOUND]` / timeout): aviso “Linha já possui ocorrência.”; Enter/Confirmar/F12 só fecham. `[50090]` do contexto inicial (grade desatualizada) marca ocorrência e tenta a correção **uma** vez; **não** é `[50092]`. Outro `[50090]` (setor, autoria) **não** vira correção. **Não** bloqueia pelo produto/`QE` de outra linha |
| Correção do total (V15) | `separacao.falta.correcao.contexto` + `separacao.falta.correcao`. Título **Alterar falta de estoque**. Quantidade = total atual (substitui, não soma). Destino da `QE` vem do contexto. Total igual não envia. Zero recusa (lixeira). `[50092]` recarrega o contexto de correção |

Handshake Socket **sem** token. HTTP da falta **não** entra em `AppClientHttp` (só `GET /health`).

## Tela

1. No **carrinho da separação**, botão **Registrar falta** (F9, com badge). Desligado se o carrinho estiver em visualização ou a separação `encerrada` (`SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`).
2. Modal: código do item (item da separação, produto ou barras). Só segue se existir na lista e passar no bind de setor.
3. Enter no código valida, destaca a linha, preenche a quantidade com o restante (`pedida − separado − falta`) e foca a quantidade. Com ocorrência ativa e V15, preenche o **total atual** da falta e o título vira **Alterar falta de estoque**. Enter na quantidade vai para a observação. Enter na observação solicita a confirmação. Tab percorre os campos na ordem do formulário.
4. Depois da validação: **código + nome** do produto. Sem linha de Item / UN / Local.
5. Saldos do contexto (registro ou correção): `Pedida · Separada · Falta`. O campo quantidade permanece visível (borda) mesmo desabilitado.
6. Quantidade faltando (registro: restante; correção: total atual, que **substitui**) e observação obrigatória. O desktop valida de 1 a 1000 caracteres após remover espaços nas extremidades. Uma observação inválida mantém o modal aberto e recebe foco. Se a API devolver `[INVALID_PAYLOAD]` referente ao motivo, a orientação aparece junto ao campo.
7. Confirmar: um envio, sem duplo toque. Sucesso só após a resposta. F12 confirma, ESC fecha. Se a linha já tem ocorrência e a consulta de correção respondeu, Confirmar grava a correção (total diferente). Sem suporte à correção, Confirmar/Enter/F12 só fecham.
8. Depois: relê consultas. `QE` aparece no carrinho com linha âmbar e o triângulo do F9; **não** soma no físico.
9. Lixeira da `QE` com o carrinho ainda `SEPARANDO`: confirmação **Excluir falta de estoque?**, `separacao.item.delete`, relê documento e grade. Não desconta o físico. Depois do F12 a lixeira continua `[50090]`. F9 de novo revive a mesma ocorrência. Reconferir tudo deixa a `QE` no carrinho.

Ao sair, o foco retorna ao leitor do carrinho. Se a API recusar a correção por migração ausente, o F9 mostra a mensagem do servidor. Se indicar vínculo comercial divergente, solicite revisão do vínculo e consulte novamente após o reparo. Não tente outro item para contornar a recusa.

### Integridade do F9

- O modal descarta respostas de consultas anteriores após troca de código ou fechamento. Antes de enviar, confere empresa, documento e item contra a linha ativa.
- Ao corrigir, o F9 sugere o último `Motivo` disponível e mantém o texto já editado durante uma recarga. Trocar de código limpa o motivo.
- O campo aceita quatro casas decimais. A sugestão mostra a quarta casa quando significativa. Confirmar o total original, inclusive `2,1234`, fecha sem alterar a falta.
- O coletor exige uma única resposta por operação e verifica empresa, documento, item, UUID da operação, quantidade e ocorrência. Uma resposta divergente deixa o resultado incerto. Consulte o documento antes de repetir a operação.

## Contrato Socket (o que este app manda)

Envelope legado. Canal `${socket.id} <evento>`. Sem JWT.

| Evento | Papel | Coletor |
| --- | --- | --- |
| `separacao.falta.contexto` | `Where` → `Revisao`, saldos, produto | `queryMapped`. Where: `CodEmpresa`, `CodSepararEstoque`, `Item`, `CodUsuario`, `CodSetorEstoqueUsuario`. Não chamar se a linha já tem ocorrência |
| `separacao.falta.registro` | Um objeto em `Mutation` | `mutateMapped`. Servidor grava ocorrência + `QE` no mesmo commit. Linha com ocorrência ativa: o modal **não** chama |
| `separacao.falta.correcao.contexto` | `Where` → ocorrência, `ItemMarca`, destino da QE, saldos | `queryMapped`. Mesmo Where do contexto inicial. V15; `[NOT_FOUND]`/timeout → fluxo legado |
| `separacao.falta.correcao` | Um objeto em `Mutation` | `mutateMapped`. Substitui o total; preserva ocorrência/`QE`. Destino copiado do contexto. Sem listen novo |
| `separacao.item.delete` (linha `QE`) | Lixeira do carrinho | Mesmo evento do scan. Servidor lê a situação no banco: estágio `SEPARANDO` cancela ocorrência + `DELETE` da marca; depois do F12 → `[50090]`. Flag desligada também `[50090]`. Sem `separacao.falta.delete` |
| HTTP `/token` `/registros` | Teste interno da API | **Não** usar |
| `POST /scans` | Scan físico + vínculo | Desligado; não usar para falta |

Quantidades: **string** decimal (`"3.0000"`), até 14 + 4 casas, sem vírgula/expoente.

Registro: `CodEmpresa`, `CodSepararEstoque`, `Item` (5 dígitos, linha pedida), `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` (5 dígitos, estágio do carrinho aberto), `Operacao` (UUID), `Total`, `RevisaoEsperada`, `Motivo` (1–1000), `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId` (sessão do operador). Os três campos do carrinho vão juntos (regra 38). Sem `SessionId` o servidor usa `Session` do envelope; sem os dois → `[INVALID_PAYLOAD]`. Sem os três do carrinho o servidor cai na regra 34 (estágio inequívoco). Não enviar `Situacao`, `QE` nem o `CodSetorEstoque` do produto.

Erros na UI: `AppError.display` / `MessageDialogView.showError`. `[50092]` recarrega o contexto (registro ou correção) e pede de novo; **não** soma — isso **é** concorrência de revisão/vínculo. `[50090] Linha já possui ocorrência.` no **contexto inicial** **não** é concorrência: tenta a correção V15 uma vez; sem suporte à correção o aviso fecha o modal. Outros `[50090]`: permissão/estágio/`QE` no insert/update, lixeira depois do F12, autor, conferência, retirada, migração de correção ausente. `[50091]` UUID divergente ou excesso; `[NOT_FOUND]` flag desligada ou evento de correção indisponível.

## O que não fazer

1. Ignorar o modo de consulta ou permitir o registro em separações encerradas.
2. `separacao.item.insert` ou `update` com `Situacao = QE`. Excluir a marca é o `delete` legado, não insert/update.
3. Fabricar vínculo scan↔linha (`Item` de `ItemSeparacaoEstoque` é o scan ou a marca `QE`, não a linha pedida).
4. Enviar destinatário, permissões, senha, token ou atestado. `CodUsuario`, `SessionId` e os três campos do carrinho (regra 38) **sim**.
5. Tratar “o evento existe” ou `/token` HTTP como “feature pronta”.
6. Gerar UUID novo a cada retry. Timeout **não** prova rollback.
7. Somar faltas no `[50092]`. Não tratar `[50090] Linha já possui ocorrência.` como concorrência nem repetir o contexto.
8. Converter `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE` em `SEPARADO` / `CONFERIDO`.
9. Inserir scan das unidades faltantes para “fechar” a conferência.
10. Usar `POST /scans` para quantidade faltante.
11. Filtrar `QE` no F12 do lote `FN` para “ajudar”; o servidor preserva.
12. Inventar `separacao.falta.delete` ou mandar `CA` na `QE` para “limpar” a falta. Exclusão = lixeira (`separacao.item.delete`) com o carrinho aberto; o servidor faz `DELETE`.
13. Subtrair a quantidade da `QE` de `quantidadeSeparacao` da demanda ao excluir: a marca **não** entra no físico. A lixeira já usa `quantidadeSeparacaoAposRemover`.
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
| V000010 | Rascunho no servidor | Devolução comercial / `ItemOrcamentoBalcaoAlterado`. O agente Flutter **não** aplica migração |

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
| Lixeira / reconferir | `SeparacaoRemoverItemService.remove` (inclui `QE`); `removeAllItensCart` preserva as marcas `QE` ao reconferir; cancelar o carrinho chama `removeQuebrasDoCarrinho` **antes** de fechar o estágio |
| Grade: linha `QE` âmbar + triângulo F9; só lixeira | `SeparacaoCarrinhoGridController.rowColor` / `SeparacaoCarrinhoGridSource._actions` |
| Finalizar (não cria Conferir) | `SepararFinalizarService` |
| HTTP atual | `AppClientHttp.ping` → `/health` |
