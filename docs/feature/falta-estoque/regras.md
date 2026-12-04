# Regras de negócio — falta de estoque (coletor)

O que vale na **primeira entrega** para este desktop. Fonte: `docs/feature/falta-estoque/pendencia-estoque-separacao.md` e regras 28–33 em `docs/expedicao/regras.md` do servidor. Aprovado em 2026-11-29; contrato Socket atualizado em 2026-12-02 (`SessionId` do operador na marca `QE`; lixeira cancela `QE` com o carrinho ainda `SEPARANDO`). Não certifica liberação operacional.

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

A falta registrada **nunca** pode ser maior que a quantidade do item, nem maior que o restante (`pedida − já separado`).

Exemplo: item com **28** para separar; o operador já separou **12**. No modal, o máximo de falta é **16**. 17 é recusado.

O operador pode continuar separando depois de lançar a falta. Por isso a mesma conta vale de novo **ao salvar o carrinho** (e no scan): se após a falta de 16 ele separar mais 2 (físico 14), `14 + 16 = 30 > 28` e o F12 do carrinho recusa.

Não comparar só o total do documento. Excesso numa linha **não** cobre déficit em outra. Com 7 físicas e falta 2 para demanda 10, resta 1 sem tratamento e o fechamento bloqueia.

Não aumentar `QuantidadeSeparacao` para simular falta. Não gravar falta como `ItemConferir`, devolução ou cancelamento de produto físico.

### Onde o coletor valida o teto

| Momento | Conta | Por quê |
| --- | --- | --- |
| Modal **Registrar falta** | `falta ≤ pedida` e `falta ≤ pedida − já separado` | Impede lançar 17 no exemplo 28 / 12 |
| Scan de item | `físico novo + já separado + QE do produto ≤ pedida` | Pode separar mais depois da falta |
| **Salvar carrinho** (F12) | soma de físico (não `CA`) + `QE` por produto/unidade ≤ quantidade a separar | A falta já gravada pode ter ficado inválida se o físico aumentou |

O servidor também recusa `físico + falta > demanda` (`[50091]`). O coletor barra antes, com a mesma regra.

## Setor (bind)

Há **dois** `CodSetorEstoque`. O coletor compara os dois com `AppHelper.setorPermitido`. Bind **somente** se os dois forem **maior que zero**. `null` ou `0` em qualquer lado não recorta. Contrato: [setor-estoque.md](../../contratos/setor-estoque.md).

| Campo | Origem | No fio |
| --- | --- | --- |
| Usuário | `ProcessoExecutavelModel.codSetorEstoque` | `CodSetorEstoqueUsuario` no `Where` e na `Mutation` (`0` se `null`/não definido) |
| Produto | `ExpedicaoSepararItemConsultaModel.codSetorEstoque` | **Não** envia. O servidor lê `ItemSepararEstoque` |

| Usuário | Produto | Registrar falta |
| --- | --- | --- |
| `null` ou `0` | qualquer | Pode |
| qualquer | `null` ou `0` | Pode |
| `5` | `5` | Pode |
| `5` | `7` | Recusa — *Este item não pertence ao setor do processo.* |

Não usar `SeparacaoUsuarioSetor` nem o cadastro `UsuarioConsulta` para essa recusa. A lista da separação continua completa; o recorte local é no modal. O servidor repete o bind com `CodSetorEstoqueUsuario` × setor da linha. Sem o campo no fio: `[INVALID_PAYLOAD]`.

## Situações que o coletor pode **ver** (não enviar)

Dois alfabetos. Não traduzir um pelo outro. Fonte: `docs/expedicao/situacoes.md`.

| Onde | Valor | Significado |
| --- | --- | --- |
| Item no carrinho | `QE` | Marca da falta em `ItemSeparacaoEstoque`. Só o servidor grava em `separacao.falta.registro`. Não é scan. Trigger 02 **não** copia para conferência. Lixeira com estágio `SEPARANDO` **apaga** a marca (`DELETE`) e cancela a ocorrência; depois do F12 continua recusado |
| Item físico | `SP` / `FN` | Produto separado. F12 manda lote `FN`; o servidor **preserva** `QE` |
| Documento / percurso | `SEPARADO PARCIAL` | Há físico e falta válida cobrindo o resto |
| Documento / percurso | `PENDENCIA ESTOQUE` | Falta total; **não** gera conferência vazia |
| Carrinho físico | situações atuais (`SEPARANDO`, `SEPARADO`, …) | Só o conteúdo físico |

`NÃO LOCALIZADO` existe neste app (`ExpedicaoSituacaoModel.naoLocalizada`). **Não** reutilizar como falta. Estado desconhecido **não** converter em `SEPARADO`, `CONFERIDO` ou concluído.

## Regras 28–33 (servidor → coletor)

