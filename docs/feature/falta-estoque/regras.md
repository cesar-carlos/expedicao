# Regras de negócio — falta de estoque (coletor)

Este guia resume as regras 28–39 de `docs/expedicao/regras.md` e o contrato de `docs/socket/falta-estoque-cliente.md` do servidor. Confira a [compatibilidade por base](./README.md#compatibilidade-do-f9-por-base) antes da implantação.

O lançador da venda decide no ERP se remove ou troca o produto. Este coletor **não** toma decisão comercial.

## Objetivo

O separador encontra menos produto físico do que o solicitado. Informar o **total não encontrado** da linha da separação. O registro não prova extravio, não baixa estoque e não é devolução nem acréscimo de demanda.

Para 10 unidades pedidas e 7 separadas, registre a falta de 3. Com as demais linhas cobertas e os carrinhos da tentativa finalizados, o servidor pode gerar conferência das 7 físicas. Falta total não gera conferência vazia. O envio do aviso ao lançador depende da configuração da API.

## Decisões confirmadas (D1–D4)

| ID | Regra | No coletor |
| --- | --- | --- |
| **D1** | Total observado da linha, com versão (`RevisaoEsperada`). Não somar apontamentos de dois operadores. Reenvio = mesmo UUID e mesmo conteúdo | Não tratar retry como acréscimo. `[50092]` → recarregar, não somar |
| **D2** | Falta válida ainda não separada, retirada da venda, **não** gera devolução. Produto já separado segue regra física. Ocorrência antiga não dispensa para sempre | Não esconder devolução local porque existe falta. Não calcular dispensa |
| **D3** | Não bloquear venda nova do mesmo produto por existir falta | Sem trava de venda no app. Não reaproveitar produto nem apagar devolução na mesma venda |
| **D4** | Sem atendimento posterior, alocação, reposição nem segundo ciclo de conferência nesta entrega | Sem botão de “atender falta” / complementar. Não reabrir percurso antigo para forçar `SEPARADO` |

Fora da primeira entrega: inventário, contagem, ajuste de estoque, atendimento posterior.

## Invariante

Durante a separação, cada linha admite saldo em aberto. Na unidade validada pelo servidor, vale o limite `físico + falta ≤ quantidade solicitada`. Para fechar o documento com falta, **cada linha** precisa atingir a igualdade. Excesso em uma linha não compensa saldo em outra.

| Pedida | Física | Falta | Resultado |
| --- | --- | --- | --- |
| 10 | 7 | 2 | Resta 1. O documento ainda não pode fechar. |
| 10 | 7 | 3 | Linha coberta. Somente as 7 físicas seguem para conferência. |
| 28 | 12 | 16 | Falta no limite. Para separar mais 2, primeiro reduza a falta para 14. |
| 28 | 14 | 16 | Excesso de 2. O scan deve impedir esse avanço. Se a divergência já estiver na grade de uma linha única, o F12 do carrinho também a detecta. |

Não aumentar `QuantidadeSeparacao` para simular falta. Não gravar falta como `ItemConferir`, devolução ou cancelamento de produto físico.

### Onde o coletor valida o teto

| Momento | Conta | Por quê |
| --- | --- | --- |
| Modal **Registrar falta** | `falta ≤ pedida` e `falta ≤ pedida − já separado` | Impede lançar 17 no exemplo 28 / 12 |
| Scan de item | `físico novo + já separado + QuantidadeFaltaEstoque da linha ≤ pedida` | Pode separar mais depois da falta |
| **Salvar carrinho** (F12) | soma de físico (não `CA`) + `QE` por produto/unidade ≤ quantidade a separar | A falta já gravada pode ter ficado inválida se o físico aumentou |

O servidor recusa excesso na linha com `[50091]`. A verificação local do carrinho agrupa por produto e unidade. Quando há linhas repetidas, esse total agregado não comprova a cobertura de cada `Item`.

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

## Situações do item, do documento e do carrinho

O F12 do carrinho envia as situações originais dos itens ativos. O servidor determina a situação do documento. Consulte `docs/expedicao/situacoes.md` no servidor.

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
32. A retirada da venda de uma quantidade faltante elegível ainda não separada dispensa a devolução dessa quantidade. O servidor determina a elegibilidade. O coletor mantém o físico separado da falta e não calcula a dispensa.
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

Consulte o [passo a passo do F9 e os três usos do F12](./README.md#registrar-corrigir-ou-cancelar), os [detalhes da tela](./implementacao.md#tela) e as [regras de teclado](../../../.cursor/rules/atalhos-teclado.mdc).
