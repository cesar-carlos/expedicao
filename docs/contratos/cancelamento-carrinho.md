# Cancelamento integral do carrinho de separação

O desktop 1.2.11+21 envia `separacao.carrinho.cancelar` uma vez por confirmação. A API 1.1.40 valida e grava o conjunto em uma transação. A [lixeira de uma marca](../feature/falta-estoque/implementacao.md#cancelamento-com-controle-de-versão) continua usando `separacao.item.delete`.

## Abertura e reabertura

Na revisão local posterior ao desktop 1.2.11+21, o [controle de percurso](../../lib/src/service/percurso_separacao.dart) consulta empresa, origem `SE`, documento e situação `EM SEPARACAO`. Dois percursos abertos impedem a operação. O início admite cabeçalho `AGUARDANDO` ou `SEPARANDO`. Se a criação retornar `[50092]`, o coletor consulta novamente e só prossegue com um único percurso válido. O insert não se repete.

- **F6 e Delete** atuam sobre a linha selecionada. A grade preserva empresa, documento, percurso, item do estágio e carrinho ao recarregar. Confira os identificadores na confirmação.
- **F6** exige o último estágio `SEPARADO` no percurso original aberto. Antes de alterar itens, o coletor relê o estágio, o cadastro, o documento e o percurso. Depois confere se restaram itens `FN` e preserva `QE`. O F6 não cria percurso.
- **F12 do documento** lê o cabeçalho após solicitar o fechamento. O coletor só envia `SEPARADO` ao percurso se o cabeçalho confirmar essa situação. Se o servidor mantiver `SEPARANDO` ou tratar a falta, o coletor respeita o resultado.
- **Falha parcial** exige releitura. O cadastro, o estágio e os itens são gravações separadas. Se o cadastro ficar reservado sem estágio correspondente, a recuperação sinaliza a divergência e bloqueia gravações. Não libere o carrinho automaticamente.

## Antes de confirmar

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

Após **Reabrir Carrinho (F6)**, releia também o percurso. O [serviço de reabertura](../../lib/src/service/carrinho_percurso_estagio_reabrir_service.dart) atualiza diretamente o carrinho e o estágio. A situação exibida na grade não comprova a situação persistida do percurso. Registre as chaves e os estados antes e depois do F6 conforme o [roteiro de homologação](../validacao-windows.md#cancelamento-após-reabertura-pelo-f6).

## Depois da tentativa

O [controlador](../../lib/src/pages/separarado_carrinhos/separarado_carrinhos_controller.dart) tenta recarregar o documento ou a lista ao terminar. Outras sessões acompanham [separacao.carrinho.cancelar.listen](./listen-situacao.md). Não use a ausência de evento como prova de falha.

| Resultado | Como proceder |
| --- | --- |
| Sucesso | Confira o estágio `CANCELADA`, a liberação do carrinho e os totais dos demais carrinhos. |
| `[50092]` | Releia o uso do carrinho, as marcas e suas versões. Solicite nova confirmação com os dados atuais. |
| `[INVALID_PAYLOAD]` | Confira a mutação única, as chaves, as versões e possíveis duplicações de marca. |
| `[NOT_FOUND]` | Verifique a disponibilidade do evento e, se houver marcas, a habilitação da falta na API. |
| Timeout ou queda de conexão | Consulte o estágio original e a auditoria antes de decidir se ainda cabe cancelar. |

Em `Expedicao.Cancelamento`, procure pela empresa, origem `CP`, `CodOrigem` igual ao percurso e `ItemOrigem` igual ao estágio. Cada sucesso gera uma linha, mesmo sem falta. Compare autor, bipagens e marcas. Se o estágio continuar aberto e sem auditoria, atualize os contextos e peça nova confirmação. Encaminhe divergências para análise. **Nunca reenvie automaticamente nem execute exclusões individuais para completar a operação.**

Fontes no servidor `expedicao-server` — `docs/socket/cancelamento-carrinho.md` e `src/sql/expedicao/carrinho.cancelar.validar.sql`. No desktop, consulte o [repositório da mutação](../../lib/src/repository/expedicao_cancelamento/cancelamento_carrinho_separacao_repository.dart).
