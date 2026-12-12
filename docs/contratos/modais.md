# Modais e overlay de carregamento

## Fechar modal

`Get.back()` **não** fecha `showDialog` neste app quando:

- há snackbar aberto (o GetX fecha só o snackbar);
- o dialog está em `PopScope(canPop: false)` (`Navigator.canPop()` fica `false` e o `Get.back` recusa).

Sintoma: o processo no servidor termina, a grade atualiza, o spinner branco fica por cima.

Usar `Navigator.of(dialogContext).pop()` ou `DialogCloseGuard.popPage(context: …)`.

Código: `lib/src/app/app_dialog_close.dart`, `lib/src/pages/common/widget/loading_process_dialog_generic_widget.dart`.

`LoadingProcessDialogWidget` encaminha para o genérico. Não reintroduzir `Get.back()` no overlay.

## Overlay de processo

- `canPop: false` no `PopScope` do loading.
- Um latch `processStarted` no `addPostFrameCallback`: rebuild do dialog não dispara o `process()` de novo.
- Depois do `await process()`, pop no `dialogContext` se `mounted`.
- Atalho F12: [atalhos](../../.cursor/rules/atalhos-teclado.mdc) — consumir o evento.

## ESC

ESC fecha só o modal atual, mesmo efeito do X. Consumir o evento para não fechar a tela de trás.

## Registrar falta (F9)

Tab percorre os campos em ordem. Enter valida o código, avança da quantidade para a observação e solicita a confirmação. O registro sugere o saldo restante e a correção sugere o total atual. Uma observação inválida mantém o modal aberto e recebe foco. F12 confirma (sem badge). ESC fecha. Ao sair (cancelar, ESC, F12 ou gravar), o foco volta para o **Leitor código de barras** do carrinho.

Se a linha pedida já tem ocorrência (`QuantidadeFaltaEstoque > 0` ou `[50090] Linha já possui ocorrência.` no contexto inicial), o F9 tenta `separacao.falta.correcao.contexto` (V15). Com sucesso: título **Alterar falta de estoque**, quantidade = total atual, Enter segue quantidade → observação → confirma a correção. Sem suporte à correção: Enter/Confirmar/F12 só reconhecem o aviso e fecham com `DialogCloseGuard`. Não abrir segundo diálogo de concorrência (`[50092]` é outra coisa). Total igual não envia. Zero não corrige (lixeira). Fonte: `docs/socket/falta-estoque-cliente.md#bloqueio-por-ocorrência-da-linha-contrato-do-coletor` e `#correção-do-total-sem-excluir-qe--v000015`.
