# Regras de negócio — falta de estoque (coletor)

O que vale na **primeira entrega** para este desktop. Fonte: `docs/feature/falta-estoque/pendencia-estoque-separacao.md` e regras 28–32 em `docs/expedicao/regras.md` do servidor. Aprovado em 2026-11-29; não certifica liberação operacional.

O lançador da venda decide no ERP se remove ou troca o produto. Este coletor **não** toma decisão comercial.

## Objetivo

O separador encontra menos produto físico do que o solicitado. Informar o **total não encontrado** da linha da separação. O registro não prova extravio, não baixa estoque e não é devolução nem acréscimo de demanda.

Exemplo canônico: **10 pedidas, 7 físicas, 3 faltantes** → conferir 7, registrar 3, notificar o lançador.

A conferência da tentativa só contém o físico. Falta total **não** gera conferência vazia. Liberação proposta: ao finalizar os **carrinhos da tentativa**, sem aguardar reposição e sem liberar um carrinho enquanto outros ainda separam.

## Decisões confirmadas (D1–D4)

| ID | Regra | No coletor |
| --- | --- | --- |
| **D1** | Total observado da linha, com versão (`RevisaoEsperada`). Não somar apontamentos de dois operadores. Reenvio = mesmo UUID e mesmo conteúdo | Não tratar retry como acréscimo. `[50092]` → recarregar, não somar |
| **D2** | Falta válida ainda não separada, retirada da venda, **não** gera devolução. Produto já separado segue regra física. Ocorrência antiga não dispensa para sempre | Não esconder devolução local porque existe falta. Não calcular dispensa |
| **D3** | Não bloquear venda nova do mesmo produto por existir falta | Sem trava de venda no app. Não reaproveitar produto nem apagar devolução na mesma venda |
| **D4** | Sem atendimento posterior, alocação, reposição nem segundo ciclo de conferência nesta entrega | Sem botão de “atender falta” / complementar. Não reabrir percurso antigo para forçar `SEPARADO` |

Fora da primeira entrega: inventário, contagem, ajuste de estoque, atendimento posterior.

## Invariante

Por item solicitado, na unidade validada pelo servidor:

`quantidade solicitada = quantidade física válida + falta válida registrada`

Não comparar só o total do documento. Excesso numa linha **não** cobre déficit em outra. Com 7 físicas e falta 2 para demanda 10, resta 1 sem tratamento e o fechamento bloqueia.

Não aumentar `QuantidadeSeparacao` para simular falta. Não gravar falta como `ItemConferir`, devolução ou cancelamento de produto físico.

## Situações que o coletor pode **ver** (não enviar)

Dois alfabetos. Não traduzir um pelo outro. Fonte: `docs/expedicao/situacoes.md`.

| Onde | Valor | Significado |
| --- | --- | --- |
| Item no carrinho | `QE` | Marca da falta em `ItemSeparacaoEstoque`. Só o servidor grava em `separacao.falta.registro`. Não é scan. Trigger 02 **não** copia para conferência |
| Item físico | `SP` / `FN` | Produto separado. F12 manda lote `FN`; o servidor **preserva** `QE` |
| Documento / percurso | `SEPARADO PARCIAL` | Há físico e falta válida cobrindo o resto |
| Documento / percurso | `PENDENCIA ESTOQUE` | Falta total; **não** gera conferência vazia |
| Carrinho físico | situações atuais (`SEPARANDO`, `SEPARADO`, …) | Só o conteúdo físico |

`NÃO LOCALIZADO` existe neste app (`ExpedicaoSituacaoModel.naoLocalizada`). **Não** reutilizar como falta. Estado desconhecido **não** converter em `SEPARADO`, `CONFERIDO` ou concluído.

## Regras 28–32 (servidor → coletor)

28. Falta **não** se lança com `separacao.item.insert` nem com `Situacao = QE` no Socket legado. Comando: `separacao.falta.registro` (leitura prévia `separacao.falta.contexto`).
29. Autoria é o `CodUsuario` da mutação (e do `Where` do contexto), resolvido no SQL. `Session` **não** prova identidade. Handshake continua sem token.
30. `QE` exige estágio SE. Sem estágio o registro inteiro falha. F12 do lote `FN` preserva `QE`. Apagar `QE` pelo carrinho é recusado.
31. `QuantidadeSeparacao` e o resumo do carrinho **não** incluem `QE`.
32. Redução da venda correspondente a falta elegível **não** gera `ItemOrcamentoBalcaoAlterado`. Isso é V000010 (rascunho). Sem esse pacote, 7+3 com linha `QE` **não fecha**.

## O que o coletor não decide

| Tema | Status |
| --- | --- |
| Destinatário do correio | Servidor (`UsuarioAbertura` → `NomeLegivel` → `CodUsuario`). Coletor não envia nome/código |
| Remetente | Autor resolvido no SQL a partir de `CodUsuario` |
| Fechar parcial / criar `Conferir` | Trigger + `TentarFecharSeparacaoComFalta`. Coletor não cria documento |
| **D5** retorno do físico por estágio (carrinho, conferência, embalagem, entrega) | **Aberto** |
| **D6** soma de faltas de várias vendas como “perda” | Não somar; não ajustar estoque |
| **D7** correção/cancelamento da ocorrência após parcial | **Aberto** — não habilitar UPDATE de falta |
| Ciclo da ocorrência (`ABERTA`, `EM ANALISE`, …) | Proposta no plano; não é contrato do coletor |

## Fluxo de tela pretendido (quando liberado)

1. Na separação, linha solicitada → “Registrar falta”.
2. Mostrar produto, unidade, local, pedida e já separada. Pedir o **total** não encontrado e o motivo — não um acréscimo.
3. Identidade: empresa + separação + item. Produto isolado não identifica linhas de unidades/locais distintos.
4. Confirmar: um envio, sem duplo toque, esperar persistência. Sucesso só após resposta.
5. Depois: físico e falta em campos **separados** (ex.: 10 / 7 / 3).
6. Ao finalizar os carrinhos, o servidor decide o parcial. A tela só reflete o resultado. Conferência das 7; `QE` das 3 pode aparecer em `separacao.item.consulta` e **não** entra no resumo físico.
7. Falta total: nenhum carrinho/conferência fictício. Lista vazia **não** é conferência concluída.

Atalhos: F12 confirma o modal de registro (sem badge no botão). ESC fecha o modal. [Atalhos](../../../.cursor/rules/atalhos-teclado.mdc).
