# F12 da conferência

O F12 da tela principal fecha a conferência e o percurso da separação. O F12 dentro do carrinho continua usando o [salvamento do F10](./salvamento-conferencia.md). O recibo do F12 existe desde a V000025. Este desktop exige todas as instâncias da API atualizadas e a migração V000054 para resolver os comandos e distinguir pausas sucessivas.

## Identificação da pausa

Em `EM PAUSA` ou `PAUSADA`, consulte `conferencia.pausa.consulta` antes de mostrar o diálogo do F4 ou F12. Use `Session` atual, `ResponseIn` exclusivo e `Where` em lista com `CodEmpresa` e `CodConferir`. A única linha em `Data` deve repetir os dois inteiros, a `Situacao` lida e uma `VersaoPausa` com 64 caracteres hexadecimais maiúsculos. O servidor registra as mudanças de situação feitas pelo ERP. Uma nova pausa após retomada tem outra versão, mesmo que o texto seja idêntico. Preserve a versão consultada antes da confirmação. Se ela mudou, releia o documento e peça nova confirmação.

## Antes da confirmação

Confira o número da conferência, o percurso e a separação de origem. O F12 mostra o total de itens conferidos no documento. Cada linha conta uma vez, mesmo que tenha várias unidades ou leituras. Após a finalização, os carrinhos não poderão ser alterados na conferência.

O botão e o teclado compartilham o bloqueio desde a primeira consulta. O coletor verifica empresa, documento, percurso, sessão, itens conferidos e carrinhos em aberto. Esc ou Não encerra a ação sem gravar nem perguntar se o operador quer fechar o formulário.

Após a confirmação, o coletor relê o documento, o percurso único da origem SE e todas as páginas dos itens. Confere cadastro, histórico, estágios ativos em CONFERIDO ou AGRUPADO, leituras FN e vínculos. Os cancelamentos CO precisam de auditoria CP. O servidor repete as validações de negócio sob trava, inclusive as quantidades por carrinho, produto e unidade.

