# Regras de negócio — falta de estoque (coletor)

O que vale na **primeira entrega** para este desktop. Fonte: `docs/feature/falta-estoque/pendencia-estoque-separacao.md` e regras 28–39 em `docs/expedicao/regras.md` do servidor. Aprovado em 2026-11-29; contrato Socket atualizado em 2026-12-02 (`SessionId` do operador na marca `QE`; lixeira cancela `QE` com o carrinho ainda `SEPARANDO`). Revisão 2026-12-04: V000015 (correção do total sem excluir `QE`) — eventos `separacao.falta.correcao.*`. Não certifica liberação operacional.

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

Não comparar só o total do documento. Excesso numa linha **não** cobre déficit em outra (regra 10 / F12). Com 7 físicas e falta 2 para demanda 10, resta 1 sem tratamento e o fechamento bloqueia. O progresso Socket (`separar.progresso.consulta`) soma o documento para **tela** — excesso pode zerar o restante na UI sem a linha estar completa. Este coletor **não** emite esse evento; os totais da grade já são por linha.

Não aumentar `QuantidadeSeparacao` para simular falta. Não gravar falta como `ItemConferir`, devolução ou cancelamento de produto físico.

### Onde o coletor valida o teto

| Momento | Conta | Por quê |
| --- | --- | --- |
| Modal **Registrar falta** | `falta ≤ pedida` e `falta ≤ pedida − já separado` | Impede lançar 17 no exemplo 28 / 12 |
| Scan de item | `físico novo + já separado + QuantidadeFaltaEstoque da linha ≤ pedida` | Pode separar mais depois da falta |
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
| Item físico | `SP` / `FN` | Produto separado. F12 envia o conjunto ativo com as situações originais. O servidor converte apenas `SP` em `FN` e preserva `QE` |
| Documento / percurso | `SEPARADO PARCIAL` | Há físico e falta válida cobrindo o resto |
| Documento / percurso | `PENDENCIA ESTOQUE` | Falta total; **não** gera conferência vazia |
| Carrinho físico | situações atuais (`SEPARANDO`, `SEPARADO`, …) | Só o conteúdo físico |

`NÃO LOCALIZADO` existe neste app (`ExpedicaoSituacaoModel.naoLocalizada`). **Não** reutilizar como falta. Estado desconhecido **não** converter em `SEPARADO`, `CONFERIDO` ou concluído.

## Regras 28–39 (servidor → coletor)

Texto vigente em `docs/expedicao/regras.md` (2026-12-04). Dois alfabetos: documento aberto = `SEPARANDO`; percurso origem `SE` = `EM SEPARACAO`; estágio do carrinho = `SEPARANDO`. Não traduzir um pelo outro.

