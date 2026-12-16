# F12 do documento de separação

Exige a V000026 e a versão do servidor que grava o recibo também no fechamento automático. Atualize o servidor e aplique a migração antes dos coletores. Os repositórios bloqueiam insert e update diretos das três situações finais no documento e no percurso SE antes do envio. O servidor também recusa o fechamento antigo pelo CRUD. O [F12 no carrinho](./salvamento-carrinho.md) continua em `separacao.carrinho.salvar`.

## Confirmação

Confira o número da separação e o percurso. O F12 mostra os registros de separação e as faltas de estoque de todos os carrinhos do documento. Cada registro ativo conta uma vez, independentemente da quantidade. Leituras e estágios cancelados ficam fora do resumo. Após a finalização, os carrinhos não poderão ser alterados na separação.

Na tela de separação, o botão e o teclado compartilham uma trava desde a primeira consulta até o fim da atualização. Esc desiste no modal. O documento deve estar `SEPARANDO` com um percurso SE em `EM SEPARACAO`. O desktop confere as páginas de produtos, as quantidades físicas e faltas, os estágios e as leituras. As quantidades usam quatro casas decimais. A soma física e a de QE são comparadas separadamente por produto e unidade. Depois da confirmação, valida novamente empresa, documento, origem, percurso, carrinhos e sessão. O servidor refaz as verificações dentro da transação.

Um único pedido Socket.IO `separacao.finalizar`, prefixado pelo ID da conexão, leva `Session = socket.id`, `ResponseIn` exclusivo e uma lista `Mutation` com um objeto.

```json
[{"CodEmpresa":1,"CodSepararEstoque":2,"CodCarrinhoPercurso":9,"CodUsuario":3,"Operacao":"02e0fb08-69b7-4886-a08a-4ff5f52edac3"}]
```

Os códigos são inteiros positivos. Cada confirmação gera um UUID v4. O servidor grava o recibo na transação de fechamento e responde em `Mutation` com os mesmos campos e `Situacao`. A repetição idêntica do comando no servidor recupera o recibo sem emitir outro aviso. O desktop nunca repete a mutação automaticamente.

| Situação confirmada | Resultado |
| --- | --- |
| `SEPARADO` | Cobertura física integral |
| `SEPARADO PARCIAL` | O destino recebe somente o físico, a QE permanece registrada |
| `PENDENCIA ESTOQUE` | Falta total, sem destino vazio |

O servidor gera conferência OB ou armazenagem CP conforme a operação. Após o commit, o coletor relê o documento, o percurso, as leituras, os estágios e as grades. Não envia `separar.update` nem `carrinho.percurso.update` para concluir. O início e o F5 preservam seus contratos.

## Fechamento ao salvar ou cancelar

O operador confirma apenas o [salvamento](./salvamento-carrinho.md) ou o [cancelamento](./cancelamento-carrinho.md). Quando o último estágio aberto termina e a demanda fica coberta, o servidor valida a conclusão na transação do carrinho e grava o recibo com o operador e um UUID v4 próprio. Após o commit, emite o aviso do carrinho e `separacao.finalizar.listen`. O coletor não envia um F12 complementar.

O desktop relê a separação, o percurso SE original e `separacao.finalizar.recibo`. Com a separação aberta, a consulta deve retornar uma lista vazia. Com a separação fechada, exige exatamente um recibo válido da empresa, documento, percurso e situação observados. Também valida estágios e leituras. Um F12 concorrente pode ter concluído o documento. A autoria do salvamento ou cancelamento depende da verificação independente do estágio e dos itens originais.

Antes de salvar ou cancelar, o desktop grava a confirmação local descrita abaixo. A recuperação exige o estágio encerrado se já recebeu confirmação do carrinho ou constatou o fechamento do documento. Na CP com físico, a armazenagem libera o cadastro e conserva o estágio salvo em `SEPARADO`. A tela que acompanhava um percurso aberto conserva sua chave até verificar o recibo mesmo quando a faixa muda antes do aviso ou ocorre uma reconexão.

## Avisos e recuperação

`separacao.finalizar.listen` usa o mesmo recibo após o commit. A tela filtra empresa e documento, trata avisos de outras sessões e avisos locais tardios e recarrega os dados. A resposta normal atualiza a origem uma vez. Um aviso antigo do F5 não pode reabrir a faixa.

Em queda de conexão ou resposta incerta, a recuperação consulta `separacao.finalizar.recibo` com a sessão atual, novo `ResponseIn` e o seguinte `Where`.

```json
[{"key":"CodEmpresa","value":1},{"key":"CodSepararEstoque","value":2}]
```

- Com documento e percurso abertos, espera `Data: []`. O operador deve revisar a tela antes de outra ação.
- Com o documento fechado, a recuperação de um envio incerto exige um único recibo compatível. Só o UUID e o autor originais confirmam sucesso local. Se outro operador finalizou, a tela reflete a situação real.
- OB total ou parcial admite avanço do percurso para conferência, pausa, embalagem, entrega e finalização. CP e pendência de estoque exigem a situação do recibo.
- Recibo ausente ou divergente na reconciliação de fechamento, percurso ambíguo ou recarga incompleta mantêm o bloqueio. Não há gravação de reparo.
- A verificação do F12 manual do documento fica em memória. Após reiniciar, a tela confere a situação e o percurso sem atribuir autoria. Documentos já encerrados antes da atualização podem não ter recibo. A consulta de um histórico não cria um recibo retroativo.

