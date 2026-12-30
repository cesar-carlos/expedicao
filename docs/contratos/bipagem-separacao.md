# Bipagem individual e recuperação do F9

O desktop exige a **V000051** e a API atualizada em todas as instâncias, com cobertura e resolução disponíveis mesmo quando novos lançamentos F9 estão desligados. A versão da base, sozinha, não comprova o suporte a esses canais. Atualize todas as instâncias da API antes de distribuir o coletor. O aplicativo não usa a inclusão genérica como alternativa.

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

Antes de encerrar a pendência, o coletor consulta `separar.item.consulta` por empresa, separação e produto. Exige uma única linha do pedido, com o item e a unidade originais. A grade recebe o físico e a falta dessa consulta, incluindo o que outras estações já gravaram. Saldo incompatível, troca de sessão ou alteração da linha durante a consulta exigem revisão. O coletor não soma a bipagem ao saldo local.

O aviso remoto `separacao.item.insert.listen` só acrescenta leituras SP da empresa, separação, carrinho, percurso e estágio exibidos. A ausência de estágio impede a inclusão mesmo quando a etiqueta coincide.

## Cobertura antes de liberar a próxima ação

O [validador de cobertura](../../lib/src/service/cobertura_leitura.dart) lê a linha em `separar.item.consulta` por empresa e separação, usando o produto inequívoco na SP ou o item solicitado no F9. Depois consulta `separacao.falta.cobertura` com cinco filtros em `Where` — `CodEmpresa`, `CodSepararEstoque`, `Item`, `CodUsuario` e `CodSetorEstoqueUsuario`. A SP usa o setor do processo atual. O F9 conserva o setor original. Setor nulo é enviado como zero.

O servidor confronta a ocorrência com a marca QE, a autoria, o estágio e o percurso. O coletor exige uma linha em `Data` com a mesma empresa, separação, item, produto, unidade e `Falta` igual a `QuantidadeFaltaEstoque` em texto com quatro casas. Consulta a linha novamente e compara demanda, físico e falta. A soma do físico e da falta não pode ultrapassar a demanda.

- Na SP confirmada, valide também a leitura, atualize as grades do carrinho e do pedido e confira o saldo exibido antes de remover a pendência.
- No registro e na correção pelo F9, o aplicativo relê as telas abertas durante a confirmação, antes de fechar o diálogo. Se a grade não estiver disponível, a sessão mudar ou os valores divergirem, a decisão fica pendente de revisão.
- Na recuperação, as telas são relidas e validadas antes da conferência de cobertura. Uma operação posterior legítima pode ter alterado o total. Por exemplo, o UUID confirma o registro de 3 UN, mas a cobertura e a grade já mostram 2 UN após uma correção. Preserve a decisão histórica e use o saldo atual.

A lixeira individual não usa o resolvedor do F9. Consulte a [prova da exclusão](excluir-cancelar-item.md#comprovação-da-exclusão-de-qe) e confira a grade antes de liberar a próxima ação.

## Limites da bipagem

Os códigos inteiros devem estar entre 1 e 2147483647. A unidade deve ter de um a seis caracteres, sem espaços nas pontas nem controles U+0000 a U+001F. Um novo comando inválido é recusado antes de salvar ou transmitir.

Se o coletor anterior já tiver salvo uma bipagem nesses limites inválidos, os dois canais V51 recusariam os mesmos dados antes de processar o UUID. Após reler e validar as grades, o desktop preserva o arquivo original com o sufixo `.<UUID>.invalida` e avisa o operador na próxima ação. Confira o físico e o saldo antes de continuar. Se a identidade divergir, o arquivo estiver malformado ou o destino já existir, a pendência continua bloqueada. Esse tratamento não se aplica às faltas do F9.

O [F9](../feature/falta-estoque/implementacao.md) continua usando o registro e a correção próprios. A correção substitui o total da ocorrência. A exclusão da marca usa a lixeira com versão e permanece fora destes três comandos.

## Se a conexão cair

Antes de emitir, o coletor salva o comando original e o UUID v4 no diretório de pendências do Windows, em `%LOCALAPPDATA%\Data7\Expedicao\pendencias`. O arquivo `.leitura` pertence ao servidor, empresa, separação e operador. Pode conter a sessão original e o motivo da falta. Preserve o perfil do operador e não copie nem exclua esse arquivo para desbloquear a tela.

Volte à mesma separação com o mesmo operador na estação original. O [controle de pendência](../../lib/src/service/pendencia_leitura.dart) distingue dois casos.

1. **Sem decisão persistida**, inclusive em arquivos antigos, o coletor envia apenas ao canal `.resolver` o comando original em `Mutation`. Usa a sessão atual no envelope e mantém o `SessionId` original do F9. A resolução pode selar uma tentativa ausente.
2. **Com decisão persistida**, o coletor valida o resumo SHA-256 do comando e da decisão, confere a identidade e repete apenas as consultas de verificação. Mesmo após nova queda ou reinício, não chama o resolvedor novamente. Se a decisão estiver danificada, preserve o arquivo e solicite revisão.

A gravação local substitui o arquivo sob trava, após escrever e descarregar um temporário. Tanto o recibo validado quanto a decisão do resolvedor são persistidos antes da baixa. Se a estação cair antes da substituição, o comando original ainda permite resolver o UUID. Nenhuma dessas etapas repete a mutação comercial.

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
