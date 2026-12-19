# Bipagem individual e recuperação do F9

O desktop exige o servidor com **V000051** e os canais abaixo. Atualize todas as instâncias da API antes de distribuir o coletor. O aplicativo não usa a inclusão genérica como alternativa.

## Uma confirmação por operação

Cada bipagem envia `separacao.item.bipar` com a sessão Socket.IO atual em `Session`, um `ResponseIn` exclusivo e uma lista `Mutation` de um objeto. O exemplo mostra apenas esse objeto.

```json
{
  "CodEmpresa": 1,
  "CodSepararEstoque": 31,
  "CodCarrinhoPercurso": 51,
  "CodCarrinho": 61,
  "ItemCarrinhoPercurso": "00001",
  "CodUsuario": 3,
  "Operacao": "568a2aab-298d-4abc-8346-554035053ce2",
  "CodProduto": 5,
  "CodUnidadeMedida": "UN",
  "Quantidade": "0.0001"
}
```

O coletor valida a [conversão de unidade](conversao-unidade.md), o setor e o saldo. O servidor decide a gravação sob trava. O recibo devolve os dez campos com o `Item` gerado. O coletor confere o recibo e relê o item no documento, validando estágio, separador, produto, unidade, situação SP e quantidade exata. Uma leitura posterior, mesmo do mesmo produto, é outra operação.

O [F9](../feature/falta-estoque/implementacao.md) continua usando o registro e a correção próprios. A correção substitui o total da ocorrência. A exclusão da marca usa a lixeira com versão e permanece fora destes três comandos.

## Se a conexão cair

Antes de emitir, o coletor salva o comando original e o UUID v4 no diretório de pendências do Windows, em `%LOCALAPPDATA%\Data7\Expedicao\pendencias`. O arquivo `.leitura` pertence ao servidor, empresa, separação e operador. Pode conter a sessão original e o motivo da falta. Preserve o perfil do operador e não copie nem exclua esse arquivo para desbloquear a tela.

Após perda da resposta, volte à mesma separação com o mesmo operador. Na reconexão ou ao reabrir o aplicativo, o coletor consulta o resultado passando o comando original em `Mutation` com a sessão atual no envelope.

| Canal | Resposta única em `Mutation` |
| --- | --- |
| `separacao.item.bipar.resolver` | Dez campos originais, `Aplicada` e `Item` gerado ou nulo |
| `separacao.falta.registro.resolver` | Empresa, separação, item solicitado, operação e `Aplicada` |
| `separacao.falta.correcao.resolver` | Mesmas cinco chaves da resolução do registro |

- **Aplicada = true** confirma a operação original. Confira a situação atual do carrinho antes de continuar, pois outra estação pode ter alterado o conteúdo depois.
- **Aplicada = false** impede a execução tardia do UUID. Se ainda for necessário lançar o item, confirme uma nova operação após conferir o saldo.
- **Resultado incerto** mantém a pendência e bloqueia novas gravações. A falha de uma releitura não autoriza repetir a bipagem.

A resolução não lança itens, não altera o total da falta e não substitui a consulta da reserva do ERP. O coletor exige outra rodada de leitura e validação após a decisão. O primeiro comando após a recuperação informa o resultado e pede conferência, sem enviar a ação antiga. A proteção por UUID identifica uma tentativa. Ela não distingue duas bipagens novas intencionais de duas confirmações manuais por engano.

A deduplicação dos avisos remotos é independente da confirmação local. Consulte [avisos de situação e F9](listen-situacao.md).
