# F12 da conferência

O F12 da tela principal fecha a conferência e o percurso da separação. O F12 dentro do carrinho continua usando o [salvamento do F10](./salvamento-conferencia.md). O fechamento do documento exige servidor com a migração V000025.

Para retomar uma pausa use o servidor atualizado com suporte a `RetomarPausa` no F4 e F12 em todas as instâncias. A migração do recibo sozinha não garante esse suporte.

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

Em `EM PAUSA` ou `PAUSADA`, depois do último F10, confirme **Retomar e finalizar**. O percurso pode estar em qualquer uma das duas pausas, `EM ANDAMENTO` ou `EM CONFERENCIA`. A retomada segue a [autorização da conferência](../conferencia/README.md). O servidor retoma e finaliza na mesma transação, sem abrir outro carrinho. Acrescente `"RetomarPausa": true` apenas nessa confirmação. Fora de pausa envie o exemplo acima. A resposta e o aviso sempre omitem esse campo.

Documento, percurso SE e recibo são gravados na mesma transação. A resposta devolve os cinco códigos e o UUID com `Situacao` igual a `CONFERIDO`. Repetir o mesmo comando e UUID no servidor retorna o recibo original. O desktop não reenvia automaticamente e não usa `conferir.update` nem `carrinho.percurso.update` para fechar.

Somente o primeiro commit emite `conferencia.finalizar.listen`. A origem também trata avisos tardios depois de timeout. As outras sessões do documento releem as grades e modais. Na origem, o coletor valida sessão, chaves, operador, UUID e situação do recibo, relê os dois estados e atualiza as telas. Só então oferece fechar o formulário.

## Perda de resposta e reconexão

A consulta `conferencia.finalizar.recibo` recebe `Where` com exatamente duas entradas `key` e `value` para `CodEmpresa` e `CodConferir`. A resposta vem em `Data`. O coletor conserva o comando em memória e repete apenas consultas.

- Se o documento estiver pausado com percurso compatível e sem recibo, revise e confirme novamente para retomar e finalizar. A reconexão por si só mantém a pausa.
- Ambos em `EM CONFERENCIA` ou `EM ANDAMENTO` e sem recibo permitem revisar a operação antes de uma nova confirmação.
- Ambos em `CONFERIDO` exigem um recibo correspondente na recuperação da operação. Com resposta já confirmada, o UUID e o usuário devem ser os originais. Sem resposta, outra sessão pode ter fechado o documento. Nesse caso a tela reflete o fechamento sem atribuir o sucesso ao operador local.
- Depois do fechamento, o percurso pode avançar para embalagem, entrega ou finalização. A releitura aceita essas etapas com a conferência em `CONFERIDO`, conforme o contrato do servidor.
- Estado parcial, percurso trocado, recibo incompatível ou falha de leitura mantêm o bloqueio. Confira empresa, documento, separação e percurso no servidor.
- Ao reiniciar, o aplicativo perde a confirmação em memória e verifica novamente o vínculo e os estados do documento e do percurso. Fechamentos históricos anteriores à V000025 podem não possuir recibo.

[Testes do serviço](../../test/src/service/salvamento_conferencia_test.dart) · [Diálogo, tecla Esc e avisos remotos](../../test/src/pages/conferir/finalizar_conferencia_test.dart)
