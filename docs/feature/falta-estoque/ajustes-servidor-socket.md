# Histórico do pedido de falta de estoque via Socket

Este arquivo preserva a solicitação do desktop e as respostas de dezembro de 2026. As propostas, exemplos e restrições abaixo refletem as respectivas datas. Para implementar ou diagnosticar o F9 atual, consulte o [contrato Socket do desktop](./implementacao.md#contrato-socket-o-que-este-app-manda), o [cancelamento com versão](./implementacao.md#cancelamento-com-controle-de-versão) e o [F12 do carrinho](../../contratos/salvamento-carrinho.md).

Fonte no servidor: `docs/socket/separar.md` (par `separacao.falta.*`), `docs/socket/falta-estoque-cliente.md` (seleção explícita do carrinho e correção V15), regras 28–39 em `docs/expedicao/regras.md`, `docs/expedicao/erros.md`. HTTP `/expedicao/falta-estoque` **não** é este coletor.

**Setor (coletor, contrato 1.1.19):** o coletor envia `CodSetorEstoqueUsuario` (`ProcessoExecutavelModel.codSetorEstoque`; `0` se não houver) no `Where` de `separacao.falta.contexto` e na `Mutation` de `separacao.falta.registro`. O `CodSetorEstoque` do produto **não** vai no payload. Bind só se os dois forem `> 0`. Sem o campo: `[INVALID_PAYLOAD]`. [Setor](../../contratos/setor-estoque.md), [regras](./regras.md#setor-bind). Os §5 e §7 abaixo são o snapshot do pedido original.

## Atualização de 2026-12-02

Atualização no servidor (`e494bc1`): a marca `QE` deixa de usar `SessionId` inventado `falta-qe:<UUID>`.

Exclusão da falta (mesmo dia): a lixeira do coletor (`separacao.item.delete`) **apaga** a marca `QE` quando o estágio SE ainda é `SEPARANDO`. Não há `separacao.falta.delete`. O ramo `QE` não usa o SQL legado do carrinho: lote SERIALIZABLE `falta.estoque.excluir.sql` zera `QuantidadeFalta`, grava `CANCELAMENTO`, suprime a fila pendente e dá `DELETE` na marca. O servidor lê a situação **do banco**, não do payload. Depois do F12 (estágio `SEPARADO`), flag desligada, ocorrência ambígua, autor diverge ou já existe `Conferir` → `[50090] Quebra de estoque nao pode ser apagada pelo carrinho.` F9 de novo, com ocorrência zerada e último histórico `CANCELAMENTO`, **revive** a mesma linha. Ocorrência cancelada (quantidade 0) volta ao F12 legado (regra 33 só desvia com `QuantidadeFalta > 0`). Não usar `CA` na exclusão: o coletor espera a linha sumir. Listens: os mesmos do scan (`separacao.item.delete.listen`, `separar.item.consulta.update.listen`).

| Campo | Contrato |
| --- | --- |
| `Mutation.SessionId` | Sessão do operador, **mesmo valor** dos scans `SP`/`FN` (`AppSocketConfig.sessionId`). 1–1000 caracteres |
| Omitido na Mutation | Servidor usa `Session` do envelope |
| Sem os dois | `[INVALID_PAYLOAD]` |
| Idempotência | `SessionId` **não** entra no hash. Retry continua UUID + conteúdo |
| Identidade | `Session` / `SessionId` **não** provam autoria. Autor continua `CodUsuario` |

`separar.item.consulta` (e o progresso) podem expor `QuantidadeFaltaEstoque`. Item completo = `QuantidadeSeparacao + QuantidadeFaltaEstoque`. No Carpello, a V000013 cria a coluna. Na Estacao, a trigger V000012 já gravava o saldo e a V000014 preserva esse comportamento (regra 31). Este coletor mapeia a coluna (`0` se ausente); o teto do scan e o lookup usam a linha quando `> 0`. O F12 do carrinho continua na grade local + `QE`.

Regra **33**: F12 do documento com ocorrência **ativa** (`QuantidadeFalta > 0`) só fecha por `TentarFecharSeparacaoComFalta`. Com a procedure V000006, cabeçalho `SEPARANDO` (Data7) **não** gera `Conferir`/`Armazenar` e **não** chega `[50090]`. A V000013 (Carpello) alinha o fechamento a `SEPARANDO`; o ensaio SQL fechou 7+3. O coletor relê a situação; não cria `Conferir`. Ocorrência cancelada pela lixeira volta ao F12 legado.

Revisão de 07/12/2026. A Estacao V9 limpa recebe o contrato de correção pela V000016. O envio de correio depende das flags da instalação. Consulte a [compatibilidade por base](./README.md#compatibilidade-do-f9-por-base) para interpretar as referências históricas a V15 e ao correio abaixo.

**Atualização 2026-12-04 (regra 38):** a Mutation de `separacao.falta.registro` **aceita** `CodCarrinho`, `CodCarrinhoPercurso` e `ItemCarrinhoPercurso` (5 dígitos) juntos. Este coletor envia os três do carrinho aberto no F9. Sem os três, o servidor permanece na regra 34. Campos parciais → `[INVALID_PAYLOAD]`. Seleção inválida **não** faz fallback (`[50090]`). O snapshot do §6 abaixo (carrinho como extra recusado) está **superado**.

Revisão de 07/12/2026. A Estacao V9 limpa recebe o contrato de correção pela V000016. O envio de correio depende das flags da instalação. Consulte a [compatibilidade por base](./README.md#compatibilidade-do-f9-por-base) para interpretar as referências históricas a V15 e ao correio abaixo.

**Atualização 2026-12-04 (bloqueio por ocorrência da linha):** fonte `docs/socket/falta-estoque-cliente.md#bloqueio-por-ocorrência-da-linha-contrato-do-coletor`. A chave é `CodEmpresa + CodSepararEstoque + Item` da linha pedida (`ItemSolicitado` na ocorrência). **Não** inferir pelo produto, unidade, carrinho ou estágio; uma `QE` de outra linha não bloqueia a selecionada. Se `QuantidadeFaltaEstoque > 0` na linha, este coletor **não** chama `separacao.falta.contexto` nem `separacao.falta.registro`. Mostra “Linha já possui ocorrência.”; Enter/Confirmar/F12 só reconhecem e fecham o modal (`DialogCloseGuard`), sem segundo alerta de concorrência. Grade desatualizada: o servidor ainda recusa o contexto com `[50090] Linha já possui ocorrência.` quando `QuantidadeFalta ≠ 0` **ou** `QuantidadeRetiradaVenda ≠ 0`; o coletor exibe a recusa e **não** repete o contexto. Ocorrência zerada (lixeira + `CANCELAMENTO`) não causa essa recusa — F9 de novo consulta o contexto e revive. `[50092]` continua sendo concorrência de revisão; `[50090]` desta mensagem **não** é concorrência.

Revisão de 07/12/2026. A Estacao V9 limpa recebe o contrato de correção pela V000016. O envio de correio depende das flags da instalação. Consulte a [compatibilidade por base](./README.md#compatibilidade-do-f9-por-base) para interpretar as referências históricas a V15 e ao correio abaixo.

**Atualização 2026-12-04 (Enter e quantidade do modal):** Enter segue código → quantidade → observação → confirmar e fecha. A quantidade sugere o restante da linha (`pedida − separado − falta`) mesmo quando o formatador mostra `0,000`. O campo permanece visível com borda quando desabilitado.

Revisão de 07/12/2026. A Estacao V9 limpa recebe o contrato de correção pela V000016. O envio de correio depende das flags da instalação. Consulte a [compatibilidade por base](./README.md#compatibilidade-do-f9-por-base) para interpretar as referências históricas a V15 e ao correio abaixo.

**Atualização 2026-12-04 (regra 39 / V000015):** correção do total sem excluir a `QE`. Eventos `separacao.falta.correcao.contexto` e `separacao.falta.correcao`. Este coletor, com ocorrência ativa, consulta o contexto de correção e abre **Alterar falta de estoque**. O total substitui (não soma). Destino da marca (`CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso`, `ItemMarca`, `Ocorrencia`) vem da resposta, não do carrinho aberto no F9. Zero continua lixeira. `[NOT_FOUND]`/timeout na correção preserva o aviso legado. `[50092]` recarrega só o contexto de correção. Fonte: `docs/socket/falta-estoque-cliente.md#correção-do-total-sem-excluir-qe--v000015` e `docs/socket/falta-estoque-correcao-implementacao.md`.

---

## Resposta do servidor — 2026-12-01

Implementado em `data7-api-pix Campo` (nome anterior de `expedicao-server`). Toggle desktop de teste (`faltaEstoqueInterno`) liga `FALTA_ESTOQUE_REGISTRO_ENABLED` + fonte persistida; com isso o par Socket responde. Flag desligada → `[NOT_FOUND]`. Existência do handler **não** libera APK de cliente.

### §1 Decisão

Atendido. Sem JWT / LoginApp / senha neste caminho. Sem `/token`, `/contexto`, `/registros` HTTP neste coletor. Envelope legado. Autoria = `CodUsuario` do processo (resolvido no SQL). `separacao.item` com `QE` continua `[50090] Quebra de estoque exige comando de falta.`

### §2 O que não mudou

Mantido: handshake sem token; F12 preserva `QE`; insert/update `QE` recusado; trigger 02 não copia `QE`; soma/resumo sem `QE`; destinatário no servidor; fechamento pela trigger + `TentarFecharSeparacaoComFalta`; D1–D4; V000010 ainda rascunho; `/scans` e `/vinculos` fora deste pedido. **Superado em 2026-12-02:** a lixeira (`separacao.item.delete`) apaga `QE` com o estágio ainda `SEPARANDO`.

### §3 Eventos

| Evento | `kind` | Pedido | Resposta |
| --- | --- | --- | --- |
| `separacao.falta.contexto` | query | `Where` lista | `{ Session, ResponseIn, Data: [ um objeto ] }` |
| `separacao.falta.registro` | mutation | `Mutation: [ um objeto ]` | `{ Session, ResponseIn, Mutation: [ um objeto ] }` |
| `separacao.falta.correcao.contexto` | query | `Where` lista (iguais ao contexto) | `{ Session, ResponseIn, Data: [ um objeto ] }` — inclui `Ocorrencia`, `ItemMarca`, destino da QE |
| `separacao.falta.correcao` | mutation | `Mutation: [ um objeto ]` | `{ Session, ResponseIn, Mutation: [ um objeto ] }` — mesma ocorrência/`QE` |

Canal `${socket.id} <evento>`. O registro e a correção emitem o respectivo `.listen`. Depois do sucesso, **relê** `separacao.item.consulta` / `separar.item.consulta` / documento — o registro **não** emite `separacao.item.insert.listen`.

### §4 Identidade da linha

`Item` = linha de `ItemSepararEstoque` (5 dígitos). Não é o `Item` do scan/`QE`.

**Ajuste publicado:** o contexto **também** exige `CodUsuario` no `Where`. Não há Bearer no Socket; sem essa chave o servidor não autoriza o picking. As três chaves da linha continuam obrigatórias.

Where aceito (só igualdade, **sem** SQL cru):

```json
[
  { "key": "CodEmpresa", "value": 1 },
  { "key": "CodSepararEstoque", "value": 2 },
  { "key": "Item", "value": "00001" },
  { "key": "CodUsuario", "value": 4 }
]
```

SQL string neste comando → `[INVALID_PAYLOAD]`.

### §5 `separacao.falta.contexto`

Somente leitura. SERIALIZABLE termina antes da resposta. `Data[0]`:

`CodEmpresa`, `CodSepararEstoque`, `Item`, `Revisao` (SHA256 hex), `CodProduto`, `CodUnidadeMedida`, `Local`, `Demanda`, `Fisico` (SP/FN, sem QE), `Falta`, `DescricaoProduto` (opcional, `Produto.Nome`).

Quantidades: **string** decimal 14+4. Linha inexistente / fechada / já com ocorrência / sem setor → `[50090]`.

### §6 `separacao.falta.registro`

Um objeto em `Mutation`: `CodEmpresa`, `CodSepararEstoque`, `Item`, `Operacao` (UUID), `Total` (string decimal positiva), `RevisaoEsperada`, `Motivo`, `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId` (sessão do operador, igual aos scans `SP`). Sem `SessionId` o servidor usa `Session` do envelope; sem os dois → `[INVALID_PAYLOAD]`. Extras (`Situacao`, `QE`, carrinho, destinatário, senha, token, `NomeUsuario`…) → `[INVALID_PAYLOAD]`.

Sucesso: `Ocorrencia`, eco da chave, `Operacao`, `Falta`. Retry mesmo UUID + mesmo conteúdo = mesma ocorrência, sem segunda `QE`. UUID divergente → `[50091]`. Revisão mudou → `[50092]`. Linha já com ocorrência e UUID novo → `[50090]`. `ResponseIn` não é chave de idempotência.

### §7 Autoria sem token

Atendido. Autoria = `CodUsuario` do processo, gravado na ocorrência. **Não** usa `FaltaEstoquePermissao`, LoginApp nem `SeparacaoUsuarioSetor`. Bind de setor: `CodSetorEstoqueUsuario` × setor da linha, só se os dois forem `> 0`. `SessionId` na marca `QE` é a sessão do operador, não prova identidade. Destinatário do correio continua o lançador da venda.

### §8 Quantidades

String decimal nestes dois eventos (não JSON number). Invariante `demanda = fisico + falta` na unidade validada. Excesso → `[50091]`.

### §9 Erros

Envelope `Error: ["[prefixo] mensagem"]`. `Code` = `BUSINESS_RULE_VIOLATION` nos 50090–50092.

| Situação | Prefixo |
| --- | --- |
| `separacao.item` insert/update com `QE` | `[50090]` |
| Lixeira `QE` depois do F12 / flag desligada / ocorrência ambígua / autor diverge | `[50090]` Quebra de estoque nao pode ser apagada pelo carrinho. |
| Sem estágio / usuário inválido / sem permissão | `[50090]` |
| Payload extra / Where SQL / item malformado / sem `SessionId` e sem `Session` | `[INVALID_PAYLOAD]` |
| Revisão divergente | `[50092]` |
| Mesmo UUID, conteúdo diferente | `[50091]` |
| Físico + falta > demanda | `[50091]` |
| Feature desligada | `[NOT_FOUND]` Falta de estoque indisponivel. |
| Não classificado | `[INTERNAL_ERROR]` / `[SQL-CONN]` |

Não gerar UUID novo nesses erros.

### §10 Transação

Atendido. **Não** usa o CRUD autocommit. `SqlServerFaltaEstoqueRepository`: SERIALIZABLE, um commit com ocorrência + histórico + fila de correio + linha `QE`. Sem estágio → rollback inteiro. Ordem do estágio SE inalterada. Sobreposição no orçamento continua recusada.

### §11 Listen e situação

O registro emite `separacao.falta.registro.listen`. Este handler **não** emite `separacao.item.insert.listen`. O coletor relê após sucesso. Situações visíveis (não enviar): `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`. `NÃO LOCALIZADO` não é falta.

### §12 Flag

Desligado por padrão no processo sem toggle. Desktop de teste com “Falta de estoque (teste interno)” liga o registro Socket. Handler sempre registrado; desligado responde `[NOT_FOUND]`. Não usar “o evento existe” como prova de feature completa. V000010 continua pré-requisito do 7+3.

### §13 Regras 28–33

Texto pedido publicado em `docs/expedicao/regras.md`. Regra 30: `SessionId` da marca `QE` é o do operador; lixeira com estágio `SEPARANDO` apaga a marca e cancela a ocorrência. Regra 33: F12 com ocorrência **ativa** não fecha enquanto a procedure exigir `EM SEPARACAO` no cabeçalho.

### §14 Arquivos do servidor

Atualizados: regras, erros, `falta-estoque-cliente.md`, `separar.md`, `consultas.md`, `eventos.md`, `docs/socket/README.md`, `docs/comunicacao.md`, `docs/http/falta-estoque-*.md`, `pendencia-estoque-separacao.md`, `AGENTS.md`. HTTP marcado como **não** deste coletor; permanece para teste interno — não operar os dois escritores no mesmo documento.

Código: `src/socket/separacao.falta/separacao.falta.event.ts`, `src/services/falta.estoque.socket.service.ts`, `src/aplication/app.falta.estoque.socket.ts`, `src/repository/expedicao/sql.server.falta.estoque.identidade.picking.ts`.

### §15 Aceite (servidor)

1. Contexto devolve `Revisao` + saldos da linha `00001` sem JWT — **sim** (com `CodUsuario` no Where).
2. Registro com `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId`, `Total`, `Operacao`, `RevisaoEsperada`, `Motivo` grava ocorrência + uma `QE` na mesma transação — **sim**.
3. Retry mesmo `Operacao` + conteúdo — **sim**.
4. `separacao.item.insert` com `QE` → `[50090]` — **sim**.
5. F12 `FN` preserva `QE` — **já estava**.
6. Sem estágio SE: `[50090]`, rollback — **sim**.
7. Revisão alterada → `[50092]` — **sim**.
8. Handshake sem token — **sim**.
9. Correio: intenção na transação; envio desligado até homologar — **sim**.
10. Falta total não gera `Conferir` vazio; 7+3 só fecha com V000010 — **inalterado**.

### §16 Fora deste pedido

Mantido fora: atendimento posterior, `/scans` como escritor, handshake autenticado, admin LoginApp, listen dedicado, fila offline, UI de conferência para registrar falta. Exclusão com carrinho aberto passou a ser a lixeira (`separacao.item.delete`) em 2026-12-02. Correção do total (V15) **entrou** neste desktop de teste em 2026-12-04; não usar update genérico de `QE`.

### §17 O que o coletor pode fazer agora

**Feito no desktop de teste** (2026-12-02): modal F9 no carrinho, `queryMapped` em `separacao.falta.contexto` (Where com as **cinco** chaves) → `mutateMapped` em `separacao.falta.registro` (`SessionId` da sessão). Guardar `Operacao` + conteúdo para retry. Conflito `[50092]`: recarregar contexto, não somar. Constantes `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`. Lixeira da `QE` = o mesmo `separacao.item.delete` (confirmação, sem desconto no físico, relê documento/grade). Reconferir tudo **não** inclui `QE`. Estado atual: [implementacao.md](./implementacao.md).

### §18 Resumo

**Par Socket `separacao.falta.contexto` + `separacao.falta.registro` publicado, transação única, `CodUsuario` do processo, sem JWT, sem `QE` em insert/update de `separacao.item`. Exclusão da marca: lixeira `separacao.item.delete` com o carrinho ainda `SEPARANDO`. Liberado para implementação do coletor em servidor de teste; não é release de cliente.**

---

## Pedido original (coletor, 2026-12-01)


## 1. Decisão pedida

1. **Não exigir JWT / LoginApp / senha** para registrar falta.
2. **Não** usar `POST /expedicao/falta-estoque/token`, `/contexto` nem `/registros` neste coletor.
3. Expor a mesma regra de negócio em **eventos Socket.IO novos**, no envelope legado (`Session`, `ResponseIn`, `Where` / `Mutation`, `Error`).
4. Autoria no **mesmo nível do scan**: `CodUsuario` do processo executável (quem abriu o picking no ERP). Handshake **continua sem token** (regra 26).
5. **Não** reabrir `separacao.item.insert` / `update` com `Situacao = QE`. Esse caminho permanece `[50090]`.

O HTTP candidato (TLS, origens, rate limit, Bearer) não cabe neste desktop: o operador já está no picking sem senha LoginApp; `ProcessoExecutavelModel` tem `codUsuario` / `nomeUsuario` e **não** tem senha.

---

## 2. O que não mudar

| Item | Manter |
| --- | --- |
| Handshake Socket | Sem `handshakeAuth`. Não exigir token na conexão. |
| `separacao.item.*` | Só produto físico (`SP`/`FN`) no insert/update. Insert/update com `QE` → `[50090]`. Delete da linha `QE` com estágio `SEPARANDO` cancela a ocorrência (contrato 2026-12-02). |
| F12 do carrinho | Lote `FN` **preserva** `QE`. Não transformar quebra em físico. |
| Delete de `QE` pelo carrinho | Com estágio `SEPARANDO`: apaga a marca e cancela a ocorrência. Depois do F12: `[50090]`. |
| Trigger 02 | `QE` **não** vira `ItemConferir`. Conferência só do físico. |
| Soma / resumo | `QuantidadeSeparacao` e resumo do carrinho **não** incluem `QE`. |
| Destinatário do correio | Servidor resolve `UsuarioAbertura` → `NomeLegivel` → `CodUsuario`. Coletor **não** envia. |
| Fechar parcial / criar `Conferir` | Trigger + `TentarFecharSeparacaoComFalta`. Coletor **não** cria documento. |
| D1 | Total observado da linha + versão. Não somar apontamentos. Retry = mesmo UUID + mesmo conteúdo. |
| D2–D4 | Sem decisão comercial no coletor; sem atendimento posterior nesta entrega. |
| V000010 | 7+3 com linha `QE` **não fecha** sem a cobertura. Não liberar operação no cliente antes disso. |
| `/scans` e `/vinculos` HTTP | Fora deste pedido. Não usar para quantidade faltante. |

---

## 3. Eventos novos (proposta de nome)

Dois comandos. **Não** reutilizar `separacao.item`. Nomes finais ficam a cargo do servidor; o coletor só implementa depois de publicados.

| Evento | Papel | Envelope do pedido | Resposta |
| --- | --- | --- | --- |
| `separacao.falta.contexto` | Ler revisão e saldos da **linha solicitada** | Consulta: `Where` | `{ Session, ResponseIn, Data: [ … ] }` |
| `separacao.falta.registro` | Gravar ocorrência + marca `QE` no mesmo commit | Mutação: `Mutation` | `{ Session, ResponseIn, Mutation: [ … ] }` |

Canal de pedido: `${socket.id} <evento>`. Resposta no `ResponseIn` (UUID do pedido). Igual a `queryMapped` / `mutateMapped` deste app.

Não misturar consulta e mutação no mesmo handler.

O desktop escuta os avisos de registro e correção do F9. Depois do sucesso do registro, o coletor relê `separacao.item.consulta` / `separar.item.consulta` / documento. Se o insert de `QE` já disparar `separacao.item.insert.listen` e `separar.item.consulta.update.listen`, documentar; o coletor trata `QE` como marca, não como scan.

---

## 4. Identidade da linha (`Where` / chaves)

Produto isolado **não** identifica a linha. Chave:

| Campo | Tipo | Formato |
| --- | --- | --- |
| `CodEmpresa` | inteiro positivo | |
| `CodSepararEstoque` | inteiro positivo | |
| `Item` | string | **5 dígitos**, ex. `"00001"` |

`Item` é o da **linha pedida** (`ItemSepararEstoque`), não o `Item` de `ItemSeparacaoEstoque` (scan ou marca `QE`).

Contexto: `Where` lista `{ key, operator, value }` — o mesmo `QueryBuilder.buildWhereList()` do restante do app. String SQL no `Where` continua aceita no legado, mas **este** comando deve documentar só a lista.

Registro: as três chaves vão em `Mutation`, junto com os campos da operação.

---

## 5. `separacao.falta.contexto`

Somente leitura. Não cria ocorrência. Transação SERIALIZABLE (ou equivalente) **termina antes** da resposta — não manter lock enquanto o operador preenche o modal.

### `Where` (obrigatório)

`CodEmpresa`, `CodSepararEstoque`, `Item`.

### `Data` (um objeto)

| Campo | Tipo | Nota |
| --- | --- | --- |
| `CodEmpresa` | int | Eco da chave |
| `CodSepararEstoque` | int | |
| `Item` | string 5 dígitos | |
| `Revisao` | string | SHA256 hex da revisão atual (o coletor devolve em `RevisaoEsperada`) |
| `CodProduto` | int | |
| `CodUnidadeMedida` | string | Unidade validada da linha |
| `Local` | conforme DTO atual | Não inferir local por produto no cliente |
| `Demanda` | quantidade | Pedido da linha (`ItemSepararEstoque.Quantidade`) |
| `Fisico` | quantidade | Já separado válido (`SP`/`FN`). **Sem** `QE` |
| `Falta` | quantidade | Já registrada nesta linha (0 se ainda não há ocorrência) |
| `DescricaoProduto` | string | Opcional, para o modal |

Quantidades: ver [§8](#8-quantidades). Recusar linha inexistente, cancelada/fechada de forma que não aceite falta, ou que já tenha ocorrência se a regra continuar “primeiro registro só” — com `[50090]` ou prefixo novo **documentado**, sem dump SQL.

Contexto **não** substitui histórico. Serve para montar o modal e copiar `Revisao`.

---

## 6. `separacao.falta.registro`

Um objeto em `Mutation` (não lote de várias linhas nesta entrega).

### Campos aceitos

| Campo | Obrigatório | Tipo | Nota |
| --- | --- | --- | --- |
| `CodEmpresa` | sim | int | |
| `CodSepararEstoque` | sim | int | |
| `Item` | sim | string 5 dígitos | Linha **pedida** |
| `Operacao` | sim | UUID | Idempotência. Retry = **mesmo** UUID + mesmo conteúdo |
| `Total` | sim | quantidade positiva | Total **observado** não encontrado da linha. Não é acréscimo |
| `RevisaoEsperada` | sim | SHA256 hex | Igual ao `Revisao` do contexto |
| `Motivo` | sim | string | 1–1000 após trim |
| `CodUsuario` | sim | int > 0 | Autor operacional. Ver [§7](#7-autoria-sem-token) |

### Campos recusados (extras → erro de payload)

`Situacao`, `QE`, `CodCarrinho`, `ItemCarrinhoPercurso`, destinatário, `CodUsuarioDestino`, lista de permissões, atestado de venda, hash de itens, `NomeUsuario` como prova de autoria, `CodLoginApp`, senha, token.

**Atualização 2026-12-02:** `SessionId` **passa a ser campo aceito** na Mutation (sessão do operador gravada na marca `QE`, igual aos scans `SP`). Continua **sem** provar identidade. Sem o campo, o servidor usa `Session` do envelope.

O servidor **grava** `QE` no `ItemSeparacaoEstoque`. O coletor **não** envia a situação.

### Sucesso (`Mutation`)

| Campo | Nota |
| --- | --- |
| `Ocorrencia` | UUID persistido |
| Eco da chave | `CodEmpresa`, `CodSepararEstoque`, `Item` |
| `Operacao` | O UUID enviado |
| Saldos atuais | `Demanda`, `Fisico`, `Falta` (opcional; o coletor pode reler consulta) |

Reenvio autorizado (mesmo `Operacao` + mesmo conteúdo): devolver a **mesma** ocorrência, sem segunda linha `QE`, sem segundo histórico, sem segunda intenção de correio. Revalidar permissão atual (incluindo setor histórico da ocorrência). Documento já fechado **não** impede recuperar o resultado se a primeira gravação commitou.

`ResponseIn` **não** é a chave de idempotência. `Operacao` é. Após uma queda, o [desktop com V000051](../../contratos/bipagem-separacao.md) resolve o UUID original sem reenviar o lançamento.

Conteúdo diferente no mesmo UUID → conflito (`[50091]` ou prefixo de conflito de estado, ver [§9](#9-erros)).

Revisão mudou (outro scan, outro apontamento, venda) → conflito. Coletor recarrega contexto e pede de novo ao operador. **Não** somar faltas.

Linha que já tem ocorrência (UUID **novo**): recusar. Não tratar como acréscimo.

---

## 7. Autoria sem token

### Pedido

- **Não** autenticar LoginApp.
- **Não** exigir `Authorization` / JWT de propósito `expedicao.falta`.
- Handshake **inalterado**.
- `Session` (`socket.id`) **não** prova quem registrou.

### Contrato de identidade (nível do scan)

O coletor envia `CodUsuario` = `ProcessoExecutavelModel.codUsuario` (o mesmo valor que já vai em `CodSeparador` no insert físico).

O servidor:

1. Exige `CodUsuario` > 0.
2. Resolve nome e situação do usuário **no SQL** (`Usuario` ativo). Não confiar em nome enviado pelo cliente.
3. Grava `CodUsuarioRegistro` / histórico a partir dessa resolução.
4. Autoriza por **empresa + documento + setor** com a regra que já vale no picking (`SeparacaoUsuarioSetor` / setor do processo). **Não** exigir `FaltaEstoquePermissao` ligada a LoginApp — neste coletor ninguém emite `/token` nem `/permissoes`.
5. Recusar usuário inativo, de outra empresa, ou sem setor no documento.

Isto **não** é prova criptográfica. É o mesmo bar do `separacao.item.insert`. Documentar isso nas regras 28–29, em vez de manter “token dedicado”.

Remetente do correio = autor resolvido no servidor. Destinatário = lançador da venda (já definido). Coletor não escolhe nenhum dos dois.

---

## 8. Quantidades

O HTTP candidato usava **string** decimal (`"3.0000"`) para não arredondar em JSON number.

Neste Socket legado o scan manda `number`. Para a falta, o coletor aceita **um** dos dois, desde que o contrato fique explícito:

**Preferência deste coletor:** string decimal no `Total` / saldos deste evento (14 + 4 casas, sem vírgula, sem expoente, sem sinal). Evita regressão D1.

Se o servidor unificar com o restante do Socket (`number`), documentar escala 4 e a conversão **sem** `JSON number` intermediário no Node que perca casas. Respostas de saldo com quatro casas.

`Total` é o total observado da linha, não delta.

Invariante (unidade validada pelo servidor):

`demanda = fisico válido + falta válida`

Excesso numa linha **não** cobre outra. Físico + falta > demanda → `[50091]` (ou o prefixo que o servidor já usa para isso).

Servidor valida vínculo e conversão de unidade. Coletor não inventa fator.

---

## 9. Erros

Envelope Socket vigente: `Error` como `string[]`, uma linha `[identificador] mensagem`. `Code` = `BUSINESS_RULE_VIOLATION` nos THROW 50011–50099. Sem nome de tabela, sem stack, sem SQL.

Mapear o que hoje é HTTP 400/401/403/409 para esse envelope. Este app mostra `AppError.display` com o prefixo.

| Situação | Prefixo proposto | Não fazer |
| --- | --- | --- |
| Insert `separacao.item` com `QE` | `[50090]` (já existe) | Liberar o insert |
| Sem estágio SE para gravar `QE` | `[50090]` | Commit parcial |
| Sem permissão / usuário inválido | `[50090]` ou `[UNAUTHORIZED]` — **escolher um e documentar** | 401 HTTP |
| Payload extra / item malformado | `[INVALID_PAYLOAD]` | 400 JSON de acesso |
| Revisão divergente / recarregar | prefixo estável, ex. `[50090]` ou novo `[50092]` **documentado** | HTTP 409 sem prefixo |
| Mesmo UUID, conteúdo diferente | `[50091]` | Gerar outra ocorrência |
| Físico + falta > demanda | `[50091]` | Aceitar e “completar” na conferência |
| Feature desligada | `[NOT_FOUND]` ou recusa explícita **documentada** | 404 HTTP silencioso que o coletor interprete como “tente QE no item” |

Não classificado → `[INTERNAL_ERROR]` / `[SQL-CONN]` conforme o classificador atual. Não instruir o coletor a gerar **novo** UUID nesses casos.

---

## 10. Transação (obrigatório neste comando)

Mutação Socket hoje é **autocommit** (regra 16): um statement por linha. **Não** gravar a falta nesse pipeline.

`separacao.falta.registro` deve usar transação real (`begin` / `commit` / `rollback` no pool). **Um** commit com:

1. Ocorrência
2. Histórico
3. Intenção de correio (fila; envio continua assíncrono e desligado até homologar)
4. Uma linha `ItemSeparacaoEstoque` com `Situacao = QE`

Falha em qualquer passo → rollback **inteiro**. Sem `QE` órfã e sem ocorrência sem marca.

Isolamento: SERIALIZABLE (como o HTTP candidato) ou o nível que o servidor homologar **e** documentar. Relê os dados no registro e compara `RevisaoEsperada`. Não manter lock do contexto aberto até o operador confirmar.

### Estágio SE da linha `QE` (já definido; manter)

Ordem: `SEPARANDO` aberto pelo operador → `SEPARANDO` com scan dele → único `SEPARANDO` do percurso → `SEPARADO`/`AGRUPADO` iniciado por ele → último estágio SE restante (`SEPARANDO`/`SEPARADO`/`AGRUPADO`). Sem estágio → falha a operação inteira (FK do carrinho).

`QE` não recebe vínculo e não entra em `/scans`.

Sobreposição do mesmo item/produto em outras separações do orçamento: recusar (já no HTTP). Coletor não divide quantidade nem troca de documento para contornar.

---

## 11. Listen e situação do documento

Não é necessário canal `separacao.falta.*.listen` na primeira entrega.

O servidor **já** pode emitir, após o commit, os listens de item (`separacao.item.insert.listen`, `separar.item.consulta.update.listen`) e, no fechamento, `separar.update.listen` / situação do percurso.

Situações que o coletor **pode ver** e **não envia**:

| Onde | Valor |
| --- | --- |
| Item no carrinho | `QE` |
| Documento / percurso | `SEPARADO PARCIAL` (físico + falta) |
| Documento / percurso | `PENDENCIA ESTOQUE` (falta total; **sem** conferência vazia) |

Não converter isso em `SEPARADO` / `CONFERIDO` no servidor nem no cliente. `NÃO LOCALIZADO` **não** é falta.

Se o fechamento parcial gravar situação nova, o listen de situação (`allEvent: true` no coletor) precisa carregar essa string. As outras estações reconsultam após o aviso de registro ou correção.

---

## 12. Flag / ativação

Manter **desligado por padrão**. Existência do handler **não** libera o botão no instalador de cliente.

Quando desligado: o evento responde com recusa documentada (`[NOT_FOUND]` ou equivalente). Não cair no handler de `separacao.item`.

Não usar “consegui emitir token” (nem “o evento existe”) como prova de feature completa. V000010 e homologação comercial continuam pré-requisito para operação 7+3.

A restrição da interface a builds de teste vigorou até a versão 1.2.9+19.

---

## 13. Regras 28–29 — texto pedido

Substituir a redação atual (HTTP + token) por:

> **28.** Falta **não** se lança com `separacao.item.insert` nem com `Situacao = QE` no Socket legado. O comando é `separacao.falta.registro` (e a leitura prévia `separacao.falta.contexto`). As 7 físicas continuam `SP`/`FN`; as 3 faltantes são ocorrência + marca `QE` no mesmo commit. Sem estágio SE a operação falha.
>
> **29.** Autoria da quebra é o `CodUsuario` da mutação, resolvido no SQL (usuário ativo + setor do documento). `Session` **não** prova identidade. O coletor **não** envia destinatário, permissões nem `QE`. Handshake continua sem token (regra 26).

Regras 30–32 permanecem (estágio / F12 preserva `QE` / soma sem `QE` / V000010).

---

## 14. Arquivos do servidor a atualizar

Quando o handler existir:

| Arquivo | Ajuste |
| --- | --- |
| `docs/expedicao/regras.md` | 28–29 conforme §13 |
| `docs/expedicao/erros.md` | Prefixo de conflito de revisão; 50090 deixa de dizer “exige registro HTTP” |
| `docs/socket/falta-estoque-cliente.md` | Transporte Socket; sem `/token`; coletor manda `CodUsuario`; não habilitar botão até liberação |
| `docs/socket/separar.md` | Eventos novos; manter recusa de `QE` em `separacao.item` |
| `docs/socket/README.md` | Catálogo |
| `docs/comunicacao.md` | Coletor desktop **não** consome `/expedicao/falta-estoque` |
| `docs/http/falta-estoque-*.md` | Marcar: caminho HTTP **não** é o deste coletor. Manter só se outro cliente/teste interno ainda usar; senão desligar para não haver dois escritores |
| `docs/feature/falta-estoque/pendencia-estoque-separacao.md` | Identidade = Socket + `CodUsuario`, não JWT |

Dois escritores (HTTP **e** Socket) no mesmo commit de ocorrência **não** devem coexistir na operação. Escolher Socket como caminho dos coletores Flutter.

---

## 15. Critérios de aceite (servidor)

O coletor considera o contrato usável quando, em ambiente de teste com flags ligadas:

1. `separacao.falta.contexto` devolve `Revisao` + saldos da linha `00001` sem JWT.
2. `separacao.falta.registro` com `CodUsuario` do processo, `Total`, `Operacao`, `RevisaoEsperada`, `Motivo` grava ocorrência + **uma** linha `QE` na **mesma** transação.
3. Retry com o mesmo `Operacao` e o mesmo conteúdo devolve a mesma ocorrência; não duplica `QE`.
4. `separacao.item.insert` com `QE` continua `[50090]`.
5. F12 `FN` no carrinho preserva `QE`.
6. Sem estágio SE: erro prefixado; nada commitado.
7. Revisão alterada entre contexto e registro: conflito prefixado; coletor pode recarregar.
8. Handshake permanece sem token; eventos legados inalterados.
9. Correio: intenção na transação; envio continua desligado até homologar.
10. Falta total **não** gera `Conferir` vazio; 7+3 só fecha com V000010.

Cenários de negócio (já no guia do coletor): 7+3, falta total, duplo toque, conflito de revisão, dois operadores, venda reduzida. Sem atendimento posterior.

---

## 16. Fora deste pedido

- Tela/botão neste Flutter (só depois do contrato liberado)
- Correção / cancelamento da ocorrência (D7 aberto)
- Atendimento posterior, alocação, ajuste de estoque, inventário
- `/scans` como escritor do picking
- Handshake autenticado
- Cadastro de administrador LoginApp / `POST /permissoes`
- Listen dedicado de falta
- Fila offline no coletor
- Conferência: UI de registrar falta (não precisa; só não tratar lista vazia como conferido e não bipar as unidades `QE`)

---

## 17. O que o coletor fará depois que isto existir

1. Modal na **linha do pedido** (não no scan do carrinho): total + motivo. F12 confirma, ESC fecha. Sem badge de F12.
2. `queryMapped` no contexto → `mutateMapped` no registro.
3. Guardar `Operacao` e conteúdo para resolução da tentativa. Usar UUID novo só em **nova** decisão do operador.
4. Conflito: recarregar contexto, não somar.
5. Constantes `QE`, `SEPARADO PARCIAL`, `PENDENCIA ESTOQUE`. Não traduzir para `SEPARADO`.
6. Conferência inalterada no fluxo de falta, além de não completar as unidades marcadas `QE`.

Até o servidor publicar e liberar: nenhuma chamada nova neste app.

---

## 18. Resumo em uma frase

**Pedido original** — criar `separacao.falta.contexto` e `separacao.falta.registro` com autoria pelo `CodUsuario` do processo, sem JWT e sem `QE` no insert/update de `separacao.item`. A [atualização de 2026-12-02](#atualização-de-2026-12-02) documenta a exclusão pela lixeira.