28. Falta **não** se lança com `separacao.item.insert` nem com `Situacao = QE` no Socket legado. Comando: `separacao.falta.registro` (leitura prévia `separacao.falta.contexto`).
29. Autoria é o `CodUsuario` da mutação (e do `Where` do contexto). `Session` / `SessionId` **não** provam identidade. Handshake continua sem token. Setor no coletor: ver [Setor (bind)](#setor-bind).
30. `QE` exige estágio SE. Sem estágio o registro inteiro falha. F12 do lote `FN` preserva `QE`. A lixeira (`separacao.item.delete`) **apaga** a marca e cancela a ocorrência só com o estágio ainda `SEPARANDO` (F12 ainda não rodou, ou F6 reabriu): zera `QuantidadeFalta`, grava histórico `CANCELAMENTO`, suprime fila pendente e dá `DELETE` em `ItemSeparacaoEstoque`. Depois do F12 (estágio `SEPARADO`) continua `[50090] Quebra de estoque nao pode ser apagada pelo carrinho.` Não há `separacao.falta.delete`. Não usar `CA` na exclusão: o coletor espera a linha sumir. Cancelar o carrinho pode gravar `CA`. F9 de novo, com ocorrência zerada e último histórico `CANCELAMENTO`, **revive** a mesma linha; não cria segunda ocorrência. `SessionId` da marca é o da sessão do operador (`Mutation.SessionId`, ou `Session` do envelope se a Mutation omitir); o servidor **não** inventa `falta-qe:<UUID>`.
31. `QuantidadeSeparacao` e o resumo do carrinho **não** incluem `QE`. `QuantidadeFaltaEstoque` na linha pedida (V000012) espelha a ocorrência, não a soma de `QE` por produto. Este coletor ainda não lê essa coluna. Excluir `QE` **não** deve descontar a quantidade da marca no total físico da grade (ela nunca entrou).
32. Redução da venda correspondente a falta elegível **não** gera `ItemOrcamentoBalcaoAlterado`. Isso é V000010 (rascunho). Sem esse pacote, 7+3 com linha `QE` **não fecha**.
33. Documento com ocorrência **ativa** (`QuantidadeFalta > 0`) **só** fecha por `TentarFecharSeparacaoComFalta`. Ocorrência cancelada (quantidade 0) volta ao F12 legado. A procedure publicada exige `EM SEPARACAO` no cabeçalho; no Data7 o aberto é `SEPARANDO`. Com ocorrência ativa o F12 termina **sem** `[50090]` e **sem** `Conferir`/`Armazenar`. O coletor não deve tratar isso como sucesso de fechamento.

## O que o coletor não decide

| Tema | Status |
| --- | --- |
| Destinatário do correio | Servidor (`UsuarioAbertura` → `NomeLegivel` → `CodUsuario`). Coletor não envia nome/código |
| Remetente | Autor resolvido no SQL a partir de `CodUsuario` |
| Fechar parcial / criar `Conferir` | Trigger + `TentarFecharSeparacaoComFalta`. Coletor não cria documento |
| **D5** retorno do físico por estágio (carrinho, conferência, embalagem, entrega) | **Aberto** |
| **D6** soma de faltas de várias vendas como “perda” | Não somar; não ajustar estoque |
| **D7** correção/cancelamento da ocorrência após parcial | Exclusão com carrinho aberto = lixeira (`separacao.item.delete`). UPDATE de quantidade **não** publicado |
| Ciclo da ocorrência (`ABERTA`, `EM ANALISE`, …) | Proposta no plano; não é contrato do coletor |

## Fluxo de tela (build de teste)

1. No carrinho da separação → “Registrar falta” (F9). Desligado em visualização ou se a separação já estiver encerrada (`SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`).
2. Operador informa o **código do item** (item da separação, produto ou barras). Só segue se o item existir na lista. Bind de setor: ver [Setor (bind)](#setor-bind).
3. Depois da validação o modal mostra **código + nome** do produto e os saldos `Pedida · Separada · Falta`. Sem Item / UN / Local. Em seguida: quantidade faltando (pode ser parcial) e observação.
4. Identidade no Socket: empresa + separação + item. Produto isolado não identifica linhas de unidades/locais distintos.
5. Confirmar: um envio, sem duplo toque, esperar persistência. Sucesso só após resposta.
6. Depois: relê consultas. Físico e falta em campos **separados** (ex.: 10 / 7 / 3). `QE` pode aparecer no carrinho e **não** entra no resumo físico.
7. Lixeira da linha `QE` enquanto o carrinho está `SEPARANDO`: confirmação **Excluir falta de estoque?**, o mesmo `separacao.item.delete` cancela a ocorrência, a marca some e a tela relê o documento. Sem lápis na linha. Reconferir tudo **não** apaga a `QE`. Depois do F12 a lixeira continua `[50090]`. F9 de novo revive a mesma ocorrência.
8. Ao finalizar os carrinhos, o servidor decide o parcial. A tela só reflete o resultado. Conferência das 7. Falta total: nenhum carrinho/conferência fictício. Lista vazia **não** é conferência concluída.

Atalhos: F9 abre (badge no botão). F12 confirma o modal (sem badge). ESC fecha. [Atalhos](../../../.cursor/rules/atalhos-teclado.mdc). Detalhe da UI: [implementacao.md](./implementacao.md#tela-build-de-teste).