28. Falta **não** se lança com `separacao.item.insert` nem com `Situacao = QE` no Socket legado. Comando: `separacao.falta.registro` (leitura prévia `separacao.falta.contexto`). As 7 físicas continuam `SP`/`FN` do carrinho legado; o contexto as soma sem `FaltaEstoqueVinculoScan` quando produto+unidade são únicos. As 3 faltantes são marca `QE` e ocorrência no mesmo commit (`QE` primeiro). Sem documento/percurso/carrinho abertos: `[50090] Separação não está aberta para registro.` ou `[50090] Carrinho não está em separação.` Sem estágio SE a operação falha.
29. Autoria é o `CodUsuario` da mutação (e do `Where` do contexto). `Session` / `SessionId` **não** provam identidade. Handshake continua sem token. Setor no coletor: ver [Setor (bind)](#setor-bind).
30. `QE` exige estágio SE. Sem estágio o registro inteiro falha. O [F12 transacional](../../contratos/salvamento-carrinho.md) preserva `QE`. A lixeira (`separacao.item.delete`) **apaga** a marca e cancela a ocorrência só com o estágio ainda `SEPARANDO` (F12 ainda não rodou, ou F6 reabriu), flag ligada e `CodSeparador` igual ao autor: zera `QuantidadeFalta`, grava histórico `CANCELAMENTO`, suprime fila pendente e dá `DELETE` em `ItemSeparacaoEstoque`. Depois do F12 (estágio `SEPARADO`), flag desligada, `Conferir` ativo, autor divergente, ocorrência ambígua ou falta já retirada da venda: `[50090]` (`Quebra de estoque nao pode ser apagada pelo carrinho.` / `Autor da quebra diverge.` / `Conferencia ja existente…` / `Quebra ja retirada da venda.`). Não há `separacao.falta.delete`. Não usar `CA` na exclusão: o coletor espera a linha sumir. Ao cancelar o carrinho, o desktop envia uma única [operação integral](./implementacao.md#cancelamento-com-controle-de-versão). Na mesma transação, o servidor cancela as faltas, exclui as marcas `QE`, marca os itens físicos como `CA`, encerra o estágio e libera o carrinho. F9 de novo, com ocorrência zerada e último histórico `CANCELAMENTO`, **revive** a mesma linha; não cria segunda ocorrência. `SessionId` da marca é o da sessão do operador (`Mutation.SessionId`, ou `Session` do envelope se a Mutation omitir); o servidor **não** inventa `falta-qe:<UUID>`.
31. `QuantidadeSeparacao` e o resumo do carrinho **não** incluem `QE`. Pendência de fechamento (regra 10) é por linha: `Quantidade − QuantidadeSeparacao − QuantidadeFaltaEstoque`. `QuantidadeFaltaEstoque` na linha pedida espelha a ocorrência (`ItemSolicitado`), não a soma de `QE` por produto. Item completo quando `QuantidadeSeparacao + QuantidadeFaltaEstoque` cobre `Quantidade`. O coletor mapeia a coluna (`0` se ausente); o F9 usa a falta da linha e, com zero na grade, consulta o contexto inicial. O [scan físico](../../contratos/conversao-unidade.md#mesmo-produto-em-várias-linhas) usa a falta da própria linha. Se o produto aparece mais de uma vez, o desktop relê a distribuição da API após gravar. F12 do carrinho continua na grade + `QE`. Excluir `QE` **não** deve descontar a quantidade da marca no total físico da grade (ela nunca entrou). Bloqueio de novo lançamento: só `CodEmpresa + CodSepararEstoque + Item` da linha pedida. `QuantidadeFaltaEstoque > 0` → não chama `separacao.falta.contexto`/`registro`; com suporte à correção consulta `separacao.falta.correcao.contexto`. `[50090] Linha já possui ocorrência.` (falta ou retirada ≠ 0) não se repete e **não** é `[50092]`. Não inferir pelo produto/`QE` de outra linha.
32. Redução da venda correspondente a falta elegível **não** gera `ItemOrcamentoBalcaoAlterado`. Isso continua no rascunho V000010 (sem pacote SMO). Devolução comercial **não** é deste coletor. Fechamento 7+3 **não** depende só da V000010: ver regra 33.
33. Documento com ocorrência **ativa** (`QuantidadeFalta > 0`) ou vínculo de scan **só** fecha por `TentarFecharSeparacaoComFalta`. Ocorrência cancelada (quantidade 0) volta ao F12 legado. Tipo com `FazerArmazenamento = S` recusa o caminho da falta (`[50090] Tipo de operacao nao homologado…`). A procedure **publicada** (V000006, texto das regras) retorna se o cabeçalho não for `EM SEPARACAO`; no Data7 o aberto é `SEPARANDO` — F12 pode terminar **sem** `[50090]` e **sem** `Conferir`/`Armazenar`. Com V000013 (Carpello) ou V000014 (Estacao), o fechamento exige cobertura completa e nenhum carrinho de separação aberto. O ensaio SQL no Carpello fechou 7+3 com conferência das 7. O coletor **não** cria `Conferir` e **não** assume o resultado: relê documento/listen. Silêncio sem `SEPARADO`/`SEPARADO PARCIAL`/`PENDENCIA ESTOQUE` **não** é sucesso de fechamento.
34. Sem seleção explícita, o registro **não** escolhe estágio encerrado nem resolve vários `SEPARANDO`. Este coletor **não** omite a seleção.
35. O servidor confere físico e falta contra a demanda da linha. Excesso causa `[50091]`. Scans do mesmo produto e unidade em duas linhas exigem vínculo inequívoco.
36. O registro após cancelamento confirmado reativa a ocorrência original quando os saldos estão zerados e o último histórico é `CANCELAMENTO`.
37. A ocorrência cancelada deixa de desviar o fechamento para o fluxo de falta. Com a demanda atendida, o operador pode finalizar pelo fluxo legado.
38. Seleção explícita: `CodCarrinho`, `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` (5 dígitos) na Mutation, do carrinho aberto no F9. `Item` continua a linha pedida. Os três juntos; seleção inválida **não** faz fallback. Mudar o destino no retry com o mesmo UUID é conflito.
39. Correção do total (V000015 ou V000016, conforme a linhagem): mantém a ocorrência e a chave da `QE`. Eventos `separacao.falta.correcao.contexto` + `separacao.falta.correcao`. O total **substitui** (2 → 5 vira falta 5). Destino da marca vem do contexto da correção, não do carrinho aberto no F9. Zero continua lixeira. Sem suporte à correção: aviso legado. Não usar `separacao.item.update`.

## O que o coletor não decide

| Tema | Status |
| --- | --- |
| Destinatário do correio | Servidor (`UsuarioAbertura` → `NomeLegivel` → `CodUsuario`). Coletor não envia nome/código |
| Remetente | Autor resolvido no SQL a partir de `CodUsuario` |
| Fechar parcial / criar `Conferir` | Trigger + `TentarFecharSeparacaoComFalta`. Coletor não cria documento |
| **D5** retorno do físico por estágio (carrinho, conferência, embalagem, entrega) | **Aberto** |
| **D6** soma de faltas de várias vendas como “perda” | Não somar; não ajustar estoque |
| **D7** correção/cancelamento da ocorrência após parcial | Com o carrinho `SEPARANDO`: lixeira cancela; V15 altera o total sem excluir a `QE`. Depois do F12 / conferência / retirada: recusado |
| Ciclo da ocorrência (`ABERTA`, `EM ANALISE`, …) | Proposta no plano; não é contrato do coletor |

## Fluxo de tela

1. No carrinho da separação → “Registrar falta” (F9). Desligado em visualização ou se a separação já estiver encerrada (`SEPARADO`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`, `CANCELADA`).
2. Operador informa o **código do item** (item da separação, produto ou barras). Só segue se o item existir na lista. Bind de setor: ver [Setor (bind)](#setor-bind).
3. Enter: código valida e foca a quantidade (já preenchida com o restante) → observação → confirmar e fecha. F12 confirma; ESC fecha.
4. Depois da validação o modal mostra **código + nome** do produto e os saldos `Pedida · Separada · Falta`. Sem Item / UN / Local. Em seguida: quantidade faltando (pode ser parcial) e observação.
5. Identidade no Socket: empresa + separação + item. Produto isolado não identifica linhas de unidades/locais distintos. Se `QuantidadeFaltaEstoque > 0` na linha pedida: não chama contexto/registro. Com suporte à correção o F9 vira **Alterar falta** (`separacao.falta.correcao.*`); sem suporte à correção mostra “Linha já possui ocorrência.” e Enter/Confirmar só fecham.
6. Confirmar: um envio, sem duplo toque, esperar persistência. Sucesso só após resposta. `[50090] Linha já possui ocorrência.` no contexto inicial **não** é `[50092]`; não repetir esse evento. Correção: `[50092]` recarrega o contexto de correção; total igual não envia; zero não corrige.
7. Depois: relê consultas. Físico e falta em campos **separados** (ex.: 10 / 7 / 3). `QE` pode aparecer no carrinho e **não** entra no resumo físico.
8. Lixeira da linha `QE` enquanto o carrinho está `SEPARANDO`: confirmação **Cancelar falta de estoque?**, `separacao.item.delete` com uma única marca e `VersaoQuebra` cancela a ocorrência, a marca some e a tela relê o documento. Sem lápis na linha. Reconferir tudo **não** apaga a `QE`. Depois do F12 a lixeira continua `[50090]`. F9 de novo revive a mesma ocorrência.
9. Ao finalizar os carrinhos, o servidor decide o parcial. A tela só reflete o resultado. Conferência das 7. Falta total: nenhum carrinho/conferência fictício. Lista vazia **não** é conferência concluída.

Atalhos: F9 abre (badge no botão). F12 confirma o modal (sem badge). ESC fecha. [Atalhos](../../../.cursor/rules/atalhos-teclado.mdc). Detalhe da UI: [implementacao.md](./implementacao.md#tela).
