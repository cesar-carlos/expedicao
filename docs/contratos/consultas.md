# Consultas Socket.IO

Pedido: `${socket.id} <evento>`. Envelope: [consulta Socket.IO](./consulta-socket.md). Sem `LIMIT`, a página é 1500 — [paginação](./paginacao.md).

`consulta` usa a view (joins) e devolve o DTO `*ConsultaModel`. `select` lê a tabela e devolve o DTO de gravação. Os dois aceitam `Where`, `Pagination` e `OrderBy`.

Repositórios em `lib/src/repository/`. Listen em `*_event_repository.dart` — canal **sem** `socket.id`.

## Perfil do operador

Em SE e CO, consultar `usuario.consulta` por `CodEmpresa` e `CodUsuario` do processo ERP. Ler todas as páginas e exigir exatamente um perfil ativo, sem duplicidade. Em SE, conferir o setor com o processo, tratando nulo como zero e recusando setor negativo. Em CO, mudança de setor não remove a titularidade.

Na recuperação, comparar o setor da etapa com o perfil carregado (nulo equivale a zero) e conferir as permissões de editar, salvar e excluir carrinhos alheios antes de retomar o trabalho. Em divergência, reabrir pelo ERP com o cadastro correto. Preservar as pendências e o setor de cada comando. A sessão Socket.IO identifica a conexão. A autorização transacional cabe ao servidor.

## Expedição — separar