Depois do sucesso, **Conferência finalizada** pergunta se o operador deseja fechar o formulário. Essa [segunda confirmação](./modais.md#fechar-modal) é independente da primeira. **Sim** encerra o aplicativo. **Não** mantém a conferência na tela para consulta. O documento continua finalizado em ambos os casos.

## Comando e recibo

Enviar `conferencia.finalizar` com `Session` igual a `socket.id`, `ResponseIn` exclusivo e uma única linha em `Mutation`. Os cinco códigos são inteiros positivos. Gerar um UUID v4 por confirmação.

```json
[{
  "CodEmpresa": 1,
  "CodConferir": 10,
  "CodSepararEstoque": 2,
  "CodCarrinhoPercurso": 9,
  "CodUsuario": 3,
  "Operacao": "02e0fb08-69b7-4886-a08a-4ff5f52edac3"
}]
```

Em `EM PAUSA` ou `PAUSADA`, depois do último F10, confirme **Retomar e finalizar**. O percurso pode estar em qualquer uma das duas pausas, `EM ANDAMENTO` ou `EM CONFERENCIA`. A retomada segue a [autorização da conferência](../conferencia/README.md). O servidor retoma e finaliza na mesma transação, sem abrir outro carrinho. Acrescente `"RetomarPausa": true` e `VersaoPausa` apenas nessa confirmação. Fora de pausa envie o exemplo acima. A resposta e o aviso sempre omitem esses dois campos.

Documento, percurso SE e recibo são gravados na mesma transação. A resposta devolve os cinco códigos e o UUID com `Situacao` igual a `CONFERIDO`. Repetir o mesmo comando e UUID no servidor retorna o recibo original. O desktop não reenvia automaticamente e não usa `conferir.update` nem `carrinho.percurso.update` para fechar.

Somente o primeiro commit emite `conferencia.finalizar.listen`. A origem também trata avisos tardios depois de timeout. As outras sessões do documento releem as grades e modais. Na origem, o coletor valida sessão, chaves, operador, UUID e situação do recibo, relê os dois estados e atualiza as telas. Só então oferece fechar o formulário.

## Recuperação do F4 e do F12

Antes do envio, o desktop grava a linha completa do comando, com UUID v4 novo, em `%LOCALAPPDATA%/Data7/Expedicao/pendencias` no arquivo `*.retomada-co` do servidor, empresa, conferência e operador. A trava entre janelas protege a tentativa. A soma SHA-256 detecta corrupção acidental. O arquivo acompanha a releitura após o recibo. Antes do envio, o coletor também grava o comando original em `.reserva`. As duas gravações precisam ter sucesso.

Se o arquivo principal desaparecer, a reserva íntegra permite restaurá-lo. Durante a recuperação, o coletor mantém o comando também em memória. Cada cópia guarda o comando e, assim que disponível, a decisão. Se uma gravação for interrompida entre as duas substituições ou se a reserva for de uma versão anterior, apenas uma cópia pode conter a decisão. O coletor preserva essa decisão quando os comandos são idênticos e íntegros e recompõe a outra cópia. Comandos diferentes, decisões incompatíveis ou corrupção bloqueiam a operação. Perda do arquivo durante a leitura das grades ou no clique de ciência exige nova resolução e conferência. A conclusão normal após releitura ou a ciência explícita da recuperação grava em `.baixa` o SHA-256 do comando local com servidor e UUID antes de remover as cópias. Outra janela só reconhece a baixa correspondente e precisa atualizar as grades. A perda simultânea das duas cópias e da memória impede a recuperação local. Consulte a supervisão antes de agir.

Após falha, reconexão ou reinício, **antes de recarregar e validar as grades**, o coletor usa a sessão atual e envia a linha original, sem reconstruí-la, somente para `conferencia.carrinho.abrir.resolver` ou `conferencia.finalizar.resolver`. O servidor decide sob trava. O resultado em `Mutation` contém uma linha.

- `Aplicada: true` acompanha o recibo original. O F4 confirma o estágio, carrinho, autor e percurso exatos, mesmo que o trabalho tenha avançado. O F12 confere também o recibo do documento.
- `Aplicada: false` acompanha somente `Operacao`. O servidor impede que um comando atrasado grave com esse UUID. Uma nova ação exige confirmação e UUID novos.

O desktop grava a decisão no arquivo principal e na reserva antes de ler as grades. Um erro de grade preserva a pendência. Até o clique em **Li e conferi**, cada reconexão, mesmo com o mesmo `socket.id`, exige nova resolução do UUID e comparação com a decisão preservada. O aviso anterior não pode ser confirmado. Uma resposta divergente mantém o bloqueio e não substitui a decisão. Após a validação, o coletor apresenta um novo aviso. O servidor pode ter avançado após a operação. Aguarde a validação do documento e do percurso, do estágio do F4 ou do recibo do F12.

Após a validação, uma faixa apresenta o resultado da tentativa local. Somente **Li e conferi** retira a pendência recuperada. A ação confere a identidade e o conteúdo do arquivo sob trava. Fechar a janela, receber um aviso tardio ou consultar o histórico não equivale a confirmar a leitura. Uma operação normal com recibo e releitura concluídos sem interrupção continua dispensando essa faixa.

### Histórico supervisionado em outra estação

O botão **Operações F4/F12** usa `conferencia.operacoes.detalhes.consulta`, com `Session` atual, `ResponseIn` exclusivo e `Where` em lista de pares `key` e `value` para `CodEmpresa`, `CodConferir` e `CodUsuario` do supervisor. O cadastro deve estar ativo, ser único na empresa e ter `EditaCarrinhoOutroUsuario` e `SalvaCarrinhoOutroUsuario` iguais a `S`. A API revalida a autorização na consulta.

A resposta `Data` traz até 50 registros da V000054 em ordem decrescente de data e UUID. Cada linha contém `CodEmpresa`, `CodConferir`, `CodUsuario` do autor, `Operacao`, `Acao` (F4 ou F12), `Aplicada` booleana, `ItemCarrinhoPercurso` (cinco dígitos no F4 aplicado e nulo nos demais casos) e `RegistradoEm` em UTC com milissegundos. O horário mostrado é local. A V000055 acrescenta `CodCarrinhoPercurso` e `CodCarrinho`, inteiros positivos quando disponíveis. F12 sempre traz carrinho nulo. No F4 antigo ambos podem ser nulos. No F12 antigo o percurso só aparece se comprovado pelo recibo. Novas decisões incluem o percurso mesmo quando negativas. O servidor mantém a consulta anterior de oito campos para versões antigas.

O botão **Atualizar** repete apenas a consulta. Desconexão, erro ou troca de sessão descartam a lista anterior. A nova sessão consulta automaticamente enquanto o diálogo estiver aberto. O coletor valida o contexto antes e depois do pedido e a API reavalia o supervisor a cada consulta.

A consulta não grava decisões, não resolve UUID e não altera o arquivo da estação original. Um retorno vazio ou a ausência de um UUID não comprova que a operação deixou de ser aplicada. A lista não inclui comandos sem decisão registrada nem substitui o recibo de fechamento.

### Recibo do documento

A consulta `conferencia.finalizar.recibo` recebe `Where` com exatamente duas entradas `key` e `value` para `CodEmpresa` e `CodConferir`. A resposta vem em `Data`. A resolução identifica a tentativa local e a consulta confirma quem fechou o documento.

- Se o documento estiver pausado com percurso compatível e sem recibo, revise e confirme novamente para retomar e finalizar. A reconexão por si só mantém a pausa.
- Ambos em `EM CONFERENCIA` ou `EM ANDAMENTO` e sem recibo permitem revisar a operação antes de uma nova confirmação.
- Ambos em `CONFERIDO` exigem um recibo correspondente na recuperação da operação. Com resposta já confirmada, o UUID e o usuário devem ser os originais. Sem resposta, outra sessão pode ter fechado o documento. Nesse caso a tela reflete o fechamento sem atribuir o sucesso ao operador local.
- Depois do fechamento, o percurso pode avançar para embalagem, entrega ou finalização. A releitura aceita essas etapas com a conferência em `CONFERIDO`, conforme o contrato do servidor.
- Estado parcial, percurso trocado, recibo incompatível ou falha de leitura mantêm o bloqueio. Confira empresa, documento, separação e percurso no servidor.
- Ao reiniciar, reabra a conferência com o mesmo operador, perfil Windows e endereço da API. O arquivo local não acompanha a troca de estação. Fechamentos históricos anteriores à V000025 podem não possuir recibo.

[Testes do serviço](../../test/src/service/salvamento_conferencia_test.dart) · [Diálogo, tecla Esc e avisos remotos](../../test/src/pages/conferir/finalizar_conferencia_test.dart)
