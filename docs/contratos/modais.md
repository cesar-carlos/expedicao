# Modais e overlay de carregamento

## Fechar modal

Cada abertura de confirmação, aviso, seleção de carrinho (F4 ou F11), histórico (F5), identificação, falta de estoque (F9) e assistente de agrupamento (F7) usa um controlador local. O Flutter pode abrir o próximo diálogo durante a animação de saída do anterior. O [LocalDialogBuilder](../../lib/src/app/app_dialog_route.dart) mantém o foco, os campos e a trava de fechamento independentes por abertura. O descarte libera apenas os recursos daquela rota.

No F12 da conferência, a segunda pergunta decide se o aplicativo deve fechar. O clique em **Não**, a tecla **0** e **Esc** mantêm o formulário aberto e restauram a permissão anterior de fechamento da janela. Nenhuma resposta a essa pergunta repete a finalização. Consulte o [teste com resposta imediata](../../test/src/pages/common/confirmacoes_seguidas_test.dart).

`Get.back()` **não** fecha `showDialog` neste app quando:

- há snackbar aberto (o GetX fecha só o snackbar);
- o dialog está em `PopScope(canPop: false)` (`Navigator.canPop()` fica `false` e o `Get.back` recusa).

Sintoma: o processo no servidor termina, a grade atualiza, o spinner branco fica por cima.

Use `showAppDialog` para abrir e `DialogCloseGuard` com o contexto da própria rota para fechar. Se outra janela aparecer por cima, a conclusão assíncrona remove somente a rota original. Um retorno tardio após o descarte não fecha a tela de trás. A permissão de fechar a janela do Windows acompanha o diálogo visível, inclusive quando uma rota coberta termina primeiro.

Código: `lib/src/app/app_dialog_close.dart`, `lib/src/pages/common/widget/loading_process_dialog_generic_widget.dart`.

`LoadingProcessDialogWidget` encaminha para o genérico. Não reintroduzir `Get.back()` no overlay.

## Edição, agrupamento e avisos simultâneos

As telas de edição de separação, edição de conferência e agrupamento mantêm os controladores das grades registrados para receber atualizações do servidor. Cada uma usa o próprio tipo de controlador como chave exclusiva até o fim da animação de saída. Um segundo acionamento durante esse intervalo é ignorado. Depois do descarte, a próxima abertura recebe os dados do carrinho escolhido.

O F4 ignora uma segunda consulta enquanto aguarda a primeira. Se o operador cancelar ou mudar a etiqueta, a resposta antiga não seleciona um carrinho. No assistente de agrupamento, uma consulta concluída após o fechamento não altera o foco da próxima janela.

Uma mensagem recebida por Socket.IO pode aparecer sobre um aviso local. Ao fechar a de cima, a anterior continua respondendo. Os [avisos de emergência](./protecoes-servidor.md) da sessão são exibidos em ordem. Os [testes de sobreposição](../../test/src/pages/common/dialogos_sobrepostos_test.dart) simulam reabertura em 30 ms, avisos simultâneos, desconexão, conclusão de carregamento, cliques e teclado.

## Overlay de processo

- `canPop: false` no `PopScope` do loading.
- Um latch `processStarted` no `addPostFrameCallback`: rebuild do dialog não dispara o `process()` de novo.
- Depois do `await process()`, feche a rota de carregamento pelo `dialogContext` se ele ainda estiver montado. Enquanto ela estiver por cima, o F12 não confirma a pergunta de trás.
- Atalho F12: [atalhos](../../.cursor/rules/atalhos-teclado.mdc) — consumir o evento.

## ESC

ESC fecha só o modal atual, mesmo efeito do X. Consumir o evento para não fechar a tela de trás.

## Registrar falta (F9)

Tab percorre os campos em ordem. Enter valida o código, avança da quantidade para a observação e solicita a confirmação. O registro sugere o saldo restante e a correção sugere o total atual. Uma observação inválida mantém o modal aberto e recebe foco. F12 confirma (sem badge). ESC fecha. Ao sair (cancelar, ESC, F12 ou gravar), o foco volta para o **Leitor código de barras** do carrinho.

Se a linha pedida já tem ocorrência (`QuantidadeFaltaEstoque > 0` ou `[50090] Linha já possui ocorrência.` no contexto inicial), o F9 tenta `separacao.falta.correcao.contexto` (V15). Com sucesso: título **Alterar falta de estoque**, quantidade = total atual, Enter segue quantidade → observação → confirma a correção. Sem suporte à correção: Enter/Confirmar/F12 só reconhecem o aviso e fecham com `DialogCloseGuard`. Não abrir segundo diálogo de concorrência (`[50092]` é outra coisa). Total igual não envia. Zero não corrige (lixeira). Fonte: `docs/socket/falta-estoque-cliente.md#bloqueio-por-ocorrência-da-linha-contrato-do-coletor` e `#correção-do-total-sem-excluir-qe--v000015`.
