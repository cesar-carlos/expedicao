# Cancelamento integral do carrinho de separação

O desktop envia `separacao.carrinho.cancelar` uma vez por confirmação. O comando transacional existe desde a API 1.1.40. Esta revisão exige o servidor atualizado com V000029. A [lixeira de uma marca](../feature/falta-estoque/implementacao.md#cancelamento-com-controle-de-versão) continua usando `separacao.item.delete`.

Se os demais carrinhos já cobrirem a demanda, o cancelamento do último aberto pode [fechar a separação](./finalizacao-separacao.md#fechamento-ao-salvar-ou-cancelar). Confira o recibo do documento e preserve a verificação da auditoria CP do cancelamento.

## Abertura e reabertura

O [controle de percurso](../../lib/src/service/percurso_separacao.dart) consulta empresa, origem `SE`, documento e situação `EM SEPARACAO`. Dois percursos abertos impedem a operação. O início admite cabeçalho `AGUARDANDO` ou `SEPARANDO`. Se a criação retornar `[50092]`, o coletor consulta novamente e só prossegue com um único percurso válido. O insert não se repete.

- **F6 e Delete** atuam sobre a linha selecionada. A grade preserva empresa, documento, percurso, item do estágio e carrinho ao recarregar. Confira os identificadores na confirmação.
- **F4** exige cadastro ativo e `LIBERADO`. O [F11 inicial](./recuperar-carrinho.md) abre e recupera em um único comando próprio.
- **F6** exige o último estágio `SEPARADO` no percurso original aberto. O operador precisa ser o autor ou ter permissão de editar carrinho de outro usuário. O F6 não cria percurso.
- **F12 do documento** usa [`separacao.finalizar`](./finalizacao-separacao.md). O servidor é responsável pelo fechamento do percurso e do cabeçalho.

### Contrato de abertura do desktop

O processo `SE` usa o número da separação inclusive em documentos de origem `OB` e `CP`. A conferência mantém o fluxo próprio. O início do documento e a criação do percurso precedem a transação do carrinho.

1. Releia cabeçalho, percurso e cadastro. O [repositório de abertura](../../lib/src/repository/expedicao_carrinho_percurso/abertura_carrinho_repository.dart) consulta `separacao.carrinho.contexto` com `Where` em lista de pares `key` e `value` para `CodEmpresa` e `CodCarrinho`. Exija uma única linha em `Data`, com as duas chaves e `VersaoCarrinho` de 64 dígitos hexadecimais maiúsculos.
2. Envie uma única linha em `Mutation` para `separacao.carrinho.abrir` com `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`, `CodUsuario` e a versão intacta. Os códigos são inteiros positivos. Em `separacao.carrinho.reabrir`, acrescente `ItemCarrinhoPercurso` do estágio selecionado com cinco dígitos, diferente de zero.
3. Confirme uma única linha em `Mutation` com empresa, separação, carrinho, percurso, item do estágio e `Situacao` igual a `SEPARANDO`. No F6, o item precisa coincidir com o original. Releia o estágio pela chave, confira autor, último uso, cadastro, documento e percurso. No F6, valide a passagem de `FN` para `SP` e a preservação de `QE` por item, produto e quantidade.
4. Em recusa `[50090]` ou conflito `[50092]`, atualize a tela e confira a seleção. Uma perda de resposta ou um recibo incompatível deixa o resultado incerto e exige reconciliação. Não repita o comando automaticamente, não libere o cadastro e não complete por CRUD. O servidor precisa oferecer os novos canais. As outras sessões releem os dados após o [listen](./listen-situacao.md).

### Conferência das leituras do F6

O [serviço de reabertura](../../lib/src/service/carrinho_percurso_estagio_reabrir_service.dart) consulta todas as páginas de `separacao.item.select` pela empresa, separação, percurso e item do estágio. A [comparação das leituras](../../lib/src/service/separacao_reabrir_item_service.dart) inclui a chave do item, produto, unidade, quantidade decimal com quatro casas, separador, sessão, data e hora. É necessário ao menos um item ativo.

| Antes | Depois | Efeito |
| --- | --- | --- |
| `FN` | `SP` | Físico disponível para edição |
| `QE` | `QE` | Mantém a falta, inclusive se for a única leitura ativa |
| `CA` | `CA` | Continua cancelado |

O servidor faz a transição na mesma transação do cadastro e do estágio. O início e o autor permanecem, e os campos de finalização voltam a nulo. Nenhum total da separação deve mudar. Após a confirmação, o operador pode continuar as bipagens, salvar ou cancelar pelos comandos normais.

Se a resposta se perder, a recuperação mantém em memória as leituras originais e consulta novamente o estágio. Sem recibo, aceita também a situação anterior `SEPARADO` se o fechamento e as leituras originais continuarem intactos. Com recibo, exige o estágio reaberto. Uma divergência bloqueia gravações. Após reiniciar o coletor, a entrada em uma separação em andamento confere o estado atual do servidor. A comparação com a foto anterior ao F6 só existe durante a execução do aplicativo.

Em instalações antigas, um carrinho já reaberto pode estar `SEPARANDO` com leituras `FN`. A atualização não altera esses registros. Anote a empresa, a separação, o carrinho, o percurso e o estágio para verificação pelo suporte. Não repita o F6 nem altere os itens pelo CRUD.

## Antes de confirmar

Confira o número do carrinho, o percurso e o estágio. A mensagem informa que o carrinho será liberado e mostra quantos registros de separação e quantas faltas serão cancelados. Cada falta aparece com item, produto, quantidade e unidade. Se não houver registros ativos, a mensagem indica que o carrinho está vazio.

Identifique a operação por empresa, separação, carrinho, percurso e item do estágio. O mesmo carrinho físico pode já ter sido reutilizado. Envie o operador do processo em `CodUsuario` e o estágio com cinco dígitos em `ItemCarrinhoPercurso`.

- Sem faltas, envie `Quebras: []`. O servidor verifica se o estágio realmente está sem marcas.
- Com faltas, inclua cada marca uma vez com `ItemMarca`, `CodProduto` e a `VersaoQuebra` original de `separacao.falta.correcao.contexto`. Use o item da marca, distinto do campo que identifica a linha solicitada.
- A permissão `ExcluiCarrinhoOutroUsuario` pode autorizar o cancelamento de estágio e bipagens de outro operador. Cada falta exige o próprio autor.

## Diagnóstico de percurso

No servidor 1.1.40, **`[50090] Percurso nao esta aberto.`** significa que o servidor não encontrou um percurso que atendesse simultaneamente aos critérios da segunda linha abaixo. A mensagem sozinha não identifica qual campo divergiu. A validação das faltas ocorre depois dessa consulta.

O código do servidor posterior à 1.1.40 distingue percurso ausente na empresa, origem incorreta, documento divergente e situação fechada. Verifique a versão instalada antes de interpretar o texto. Para investigar dados antigos, use o diagnóstico de leitura `migrations/diagnostics/Diagnosticar-Cancelamento-50090.sql` no servidor com as chaves originais. O estado atual pode ter mudado desde a recusa.

| Registro | O que conferir na empresa informada |
| --- | --- |
| `Expedicao.SepararEstoque` | Documento solicitado em `SEPARANDO`. |
| `Expedicao.CarrinhoPercurso` | Mesmo `CodCarrinhoPercurso`, `Origem = 'SE'`, `CodOrigem = CodSepararEstoque` do pedido e `Situacao = 'EM SEPARACAO'`. |
| `Expedicao.CarrinhoPercursoEstagio` | Mesmo percurso, item e carrinho, origem SE vinculada à separação, estágio em `SEPARANDO` e operador autorizado. |
| `Expedicao.Carrinho` | `EM SEPARACAO` ou `EM USO`, sem outro estágio aberto de separação ou conferência. |

Após **Reabrir Carrinho (F6)**, releia também o percurso. O [serviço de reabertura](../../lib/src/service/carrinho_percurso_estagio_reabrir_service.dart) solicita a transação ao servidor e verifica o estágio persistido. A situação exibida na grade não comprova a situação persistida do percurso. Registre as chaves e os estados antes e depois do F6 conforme o [roteiro de homologação](../validacao-windows.md#cancelamento-após-reabertura-pelo-f6).

## Depois da tentativa

O [controlador](../../lib/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart) tenta recarregar o documento ou a lista ao terminar. Outras sessões acompanham [separacao.carrinho.cancelar.listen](./listen-situacao.md). Não use a ausência de evento como prova de falha.

| Resultado | Como proceder |
| --- | --- |
| Sucesso | Confira o estágio `CANCELADA`, a liberação do carrinho e os totais dos demais carrinhos. |
| `[50092]` | Confira histórico inválido, uso posterior ou simultâneo, estágio aberto anterior, marcas e versões. Resolva a divergência antes de confirmar novamente. |
| `[INVALID_PAYLOAD]` | Confira a mutação única, as chaves, as versões e possíveis duplicações de marca. |
| `[NOT_FOUND]` | Verifique a disponibilidade do evento e, se houver marcas, a habilitação da falta na API. |
| Timeout, queda de conexão ou recibo inválido | Aguarde a conferência do estágio original, da auditoria e dos itens antes de decidir se ainda cabe cancelar. |

### Recuperação pela auditoria CP

Antes de ler os itens, o desktop consulta `separacao.carrinho.edicao` pelas cinco chaves do estágio. Envia uma única linha em `Mutation` com `Operacao` UUID v4, a `VersaoEdicao` original e `Quebras`, mesmo sem faltas. Uma alteração pelo F7 ou F8 de outro operador invalida a confirmação. Consulte a [recuperação após mudanças no carrinho](./finalizacao-separacao.md#pendência-durante-f7-ou-f8-de-outra-sessão).

O recibo e o aviso incluem as cinco chaves do estágio, `CodUsuario`, `Operacao` e `Situacao=CANCELADA`. Na perda de resposta, use [a resolução do UUID](./separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029) antes de validar a auditoria.

Antes da confirmação, o desktop lê os itens do estágio, inclusive os físicos já cancelados, e obtém as versões das marcas dessa mesma lista. Depois do envio, inclusive após uma resposta positiva, a [verificação pendente](../../lib/src/service/recuperacao_operacao_carrinho.dart) lê todas as páginas de `expedicao.cancelamento.select` pela chave original, mesmo para venda OB e para `Quebras: []`.

Para reconhecer o cancelamento, o estágio original deve estar em `CANCELADA` e a auditoria CP deve conter exatamente um registro de motivo 1. O autor da auditoria e o da finalização devem coincidir com o operador que confirmou. Os físicos devem permanecer como `CA`, com as quantidades originais, e as marcas `QE` devem ter desaparecido. O cadastro deve estar `LIBERADO` até o próximo uso comprovado. Depois disso, deve corresponder ao estágio mais recente. Uso sobreposto, histórico ambíguo ou dados incompatíveis mantêm as gravações bloqueadas.

Um estágio ainda aberto exige ausência de auditoria. Com UUID impedido, a [prova de recuperação](finalizacao-separacao.md#prova-de-recuperação-por-uuid) permite reconhecer movimentos de SP e QE de outra sessão. Se o ERP cancelou o documento, o arquivamento exige a auditoria SE e o percurso original cancelado. Uma nova tentativa requer nova leitura das versões e confirmação. A confirmação fica gravada localmente antes do envio. Ao reabrir a separação o desktop [retoma a conferência da operação](finalizacao-separacao.md#retomada-de-salvar-e-cancelar-após-reinício) sem reenviar o cancelamento.

Em `Expedicao.Cancelamento`, procure pela empresa, origem `CP`, `CodOrigem` igual ao percurso e `ItemOrigem` igual ao estágio. Cada sucesso gera uma linha, mesmo sem falta. Compare autor, bipagens e marcas. Se o estágio continuar aberto e sem auditoria, atualize os contextos e peça nova confirmação. Encaminhe divergências para análise. **Nunca reenvie automaticamente nem execute exclusões individuais para completar a operação.**

Fontes no servidor `expedicao-server` — `docs/socket/cancelamento-carrinho.md` e `src/sql/expedicao/carrinho.cancelar.validar.sql`. No desktop, consulte o [repositório da mutação](../../lib/src/repository/expedicao_cancelamento/cancelamento_carrinho_separacao_repository.dart).
