# Erros

Toda falha que chega no coletor precisa ser identificável pelo prefixo. Sem o prefixo, o abort da trigger e um dump `AppError{ message: ... }` escondem a causa.

Ponto único no servidor: `classifyClientError`. Socket.IO emite `Error` como `string[]`. HTTP coloca o mesmo texto em `message`.

Neste app: `lib/src/app/app_error.dart` (`implements Exception`). Alerta de tela: `AppErrorAlert` estende `AppError`.

## Envelope Socket.IO

```json
{
  "Session": "...",
  "ResponseIn": "...",
  "Error": ["[50014] Carrinho sem itens para conferir. Nao e possivel iniciar a conferencia deste carrinho."],
  "Code": "BUSINESS_RULE_VIOLATION"
}
```

- `Error` é sempre `string[]`, com **uma** linha no formato `[identificador] mensagem`.
- `Code` e `RequestId` são metadados de classificação/correlação; não indicam commit ou rollback. A identificação rápida está no texto de `Error`. Preservá-los é importante para diagnóstico, sem usá-los como prova de ausência de efeitos.

### Recusa identificada

Depois de validar [sessão e pedido](./consulta-socket.md#resposta-de-consulta), o [transporte](../../lib/src/app/app_socket_config.dart) exige uma única mensagem em `Error`, com prefixo e texto. A resposta de erro deve vir sem `Data` e sem `Mutation`. Se `Code` estiver presente, ele precisa corresponder ao prefixo.

| Prefixo | `Code` compatível | Tratamento da gravação individual |
| --- | --- | --- |
| `[50011]` a `[50099]` | `BUSINESS_RULE_VIOLATION` | Preservar a recusa da regra de negócio. |
| `[INVALID_PAYLOAD]`, `[NOT_FOUND]` ou `[UNAUTHORIZED]` | O próprio identificador | Preservar a recusa do pedido. |
| `[SQL-*]` ou `[INTERNAL_ERROR]` | `INTERNAL_ERROR` | Manter a pendência e o diagnóstico técnico. |

Lista vazia, múltiplas mensagens, prefixo ausente, código desconhecido ou campos contraditórios deixam o resultado incerto. A mesma proteção se aplica a qualquer erro de lote. Após o envio, siga a [recuperação da operação](./consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) antes de permitir nova ação. Os [testes de contrato](../../test/src/app/socket_contract_test.dart) cobrem as recusas e os retornos inválidos.

Erro de negócio em mutação individual pode vir depois de um commit, durante a atualização de totais. A barreira atual não cobre genericamente esse caso. Ver [revisão do tratamento após gravação](./erros-pos-gravacao.md), incluindo diferenças entre commit no banco e confirmação recebida pelo app. “Tente novamente” em mensagem de lock não autoriza replay automático.

O prefixo descreve erros recebidos do servidor. Falhas locais de conexão e timeout de `AppSocketConfig.request` podem não ter prefixo: ao expirar 30 s, o app produz “O servidor não respondeu a tempo. Tente novamente.”. Isso não comprova que recebeu `[SQL-CONN]` nem que uma gravação foi desfeita. Ver [repetição de mutações](./consulta-socket.md#repetição-e-resultado-incerto).

`Consulta Where em SQL cru (legado QueryBuilder)` é warn do servidor, não `Error` do Socket. No supervisor Windows pode aparecer vermelho por sair em stderr; a consulta continua. Ver [Where](./where.md).

## Como ler o prefixo

| Prefixo | Significa | O que fazer |
| --- | --- | --- |
| `[50011]`–`[50099]` | `THROW` de regra na base | Mostrar a mensagem. Tabela abaixo |
| `[SQL-CONN]` | Falha de conexão / login / timeout | Conferir SQL Server e API. `isConnectionFailure`. Não relançar a mesma consulta em loop |
| `[SQL-1222]` | Lock além de `SQL_LOCK_TIMEOUT_MS` | `isRetryableLock`. Mostrar “tente de novo”; não tratar como payload inválido |
| `[SQL-547]`, `[SQL-2627]`, … | Erro SQL conhecido, sem nome de tabela | Integridade, duplicata, lock, conversão |
| `[SQL-208]` e outros `[SQL-n]` | Erro SQL sem mapeamento específico | Ver o log do servidor (texto técnico depois do `\|`) |
| `[INVALID_PAYLOAD]` | Envelope Socket inválido | `Where` / `Mutation` / JSON. **Ainda não** cobre `LIKE` de setor ([proteções](./protecoes-servidor.md)) |
| `[UNAUTHORIZED]` | Sem permissão | Login / sessão |
| `[NOT_FOUND]` | Registro ausente | |
| `[INTERNAL_ERROR]` | Falha não classificada | Ver o log |

O cliente **não** recebe nome de objeto, constraint nem `The transaction ended in the trigger`. Isso fica só no log do servidor.

## THROW da conferência

| Prefixo | Quando | Mensagem (resumo) |
| --- | --- | --- |
| `[50011]` | Percurso `SE` vira `SEPARADO` com quantidade pendente | Separacao nao pode ser fechada… |
| `[50012]` | Conferência obrigatória sem item em carrinho `SEPARADO` | Nao e possivel gerar conferencia sem item… |
| `[50013]` | `ItemConferir` origem `SE` apontando para estágio inválido | Item a conferir deve apontar para estagio de separacao… |
| `[50014]` | Insert de estágio `CO` sem `ItemConferir` daquele carrinho | Carrinho sem itens para conferir… |
| `[50016]` | Segunda conferência ativa, ou índice `UX_Conferir_OrigemAtiva` | Ja existe conferencia ativa… |
| `[50090]` | Falta de estoque: insert/update Socket com `QE`, documento/carrinho não aberto, sem estágio SE, setores usuário e linha ambos `> 0` e divergentes, **contexto** da linha com ocorrência ativa (`QuantidadeFalta ≠ 0` ou `QuantidadeRetiradaVenda ≠ 0`), lixeira da `QE` depois do F12 / flag desligada / ocorrência ambígua / autor diverge / `Conferir` já existente / falta já retirada da venda, tipo com armazenagem no caminho da falta, cobertura inválida | Quebra de estoque exige comando de falta / Separação não está aberta… / Carrinho não está em separação. / Setor não autorizado… / **Linha já possui ocorrência.** / Quebra de estoque nao pode ser apagada pelo carrinho. / Ocorrencia ambigua para a marca. / Autor da quebra diverge. / Conferencia ja existente… / Quebra ja retirada da venda. / Tipo de operacao nao homologado… / Cobertura por linha invalida… |
| `[50091]` | Sequência de scans divergente, UUID reutilizado com outro conteúdo, físico+falta > demanda | Sequencia de scans divergente… |
| `[50092]` | Revisão divergente entre contexto e registro/correção; vínculo da QE alterado na correção V15 | Estado alterado; recarregue a linha. |
| `[NOT_FOUND]` | `separacao.falta.*` com flag desligada | Falta de estoque indisponivel. |
| `[INVALID_PAYLOAD]` | Extra/malformado em `separacao.falta.*`, Where SQL, ou sem `SessionId` e sem `Session` | Payload da falta inválido. |

Cancelar carrinho **não** gera `THROW`.

No par `separacao.falta.*` os prefixos chegam no envelope Socket. `[50090]` em `separacao.item.insert` / `update` significa que alguém mandou `QE` no canal legado. Em `separacao.falta.contexto`, `[50090] Linha já possui ocorrência.` é recusa de negócio da linha pedida (`QuantidadeFalta ≠ 0` ou `QuantidadeRetiradaVenda ≠ 0`): o modal **não** trata como concorrência (`[50092]`) e **não** repete o contexto inicial; com suporte à correção tenta `separacao.falta.correcao.contexto` uma vez. Em `separacao.falta.correcao.*`, `[50090]` também cobre migração ausente, vínculo ambíguo, autor/estágio/conferência — **não** transformar todo 50090 em correção. `[NOT_FOUND]` na correção preserva o aviso legado. Em `separacao.item.delete` da linha `QE`, o mesmo prefixo (*Quebra de estoque nao pode ser apagada pelo carrinho.* / *Autor da quebra diverge.* / *Conferencia ja existente…* / *Quebra ja retirada da venda.*) vale **depois** do F12 (estágio `SEPARADO`), com a flag desligada, ocorrência ambígua, autor divergente, `Conferir` já existente ou falta já retirada da venda; com o carrinho ainda `SEPARANDO` a lixeira **não** é erro — cancela a ocorrência e apaga a marca. F12 do documento com ocorrência **ativa** **sem** prefixo e **sem** `Conferir` não é `[50090]`: com V000006 a procedure retorna no cabeçalho `SEPARANDO` (regra 33). Com V000013 (Carpello) o fechamento pode gravar `SEPARADO PARCIAL` / `PENDENCIA ESTOQUE`. [Falta de estoque](../feature/falta-estoque/README.md). Servidor: `docs/expedicao/erros.md`.

Abrir carrinho sem snapshot, com as triggers na `Estacao`:

`[50014] Carrinho sem itens para conferir. Nao e possivel iniciar a conferencia deste carrinho.`

A base `Estacao` **ainda pode não** ter os scripts. Sem as triggers o `[50014]` não existe; a tela volta a ficar vazia.

## SQL interno mapeado (o que a tela mostra)

| Prefixo | Mensagem |
| --- | --- |
| `[SQL-241]` / `[SQL-245]` / `[SQL-8114]` | Data ou hora invalida / Valor incompativel… |
| `[SQL-515]` | Campo obrigatorio ausente. |
| `[SQL-547]` | Registro relacionado impede esta operacao. |
| `[SQL-1205]` | Conflito de gravacao. Tente novamente. |
| `[SQL-1222]` | O registro esta em uso. Tente novamente. |
| `[SQL-2601]` / `[SQL-2627]` | Registro duplicado. (`UX_Conferir_OrigemAtiva` vira `[50016]`) |
| `[SQL-3609]` | A operacao foi recusada pela regra do banco. |
| `[SQL-8134]` | Operacao numerica invalida. |
| `[SQL-8152]` | Texto maior do que o campo permite. |
| `[SQL-8003]` | Muitos itens nesta operacao. Tente novamente. (limite de parâmetros; não confundir com tamanho da página) |
| `[SQL-CONN]` | Falha de conexao com o banco. |

## Fluxo neste coletor

1. O repositório lê o envelope e lança `AppError.fromResponse` / `fromSocket`.
2. O serviço relança `AppError.fromUnknown(e)` — **não** embrulha com `Exception('Erro ao X: $e')`. `fromUnknown` preserva `AppError` e `AppErrorAlert`.
3. `AppError.toString()` guarda a mensagem original. `display` / `userMessage` tiram o prefixo técnico e traduzem falha de rede. O dump `AppError{ message: ... }` não deve voltar.
4. A tela usa `AppError.title` + `AppError.userDetail` (texto claro; o código `[50014]` vai no rodapé como `Código 50014`). `display` devolve só a frase, sem dump técnico.
5. Não engolir o erro com `catch { return null/false }` dentro do `process` do loading — o `[50014]` some da tela.

```dart
} catch (e) {
  completer.completeError(AppError.fromSocket(e));
}

// no serviço
} catch (e) {
  throw AppError.fromUnknown(e);
}
```

`fromUnknown` preserva `AppError` já lançado. Qualquer outro valor passa por `fromSocket` / `socketMessage`.

`socketMessage` aceita:

- `null` → `Falha ao processar a solicitacao.`
- `AppError` → `message`
- `List` → junta as linhas (o `Error` do servidor)
- `Map` com `Error` / `message` / `Message` → recorre
- `toString()`, removendo prefixos Dart `Exception: `, `Error: `, `AppError: `

Prefixos de contrato (`[500…]`, `[SQL-…]`, `[INVALID_…]`, `[INTERNAL_…]`, `[UNAUTHORIZED…]`, `[NOT_FOUND…]`) **não** são removidos. Lista de um único token entre colchetes (ex. dump de Dart) pode ser desembrulhada.

## HTTP

O mesmo texto prefixado vai em `message`. `code` replica o `Code` do Socket.

| `code` | Status |
| --- | --- |
| `INVALID_PAYLOAD` | 400 |
| `UNAUTHORIZED` | 401 |
| `NOT_FOUND` | 404 |
| `BUSINESS_RULE_VIOLATION` (`50016`) | 409 |
| `BUSINESS_RULE_VIOLATION` (demais) | 422 |
| `INTERNAL_ERROR` | 500 |

Validação de query (login, usuários) responde 400 com `message` e `errors[]` — não passa por `classifyClientError`.

HTTP `/expedicao/falta-estoque` é teste interno da API — este desktop **não** chama. Registro de falta: envelope Socket `[50090]` / `[50091]` / `[50092]` / `[NOT_FOUND]`. [Consulta HTTP](./consulta-http.md).

## Cancelamento integral

Em `separacao.carrinho.cancelar`, leia a mensagem que acompanha `[50090]`. Para `Percurso nao esta aberto.`, confira o [vínculo do percurso com a separação](./cancelamento-carrinho.md). A recusa ocorre antes da validação das marcas de falta.

## Regras deste coletor

- Não embrulhar erro de socket. `AppError.display` já é o texto da tela.
- `[SQL-1222]` é lock timeout (`SET LOCK_TIMEOUT`); `[SQL-CONN]` é timeout 30 s / falha de conexão. [Proteções](./protecoes-servidor.md).
- Lista vazia em `conferir.item.consulta` **não** é conferência completa (`every()` em lista vazia no Dart não vale).
- `Carrinho não conferido!` ao salvar (F12) é ausência de `ItemConferencia` (scan). É sintoma, não o `[50014]`.
- Este app **não** deve voltar a chamar `ConferirSeparacaoAdicionarService` enquanto a trigger existir. Quem cria `Conferir` é a trigger, não o coletor.
- Não lançar falta com `separacao.item` / `Situacao = QE`. O servidor recusa insert/update com `[50090]`. Registro: `separacao.falta.contexto` + `separacao.falta.registro`. Correção V15: `separacao.falta.correcao.contexto` + `separacao.falta.correcao`. Excluir a marca com o carrinho aberto: lixeira (`separacao.item.delete`). [Implementação](../feature/falta-estoque/implementacao.md).