## Retomada de salvar e cancelar após reinício

Antes de enviar a mutação, o desktop grava a [pendência](../../lib/src/service/pendencia_carrinho.dart) em `%LOCALAPPDATA%/Data7/Expedicao/pendencias`, por servidor, empresa, documento e operador. Na V000029, cada confirmação recebe uma `Operacao` UUID v4, persistida no arquivo de formato 2 e enviada ao servidor. O fechamento automático do documento tem UUID próprio. Arquivos legados de formato 1 continuam usando a conferência anterior, sem converter o identificador local em UUID de servidor. A gravação usa arquivo temporário, descarga em disco e renomeação sob trava. Se não puder registrar os dados, a operação não é enviada. Não são guardados sessão, senha nem comando de reenvio.

O recibo do carrinho marca a pendência como confirmada antes de reler o documento. Uma recusa definitiva ou uma releitura válida libera o registro. Se faltar a resposta ou a consulta falhar, o aplicativo conserva os dados. Ao reabrir a mesma separação no mesmo perfil do Windows, a recuperação consulta o documento, o percurso, o recibo V26, o histórico, o cadastro e os itens originais. No cancelamento confere também a auditoria CP. Uma ação já confirmada exige o encerramento correspondente ou a prova de que o F6 reabriu aquela edição salva. Sem confirmação, o estágio aberto intacto permite revisão pelo operador. Mesmo com resposta positiva, a pendência só é removida após conferir esses mesmos dados na sessão atual. Recibo obrigatório ausente ou divergência mantêm o bloqueio para conferência.

Se a tentativa de salvar ou cancelar ficou sem confirmação, a [resolução da V000029](./separar-conferir-tudo.md#resolução-de-uma-tentativa-na-v000029) ocorre antes da verificação do estado gravado. `Aplicada=true` exige a confirmação correspondente ou a prova do F6 para o salvamento anterior. `Aplicada=false` permite reconhecer um encerramento feito em outra sessão, mesmo com o mesmo `CodUsuario`. O desktop verifica duas vezes o estado encerrado, o último uso, os itens, o cadastro e a auditoria aplicável. Esse resultado não atribui o encerramento à tentativa local.

### Pendência durante F7 ou F8 de outra sessão

As novas confirmações de salvamento e cancelamento incluem a `VersaoEdicao` consultada antes da lista original. A pendência local guarda essa versão. Se o [F7](./separar-conferir-tudo.md) ou o [F8](./reconferir-tudo.md) alterar as leituras durante a queda, o servidor recusa uma tentativa antiga com versão vencida.

Para uma tentativa **sem resposta** e sem fechamento, o desktop pode encerrar a pendência para revisão se o estágio original continuar aberto e íntegro. A versão atual deve diferir da original e permanecer estável antes e depois da releitura. Só se admitem entradas e saídas de SP. A falta de uma QE, um item alterado na mesma chave, uma auditoria inesperada ou uma versão instável mantêm o bloqueio. O coletor nunca reenvia a operação nem atribui sucesso a essa tentativa. Pendências antigas sem versão continuam exigindo a lista original. Se outro operador encerrou o estágio após o lote, o desktop pode liberar uma tentativa versionada sem confirmação após duas leituras compatíveis do histórico, dos itens, do cadastro e da auditoria CP. Confere a autoria do encerramento, a data e a hora da auditoria no cancelamento e o estado de FN, CA e QE. Esse encerramento não confirma a tentativa local.

Se um salvamento foi seguido de F6, o desktop consulta `separacao.carrinho.edicao` com as cinco chaves do estágio, `CodUsuario` do salvamento e `VersaoAnterior`. Somente `Reaberto=true` prova o ciclo anterior. A edição atual ainda precisa de vínculo, cronologia, cadastro e leituras válidos. Quando aberta, deve apresentar versão nova e estável. Quando encerrada novamente, exige duas leituras compatíveis. O F6 não comprova um cancelamento.

Antes do envio o estágio deve ser o último uso. Na releitura, o carrinho pode ter sido reutilizado depois do encerramento comprovado do estágio original. O coletor confere o histórico completo por empresa e carrinho, exige horários distintos e posteriores ao encerramento para os novos usos e valida o cadastro pelo estágio mais recente. Um novo uso no mesmo segundo do encerramento, uma sobreposição ou uma chave duplicada mantém o bloqueio. A autoria, os itens e a auditoria continuam vinculados ao estágio original.

| Último uso posterior | Cadastro aceito |
|---|---|
| SE em separação | EM SEPARACAO |
| SE separado | LIBERADO se a nova separação for CP com físico já armazenado. Nos demais casos, SEPARADO |
| SE cancelado | LIBERADO |
| CO em conferência | EM CONFERENCIA |
| CO conferido | CONFERIDO |
| CO cancelado | SEPARADO |

Toda reconexão atualiza as grades ativas, mesmo sem aviso ou evento prévio de desconexão. Durante a recuperação, uma tentativa de gravação fica bloqueada. Após a atualização o operador deve revisar os dados e iniciar uma nova ação. Nenhuma mutação é repetida automaticamente.

Os testes de reinício com disco temporário ficam em `test/src/service/recuperacao_operacao_carrinho_test.dart`. Os testes de serviço ficam em `test/src/service/service_socket_contract_test.dart` e o teste da tela em `test/src/pages/separar/finalizar_separacao_test.dart`.