O [bloqueio temporário pelo ERP](./listen-situacao.md#cancelamento-da-separação-pelo-erp) usa `separacao.cancelamento.consulta` e `separacao.cancelamento.listen` em `AppSocketConfig`. A consulta recebe somente empresa e separação no `Where`.

| Evento | Repositório | Nota |
| --- | --- | --- |
| `separar.consulta` | `SepararConsultaRepository` | Este app **não** filtra pelo setor do usuário. Se filtrar: `CodSetorEstoque =` vira `EXISTS`. Não usar `LIKE` em `CodSetoresEstoque`. [Setor](./setor-estoque.md) |
| `separacao.iniciar` | `SepararRepository.iniciar` | [F4 da separação](#f4-da-separação). Inicia ou confirma documento e percurso antes da abertura. |
| `separar.select` | `SepararRepository` | Tabela `SepararEstoque` |
| `separar.item.consulta` | `SepararItemConsultaRepository` | Lista paginada com `allRows()`. Unidades vêm em `separar.item.unidade.medida.consulta`. O coletor lê `QuantidadeFaltaEstoque` por linha pedida nas bases migradas. Se a coluna estiver ausente, usa `0` |
| `separar.item.unidade.medida.consulta` | `SepararItemUnidadeConsultaRepository` | Documento inteiro (`CodEmpresa` + `CodSepararEstoque`), `allRows(thenBy: ItemUnidadeMedida)`, memória. [Conversão](./conversao-unidade.md) |
| `separar.item.select` | `SepararItemRepository` | Tabela `ItemSepararEstoque` |
| `separacao.item.consulta` | `SeparacaoItemConsultaRepository` | O que já foi para o carrinho. Depois de `separacao.falta.registro`, a marca `QE` **pode** aparecer aqui. Não converter em `FN`/`SP` nem somar no físico. Lixeira (`delete`) com estágio `SEPARANDO` faz a linha sumir |
| `separacao.item.resumo.consulta` | `SeparacaoItemResumoConsultaRepository` | Quantidade agregada por produto. `QuantidadeSeparacao` **não** inclui `QE` |
| `separacao.item.select` | `SeparacaoItemRepository` | Leituras da tabela `ItemSeparacaoEstoque`. O F7 e o F8 leem todas as páginas e validam os vínculos de estágio. A inclusão usa `separacao.item.bipar`. |
| `separacao.carrinho.contexto` | `AberturaCarrinhoRepository.consultarVersao` | F4, F6 e F11 consultam por `CodEmpresa` e `CodCarrinho`. A única linha de `Data` devolve as duas chaves e `VersaoCarrinho` com 64 dígitos hexadecimais maiúsculos. |
| `separacao.carrinho.recuperar.bloqueios` | `BloqueiosF11` | [Restrições por carrinho e documento](recuperar-carrinho.md#restrições-por-carrinho) |
| `separacao.falta.exclusao.consulta` | `PendenciaExclusaoQE` | [Comprovação da lixeira](excluir-cancelar-item.md#comprovação-da-exclusão-de-qe) |
| `separacao.carrinho.recuperar.previa` | `PreviaRecuperacao.consultar` | `Where` com a empresa, o operador, ambas as separações, a etiqueta identificada por código, o estágio de origem, o destino conforme a tela e `VersaoCarrinho`. Retorna `VersaoPrevia` e `Itens`. |
| `separacao.carrinho.recuperar.resolver` | `TentativaRecuperacao.resolver` | [Decisão da V000030](./recuperar-carrinho.md#falha-e-revisão) para ambos os comandos, com `Aplicada` e `Recibo`. |
| `separacao.carrinho.recuperar.revisao` | `RevisaoRecuperacaoRepository` | [Revisões da V000032](./recuperar-carrinho.md#revisão-dos-produtos) pendentes no documento ou histórico pelo UUID. Cada linha traz `TeveReserva`, `SegundosReserva` e `PodeRevisar`. |
| `separacao.carrinho.recuperar.reservar` | `RevisaoRecuperacaoRepository.reservar` | Reserva a revisão ou renova a sessão por 120 segundos. |
| `separacao.carrinho.recuperar.progresso` | `RevisaoRecuperacaoRepository.progresso` | Registra o total retirado por produto e unidade com a versão atual. |
| `separacao.carrinho.recuperar.liberar` | `RevisaoRecuperacaoRepository.liberar` | Libera a reserva ao adiar e mantém o progresso. |
| `separacao.carrinho.recuperar.revisar` | `RevisaoRecuperacaoRepository.registrarCiencia` | Registra a ciência explícita com reserva e versão válidas. |
| `separacao.carrinho.recuperar` | `PreviaRecuperacao.enviar` | [F11 inicial](./recuperar-carrinho.md#início-pelo-f11) envia a origem cancelada e abre um novo estágio. Em `AGUARDANDO`, omite o percurso de destino. Em `SEPARANDO`, envia o percurso aberto. |
| `separacao.carrinho.recuperar.itens` | `PreviaRecuperacao.enviar` | F11 em edição envia a origem cancelada e as chaves do percurso e do estágio já abertos. O servidor calcula o saldo nos dois fluxos. |
| `separacao.carrinho.edicao` | `EdicaoCarrinhoSeparacaoRepository.consultarVersao` | Antes de F7, F8, salvamento ou cancelamento, consultar por empresa, separação, carrinho, percurso e item do estágio. A linha de `Data` repete essas chaves e traz `VersaoEdicao` com 64 dígitos hexadecimais maiúsculos. |
| `separacao.carrinho.separarTudo` | `OperacaoLote.enviar` | [F7](./separar-conferir-tudo.md) envia todos os saldos positivos permitidos no documento. |
| `separacao.carrinho.reconferirTudo` | `OperacaoLote.enviar` | [F8](./reconferir-tudo.md) envia todas as SP permitidas do estágio aberto. |
| `separacao.carrinho.edicao` | `EdicaoCarrinhoSeparacaoRepository.reaberto` | Acrescentar `CodUsuario` e `VersaoAnterior` às cinco chaves para conferir a reabertura F6 por meio de `Reaberto`. |
| `separacao.carrinho.separarTudo.recibo` e `separacao.carrinho.reconferirTudo.recibo` | `OperacaoLote.consultar` | Consultar pelas cinco chaves mais `CodUsuario` e `Operacao`. [Recuperação do lote](./separar-conferir-tudo.md#recuperação-do-f7-e-do-f8). |
| `separacao.carrinho.<ação>.resolver` | `OperacaoCarrinhoSE.resolver` | [Decisão da V000029](./separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029) para `separarTudo`, `reconferirTudo`, `salvar` e `cancelar`. |
| `separacao.carrinho.salvar` | `SalvarCarrinhoRepository.salvar` | [Salvamento](./salvamento-carrinho.md) com `Operacao`, `VersaoEdicao` e `Itens`. |
| `separacao.carrinho.cancelar` | `CancelamentoCarrinhoSeparacaoRepository.cancelar` | [Cancelamento integral](./cancelamento-carrinho.md) com `Operacao`, `VersaoEdicao` e `Quebras`, inclusive `[]`. |
| `separacao.falta.cobertura` | [Cobertura da linha](bipagem-separacao.md#cobertura-antes-de-liberar-a-próxima-ação) | Cinco filtros do contexto. Consulta a falta atual após SP ou F9, inclusive com lançamentos desligados. |
| `separacao.falta.contexto` | `SeparacaoFaltaRepository.consultar` | Where: `CodEmpresa`, `CodSepararEstoque`, `Item` (5 dígitos da linha pedida), `CodUsuario`, `CodSetorEstoqueUsuario`. Sem SQL cru. Flag desligada → `[NOT_FOUND]`. Bind de setor no servidor: usuário × produto só se os dois forem `> 0`. Se a linha já tem `QuantidadeFaltaEstoque > 0`, este coletor **não** chama o evento. Recusa `[50090] Linha já possui ocorrência.` (falta ou retirada ≠ 0) **não** se repete e **não** é `[50092]`; o F9 tenta a correção V15. [Setor](./setor-estoque.md) |
| `separacao.falta.registro` | `SeparacaoFaltaRepository.registrar` | Mutation inclui `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId` e a seleção explícita do carrinho (`CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso` com 5 dígitos). Sem `SessionId` o servidor usa `Session` do envelope. Transação SERIALIZABLE. Relê consultas e avisa as outras estações por `separacao.falta.registro.listen`. F9 depois de cancelar pela lixeira revive a mesma ocorrência. Linha com ocorrência ativa: o modal **não** chama este evento |
| `separacao.falta.correcao.contexto` | `SeparacaoFaltaRepository.consultarCorrecao` | V15. Mesmo Where do contexto. `Data[0]` traz `Ocorrencia`, `ItemMarca`, `VersaoQuebra`, destino da QE e saldos. `[NOT_FOUND]`/timeout → aviso legado. Sem Pagination/OrderBy |
| `separacao.falta.correcao` | `SeparacaoFaltaRepository.corrigir` | V15. Mutation: identidade da linha, `Ocorrencia`, `ItemMarca`, destino copiado do contexto, `Operacao`, `Total`, `RevisaoEsperada`, `Motivo`, `CodUsuario`, `CodSetorEstoqueUsuario`, `SessionId`. Total substitui. Relê consultas e recebe `separacao.falta.correcao.listen` de outras estações |

Eventos do servidor que este coletor **não** emite hoje: `separar.progresso.consulta` (totais físicos; também não inclui `QE`; soma `QuantidadeItensFaltaEstoque` no documento — excesso cobre na UI, não no F12), `separar.estoque.item.impresso.consulta`, `separar.usuario.setor.consulta` / `select`. Bind de setor da falta: o coletor manda `CodSetorEstoqueUsuario` (setor do processo; `0` se não houver); o `CodSetorEstoque` do produto o servidor lê na linha. Só compara se os dois forem `> 0`. [Setor](./setor-estoque.md). Falta: [feature](../feature/falta-estoque/README.md).

Escuta periódica **sem pedido**: `separar.consulta.listen`. Página padrão 20. Este desktop **não** escuta esse canal e **não** refaz `separar.consulta` no mesmo tick. Emergência: [proteções](./protecoes-servidor.md).

### Mutação e listen — separar

| Pedido | Listen que este app escuta |
| --- | --- |
| [F7 por setor](./separar-conferir-tudo.md) | `separacao.carrinho.separarTudo.listen` com `ItensAdicionados` |
| [F8 por setor](./reconferir-tudo.md) | `separacao.carrinho.reconferirTudo.listen` com `ItensRemovidos` |
| [F11 inicial](./recuperar-carrinho.md) | `separacao.carrinho.recuperar.listen` com o recibo. Ao iniciar o documento, o servidor também tenta avisar a lista por `separar.update.listen`. |
| [F11 no carrinho aberto](./recuperar-carrinho.md) | `separacao.carrinho.recuperar.itens.listen` com o recibo. Não há aviso por produto. |
| [F12 do documento](./finalizacao-separacao.md) `separacao.finalizar` e `separacao.finalizar.recibo` | `separacao.finalizar.listen` após commit |
| `separar.insert` / `update` / `delete` | `separar.insert.listen`, `separar.update.listen`, `separar.delete.listen` |
| `separar.item.*` | `separar.item.insert.listen`, `separar.item.delete.listen` |
| [`separacao.item.bipar`](bipagem-separacao.md) e `separacao.item.delete` | `separacao.item.insert.listen` ou `separacao.item.delete.listen` e `separar.item.consulta.update.listen` |

O update da tela de picking escuta `separar.item.consulta.update.listen` (emitido ao gravar item no carrinho), não `separar.item.update.listen`.

`carrinho.percurso.estagio` insert/update também emite `separar.update.listen`. Insert do próprio carrinho **não** vai para a grade pelo listen (`allEvent: false`). Detalhe: [listen da situação](./listen-situacao.md). `Item` da tabela vs da grade: [chave de Item](./item-chave.md). Setor: [setor de estoque](./setor-estoque.md).

## Expedição — conferir

| Evento | Repositório | Nota |
| --- | --- | --- |
| `conferir.consulta` | `ConferirConsultaRepository` | Documento a conferir |
| `carrinho.conferir.consulta` | `ConferirCarrinhoConsultaRepository` | O coletor só aceita leitura se o código existir aqui |
| `conferir.select` | `ConferirRepository` | Tabela `Conferir`. **Não** criar documento por aqui — a trigger gera |
| `conferir.item.consulta` | `ConferirItemConsultaRepository` | Mandar `CodCarrinho` no `WHERE` (`ItemConferir` **não** tem essa coluna). Traz `CodSetorEstoque` do produto. Recusa de setor é no app. [Setor](./setor-estoque.md) |
| `conferir.item.unidade.medida.consulta` | `ConferirItemUnidadeConsultaRepository` | Documento inteiro (`CodEmpresa` + `CodConferir`), **sem** `CodCarrinho`. `allRows(thenBy: ItemUnidadeMedida)`. [Conversão](./conversao-unidade.md) |
| `conferir.separacao.item.consulta` | `ConferirItemConsultaSeparacaoRepository` | Item da separação visto na conferência |
| `conferir.item.select` | `ConferirItemRepository` | Sem `CodCarrinho` |
| `conferencia.item.consulta` | `ConferenciaItemConsultaRepository` | Leituras por empresa, conferência e carrinho. Conferir o estágio CO e excluir CA dos totais. |
| `conferencia.item.select` | `ConferenciaItemRepository` | Tabela `ItemConferencia` |

### F4 da conferência

Ao validar a etiqueta, [ConferenciaSituacaoCarrinhoService](../../lib/src/service/conferencia_situacao_carrinho_service.dart) consulta `carrinho.conferir.consulta` por empresa, conferência e carrinho. A grade completa e a consulta individual ordenam por `CodCarrinhoPercurso` e `ItemCarrinhoPercurso`, ambos ascendentes. A projeção não expõe `Item`. Ordenar por esse nome causa o erro SQL 207 antes da abertura.

A validação do F4 e a releitura individual da grade exigem uma única linha com as três chaves solicitadas. A ausência de linha impede a abertura. Se houver duplicidade ou divergência, o coletor interrompe a ação sem escolher o primeiro resultado. Veja os [testes do pedido Socket.IO](../../test/src/service/conferencia_situacao_carrinho_service_test.dart).

A abertura exige servidor com `conferencia.carrinho.abrir`. Após validar o documento e o [percurso herdado](./recuperacao-grades-totais.md), o coletor consulta `separacao.carrinho.contexto` com `Where` em lista por `CodEmpresa` e `CodCarrinho`. O único registro de `Data` deve repetir a chave e fornecer `VersaoCarrinho` com 64 caracteres hexadecimais maiúsculos.

A única linha de `Mutation` contém `CodEmpresa`, `CodConferir`, `CodCarrinho`, `CodCarrinhoPercurso`, `CodUsuario` (inteiros positivos), `VersaoCarrinho` intacta e `Operacao` (UUID v4 novo por confirmação). Em pausa, após confirmação explícita, envie também `RetomarPausa: true` e a `VersaoPausa` consultada antes do diálogo. Omita ambas fora da pausa. O servidor valida a autorização, abre ou retoma o próprio estágio CO e deixa cabeçalho e percurso em `EM CONFERENCIA`. O coletor exige os dois estados na releitura antes de editar. O recibo contém os cinco códigos, `Operacao`, `ItemCarrinhoPercurso` com cinco dígitos diferente de zero e `Situacao = CONFERINDO`. A resposta do próprio operador pode confirmar o mesmo estágio sem novo evento.

| Cabeçalho antes do F4 | Percurso SE aceito |
| --- | --- |
| AGUARDANDO | SEPARADO ou SEPARADO PARCIAL conforme a separação |
| EM CONFERENCIA | EM CONFERENCIA |
| EM ANDAMENTO | EM ANDAMENTO ou EM CONFERENCIA |
| EM PAUSA ou PAUSADA | EM PAUSA, PAUSADA, EM ANDAMENTO ou EM CONFERENCIA |

A retomada aceita um novo carrinho separado ou o próprio estágio CONFERINDO. O servidor verifica o [vínculo e o setor](../conferencia/README.md). O recibo e o aviso omitem as versões e `RetomarPausa`. Consulte a [recuperação por UUID](./finalizacao-conferencia.md#recuperação-do-f4-e-do-f12) na V000054. Uma mudança entre pausa e atividade durante a confirmação exige nova revisão.

O coletor relê documento, percurso, demanda, estágio exato e grades. Falha ou perda de resposta exige releitura e revisão, sem repetir a mutação ou recorrer ao CRUD. Editar abre o estágio existente. Agrupar e desagrupar atualizam estágios existentes. Cancelar CO devolve o cadastro a `SEPARADO` em [uma única transação](./cancelamento-conferencia.md).

Lista vazia em `conferir.item.consulta` **não** significa conferência completa.

Para supervisão em outra estação, consulte o [histórico do F4 e F12](./finalizacao-conferencia.md#histórico-supervisionado-em-outra-estação) por `conferencia.operacoes.detalhes.consulta`. A consulta usa o operador da empresa do processo CO e pode ser feita mesmo com gravações bloqueadas.

### Mutação e listen — conferir

| Pedido | Listen |
| --- | --- |
| `conferencia.observacao` | `conferir.update.listen` |
| `conferencia.item.registrar` | `conferencia.item.registrar.listen` |
| `conferencia.item.registrar.resolver` | Decisão pelo UUID original, sem novo aviso |

O [registro de leituras](./leituras-conferencia.md) cobre bipagem, lixeira, F7 e F8. A origem relê pelo recibo e as outras sessões pelo aviso.

O [salvamento do carrinho](./salvamento-conferencia.md) usa `conferencia.carrinho.salvar` e o respectivo `.listen`. O [F12 do documento](./finalizacao-conferencia.md) usa `conferencia.finalizar`, resolve o UUID em `conferencia.finalizar.resolver` e consulta `conferencia.finalizar.recibo` na recuperação.

`conferir.update.listen` é o canal da **situação do documento** (`allEvent: true`). Insert de carrinho na grade: `allEvent: false`. Detalhe: [listen da situação](./listen-situacao.md). `Item`: [chave de Item](./item-chave.md).

## Carrinho e percurso

| Evento | Repositório | Nota |
| --- | --- | --- |
| `carrinho.consulta` | `CarrinhoConsultaRepository` | View do cadastro + percurso atual. Scan do diálogo |
| `carrinho.select` | `CarrinhoRepository` | Tabela. Situação do cadastro (`LIBERADO`, `EM SEPARACAO`…) |
| `carrinho.percurso.select` | `CarrinhoPercursoRepository` | Cabeçalho (`SE` + `CodSepararEstoque`) |
| `carrinho.percurso.estagio.consulta` | `CarrinhoPercursoEstagioConsultaRepository` | Grade de carrinhos do documento (view) |
| `carrinho.percurso.estagio.select` | `CarrinhoPercursoEstagioRepository` | Linha de gravação. Cancelar, editar, recuperar |
| `carrinho.percurso.agrupamento.consulta` | `CarrinhoPercursoAgrupamentoConsultaRepository` | Scan e grade do agrupar |
| `carrinho.percurso.agrupamento.select` | `CarrinhoPercursoAgrupamentoRepository` | Tabela do agrupamento |
| `expedicao.percurso.estagio.select` | `ExpedicaoEstagioRepository` | Leitura por `select`, sem `consulta`; também registra mutações. O servidor **não** emite `*.listen` nesta feature |

`carrinho.percurso.consulta` no servidor reusa o SQL de estágio. Este coletor pede `carrinho.percurso.estagio.consulta`.

Listen: `carrinho.*.listen`, `carrinho.percurso.estagio.*.listen`, `conferencia.carrinho.agrupar.listen` e `conferencia.carrinho.desagrupar.listen`. Estágio update também emite `carrinho.percurso.update.listen`.

### F4 da separação

O desktop valida o carrinho e consulta o cabeçalho e o percurso. Com o documento em `AGUARDANDO` ou `SEPARANDO`, envia uma única linha em `Mutation` por `separacao.iniciar`. A linha contém `CodEmpresa`, `CodSepararEstoque`, `CodUsuario` e `CodSetorEstoque`. Os três primeiros são inteiros positivos. O setor é o do processo, com zero para operador sem setor. Quando positivo, o servidor exige vínculo único do operador com o setor na separação.

Na mesma transação, o servidor cria ou confirma o percurso SE e deixa o documento em `SEPARANDO`. O recibo repete os quatro campos e acrescenta `CodCarrinhoPercurso` inteiro positivo e `Situacao` igual a `SEPARANDO`. O desktop exige exatamente uma linha em `Mutation` e relê o cabeçalho e o percurso correspondente em `EM SEPARACAO`. Só depois solicita a reserva do carrinho por `separacao.carrinho.abrir`, com nova consulta preventiva. Se a abertura falhar, o início já confirmado permanece válido.

Se a confirmação do início se perder, consultar novamente o documento e o percurso e exigir nova ação do operador. Nunca reenviar automaticamente nem completar o início com `carrinho.percurso.insert` ou `separar.update`. O F5 continua usando a atualização de observações.

O [F11 inicial](./recuperar-carrinho.md) abre o novo estágio no próprio comando de recuperação. Na conferência, use o [F4 da conferência](#f4-da-conferência).

### Scan do carrinho — o que consulta

O diálogo (`CarrinhoController.getCarrinho`) emite `carrinho.consulta` com `CodEmpresa` + `CodigoBarras`. A view já traz o ponto atual:

- `Situacao` — cadastro (`LIBERADO`, `EM SEPARACAO`, `CONFERIDO`…)
- `Origem` / `CodOrigem` — documento em que o carrinho está
- `DescricaoPercursoEstagio` — estágio (vem no JSON; o diálogo **não** mostra)
- `NomeSetorEstoque`

A tela mostra Situação, Local (`Origem`) e Setor. O scan **não** navega até esse documento. É um portão da tela aberta: *este carrinho pode entrar aqui?*

| Origem da tela | Depois do `carrinho.consulta` |
| --- | --- |
| Separação | Só aceita `Situacao = LIBERADO`. Ocupado em outro ponto → recusa |
| Conferência | `carrinho.conferir.consulta` exige carrinho único no documento. F4 admite `AGUARDANDO` ou o próprio estágio `CONFERINDO` com documento em pausa, em andamento ou em conferência, sujeito à autorização do servidor. |
| Agrupar | Outro scan (`faindCart`): `carrinho.percurso.agrupamento.consulta` com `equals` em `CodigoBarrasCarrinho`, já filtrado pelo documento. Destino tem de estar `CONFERIDO`. [Agrupar](./agrupar-carrinho.md) |

Não há um `getSituacao(codCarrinho)` genérico fora desses fluxos. Cadastro: `CarrinhoService.consulta` / `select`. Conferência do documento: `ConferenciaSituacaoCarrinhoService`.

### `carrinho.percurso.estagio` — quem consulta o quê

**View** (`*.consulta`) — lista da grade e recarga depois de gravar. Sempre `allRows()`.

| Chamada | `WHERE` | Uso |
| --- | --- | --- |
| `SepararConsultaServices.carrinhosPercurso` | `CodEmpresa` + `Origem = SE` + `CodOrigem` (+ `CodCarrinhoPercurso` / `Item`) | Grade, `existsOpenCart()`, validar ao finalizar, recarregar o estágio adicionado |
| `ConferirConsultaServices.carrinhosPercurso` | Igual, com `Origem = CO` e `CodOrigem` do conferir | Grade de conferidos, `existsOpenCart()`, recarregar depois de adicionar |

`CarrinhoPercursoServices.consultaPercurso` reusa o mesmo evento (`OrderBy` `CodCarrinhoPercurso, Item`) e **não é chamado**.

**Tabela** (`*.select`) — linha de gravação. `CarrinhoPercursoEstagioServices.select` aplica `withAllRows()`.

| Chamada | `WHERE` | Uso |
| --- | --- | --- |
| Recuperar carrinho (separação) | `CodEmpresa` + `CodCarrinho` | O último uso de todo o histórico precisa ser um estágio `CANCELADA` de origem `SE` desta separação ou de outra integralmente cancelada. [Ordem e desempate](./recuperar-carrinho.md#estágio-cancelado-e-percurso-cancelado) |
| Recuperar itens (separação) | `CodEmpresa` + `CodCarrinho` | Último uso igual ao estágio em edição e penúltimo uso cancelado, ambos de origem `SE`. O estágio em edição pertence à separação atual. |
| Cancelar / editar / carregar (separado e conferido) | `CodEmpresa` + `CodCarrinhoPercurso` + `CodCarrinho` + `Item` (+ estágio no cancelar) | Confirmar usuário e gravar |
| Armazenar `_liberarCarrinhos` | `CodEmpresa` + `CodCarrinhoPercurso` + `Situacao = SEPARADO` | Quais carrinhos liberar |

## Produto, usuário, setor, armazenagem

| Evento | Repositório | Nota |
| --- | --- | --- |
| `estoque.produto.consulta` | `ProdutoConsultaRepository` | A view expõe `CodigoBarras` (alias de `CodigoBarras1`) e `CodigoBarras2`. `ProdutoService` consulta o primeiro por `CodigoBarras` |
| `usuario.consulta` / `usuario.select` | `UsuarioConsultaRepository` / `UsuarioRepository` | HTTP paralelo: [consulta HTTP](./consulta-http.md) |
| `armazenar.select` | `ArmazenarRepository` | Leitura por `select`, sem `consulta`; também registra mutações |
| `armazenar.item.select` | `ArmazenarItemRepository` | Também tem `armazenar.item.consulta` no servidor |
| `tipo.operacao.expedicao.select` | `TipoOperacaoRepository` | Leitura por `select`; também registra mutações |
| `tipo.operacao.armazenagem.select` | `TipoOperacaoArmazenagemRepository` | Leitura por `select`; também registra mutações |
| `processo.executavel.select` | `ProcessoExecutavelRepository` | Leitura por `select`; também registra mutações. Traz `CodSetorEstoque` e `CodSetorConferencia` do usuário |
| `expedicao.cancelamento.select` | `CancelamentoRepository` | Leitura por `select`; também registra mutações |
| `setor.estoque.select` | *(não usado neste app)* | Cadastro de setor. A recusa usa o processo + `CodSetorEstoque` do item. [Setor](./setor-estoque.md) |
| `sequencia.select` | *(não usado neste app)* | Nome **não** é `sequencia.registro.select` |

### Conversão de unidade

Contrato: [conversão de unidade](./conversao-unidade.md).

No carrinho o coletor emite `separar.item.unidade.medida.consulta` / `conferir.item.unidade.medida.consulta`. O bip casa `ConversaoUnidadeMedida.Codigo` (JSON `CodigoBarras`) **antes** de `CodProduto`.

`produto.conversao.unidade.consulta` (`EstoqueProdutoConversaoUnidadeConsultaRepository`) é lookup avulso de estoque (`Where` na coluna `Codigo`). Canal `${socket.id} produto.conversao.unidade.consulta`. Sem `ResponseIn`, o fallback ainda é o nome antigo `estoque.produto.conversao.unidade.consulta`. **Não** entra no bip do carrinho.

## `WHERE` obrigatório na janela do carrinho

```dart
QueryBuilder()
    .equals('CodEmpresa', codEmpresa)
    .equals('CodConferir', codConferir)
    .equals('CodCarrinho', codCarrinho);
```

Usar em `conferir.item.consulta` e `conferencia.item.consulta`. Sem `CodCarrinho`, o servidor responde `[INVALID_PAYLOAD] <evento> exige CodCarrinho no Where.` A releitura após `conferencia.item.registrar` também precisa do campo — filtrar só por `Item` não basta.

`ConferirConsultaServices.validarTotaisDocumento()` usa `conferir.item.select` sem `CodCarrinho`. O F12 exibe o número de linhas do documento depois de verificar que há itens e que todas as quantidades foram conferidas.

## O que não é consulta de lista

- Mutação (`insert` / `update` / `delete`) — mesmo envelope de sessão, campo `Mutation`
- Broadcast `*.listen` depois de gravar — o cliente só escuta
- `separar.consulta.listen` — poll do processo, não usa o envelope de pedido
- Rotas HTTP `/usuarios` e login — [consulta HTTP](./consulta-http.md)
- Prefixo HTTP `/expedicao/falta-estoque` — teste interno da API; este desktop **não** consome. Falta: `separacao.falta.contexto` / `separacao.falta.registro`. Correção V15: `separacao.falta.correcao.contexto` / `separacao.falta.correcao`. Não inventar insert/update `separacao.item` com `QE`. Excluir a marca com o carrinho aberto: `separacao.item.delete`

## Revisão dos serviços e parâmetros — 2026-11-13

Esta seção registra a revisão de novembro. Para a abertura e a recuperação atuais, consulte os [eventos da separação](#expedição--separar) e o [F4 da conferência](#f4-da-conferência).

Comparação estática com `docs/socket/consultas.md`, `docs/socket/eventos.md`, `docs/socket/conferir.md` e, onde a documentação diverge, `src/aplication/app.socket.config.ts`, handlers, DTOs e SQL do servidor. Os 89 sufixos distintos declarados nos repositórios Dart existem no registro do servidor. Isso verifica os nomes, não comprova a execução de todas as operações.

| Serviço / operação | Parâmetros e comportamento conferidos |
| --- | --- |
| Cabeçalho separar / conferir | `CodEmpresa` + `CodSepararEstoque` / `CodConferir` |
| Itens de separação | Empresa + documento; consultas de carrinho acrescentam carrinho ou percurso + estágio; listas completas usam `allRows` |
| Itens da janela de conferência | Empresa + conferência + `CodCarrinho`; conversões de unidade usam somente empresa + conferência |
| Estágios do documento | Empresa + `Origem` (`SE` / `CO`) + `CodOrigem`; ordenação corrigida para `CodCarrinhoPercurso, Item` |
| Carrinhos a conferir | Empresa + conferência; ordenação corrigida para `CodCarrinhoPercurso, ItemCarrinhoPercurso` |
| Abertura de estágio | Consulta `Origem` + `Ativo = S`, ordena por `Sequencia, CodPercursoEstagio`, pede uma linha. Sem estágio válido, interrompe antes de atualizar carrinho ou inserir estágio. Não mantém cache entre aberturas |
| Mutação de estágio | Empresa, percurso, carrinho, estágio, origem/documento do processo, situação, usuário e data/hora. Na conferência, estágio `CO` referencia o percurso da separação `SE` |
| Atualização de percurso por origem | Empresa + origem + documento, excluindo `CANCELADA`; seleciona explicitamente o maior `CodCarrinhoPercurso` com `LIMIT=1`, em vez de usar o último registro de uma página sem ordem |
| Insert de separação / conferência | Empresa + documento + percurso + `ItemCarrinhoPercurso`, produto, unidade, quantidade, operador, sessão e data/hora; `Item` vazio para geração no servidor |
| Update/delete de itens | DTO de gravação obtido por `select` ou convertido da view; chave empresa + documento + `Item`. Ações do carrinho consultam percurso + estágio; métodos do documento mantêm escopo do documento |
| Agrupar / desagrupar | Empresa, percurso e conferência. Valida o destino e envia [um comando por operação](./agrupar-carrinho.md), inclusive em lote. |
| Usuário / produto | `CodUsuario` e `CodProduto` são cadastros globais; não acrescentar `CodEmpresa` sem coluna no contrato. Código de barras do produto usa o alias `CodigoBarras` da view |

As descrições antigas “só select” confundiam ausência de `consulta` com ausência de mutação. O registro e os handlers atuais também oferecem insert/update/delete para estágio, armazenar, tipos de operação, processo e cancelamento; os repositórios correspondentes não devem ser removidos por essa descrição.

Teste local: `test/src/service/service_socket_contract_test.dart` usa serviços e repositórios reais com socket em memória para conferir filtros, ordenação e mutações da abertura/atualização do percurso. Nenhuma API ou base SQL é acessada. Operações compostas continuam sem garantia de transação única ou idempotência; a ordenação composta não oferece isolamento contra alterações concorrentes entre páginas.
