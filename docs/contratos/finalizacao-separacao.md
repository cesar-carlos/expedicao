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

### Prova de recuperação por UUID

O desktop conserva as duas decisões antes da releitura. O recibo positivo identifica o arquivo `.confirmado`. Para `Aplicada=false`, o arquivo guarda o canal, a versão e a identidade completa da decisão. Se a conexão cair de novo, o coletor confere essa identidade e repete só as consultas. Se a resposta da resolução se perdeu, consulta o mesmo UUID pelo `.resolver`. Nunca reenvia a gravação original.

Tanto ao receber o recibo imediato de salvar ou cancelar quanto na retomada por UUID, o [serviço](../../lib/src/service/separar_finalizar_service.dart) aplica a mesma sequência para conferir a operação.

1. Consulte a versão de recuperação do estágio.
2. Releia o documento, o percurso, os carrinhos, as leituras e o recibo V26 do documento. Confira o histórico, o cadastro e as auditorias aplicáveis.
3. Consulte novamente a versão. Só conclua se as duas provas coincidirem na mesma sessão e o documento continuar compatível.

Se o ERP cancelar a separação durante essa sequência, mesmo sem entregar o aviso, conserve a pendência. Na retomada, verifique o cancelamento integral pelo caminho de auditoria abaixo. Um estágio de carrinho cancelado individualmente continua verificável enquanto o documento e o percurso não estiverem cancelados.

Na [consulta de edição](../../lib/src/repository/expedicao_separacao_item/edicao_carrinho_separacao_repository.dart), use `separacao.carrinho.edicao` com a sessão atual e `Where` em lista com `CodEmpresa`, `CodSepararEstoque`, `CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso` e `Recuperacao=S`. Exija o eco exato e a mesma `VersaoEdicao` de 64 dígitos hexadecimais maiúsculos antes e depois da releitura. Não misture com a consulta do F6. O servidor verifica os saldos físicos de cada linha, inclusive vínculos explícitos de produtos repetidos, e a correspondência entre faltas, ocorrências e marcas, inclusive após a retirada da última QE. A versão deste modo serve apenas para comparação com outra prova de recuperação. Não a envie ao gravar ou verificar o ciclo do F6. Qualquer erro, inclusive `[50091]`, troca de sessão ou versão instável conserva a pendência. Um aviso de cancelamento do documento durante a última consulta também interrompe a revisão e exige a comprovação do cancelamento pelo ERP. Essa consulta também funciona em estágios encerrados e não concede permissão de edição.

Se o ERP cancelou a separação, o desktop bloqueia o documento. Só arquiva a tentativa identificada depois de comprovar a decisão do UUID, o documento, o percurso e o estágio originais em `CANCELADA`. A auditoria do documento deve ter um único registro de origem `SE`, sem item, com código positivo. Motivo, autor, data e hora precisam ser válidos e coincidir com o cabeçalho.

O [estágio original](../../lib/src/service/recuperacao_operacao_carrinho.dart) precisa ter autores de início e fim com códigos positivos, datas existentes e horários válidos. A ordem exigida é `início do estágio ≤ fim do estágio ≤ cancelamento da separação`. Compare data e hora juntas, com precisão de segundos. O fim pode coincidir com qualquer um dos limites. Um encerramento anterior também é válido quando o ERP cancela o documento mais tarde.

Essa verificação vale inclusive para `Aplicada=false`. Se faltar alguma evidência, mantenha a pendência e o bloqueio. Quando já houver decisão salva, repita apenas as consultas de conferência. Para `Aplicada=true`, confira também a operação original.

- Se o cancelamento local foi aplicado, confira a auditoria CP e duas leituras idênticas dos físicos CA, sem QE no estágio.
- Se o salvamento foi aplicado, exija a prova da reabertura pelo F6 antes do cancelamento integral. O ERP pode preservar SP e FN para a recuperação histórica.

O desktop grava o arquivo `.erp-<UUID>` com a foto, a decisão e o código do cancelamento antes de remover a pendência. A auditoria `CP` do carrinho não substitui essa prova. O cancelamento do documento não indica sucesso local nem libera novas gravações. Evidência incompleta exige revisão.

### Pendência durante F7 ou F8 de outra sessão

As novas confirmações de salvamento e cancelamento incluem a `VersaoEdicao` consultada antes da lista original. A pendência local guarda essa versão. Se o [F7](./separar-conferir-tudo.md) ou o [F8](./reconferir-tudo.md) alterar as leituras durante a queda, o servidor recusa uma tentativa antiga com versão vencida.

Com o UUID impedido (`Aplicada=false`), a [releitura do estágio](../../lib/src/service/recuperacao_operacao_carrinho.dart) admite entradas e saídas de SP e inclusão, correção ou retirada remota de QE. Em estágio aberto, qualquer mudança exige uma nova versão de edição estável. Uma mesma marca deve continuar ligada ao produto e à unidade originais. Duas QEs do mesmo produto e unidade exigem marcas diferentes e linhas distintas em `ItemSolicitadoQE`, estáveis nas duas leituras. Marca ou linha repetida impede a baixa. A revisão não autoriza uma nova gravação com demanda ambígua. Arquivos legados sem UUID não admitem esse ajuste de QE.

Se outra estação encerrou o estágio, confira duas vezes histórico, leituras, cadastro, situação de FN, CA e QE e auditoria CP quando aplicável. No cancelamento, confira também autor, data e hora. Se o servidor confirmou a operação local, a foto original continua obrigatória, salvo prova de novo ciclo pelo F6.

Se um salvamento foi seguido de F6, o desktop consulta `separacao.carrinho.edicao` com as cinco chaves do estágio, `CodUsuario` do salvamento e `VersaoAnterior`. Somente `Reaberto=true` prova o ciclo anterior. A edição atual ainda precisa de vínculo, cronologia, cadastro e leituras válidos. Quando aberta, deve apresentar versão nova e estável. Quando encerrada novamente, exige duas leituras compatíveis. O F6 não comprova um cancelamento.

Antes do envio o estágio deve ser o último uso. Após o encerramento, confira a sequência completa por empresa e carrinho. No mesmo segundo, aceite o próximo uso apenas no mesmo percurso, com item numérico maior e encerramento anterior comprovado. Sobreposição, empate entre percursos ou chave duplicada mantêm o bloqueio. A autoria, os itens e a auditoria continuam vinculados ao estágio original.

Para o último uso CO conferido ou agrupado, releia o estágio exato em `carrinho.percurso.estagio.consulta`. Exija cadastro ativo, `VinculoCOValido=S` e os mesmos indicadores de agrupamento nas duas consultas.

| Último uso posterior | Cadastro aceito |
|---|---|
| SE em separação | EM SEPARACAO |
| SE separado | LIBERADO se a nova separação for CP com físico já armazenado. Nos demais casos, SEPARADO |
| SE cancelado | LIBERADO |
| CO em conferência | EM CONFERENCIA |
| CO conferido | CONFERIDO, sem `CodCarrinhoAgrupador`. Pode receber origens. |
| CO agrupado | LIBERADO, `CarrinhoAgrupador=N` e `CodCarrinhoAgrupador` positivo e diferente do próprio carrinho. |
| CO cancelado | SEPARADO |

Toda reconexão atualiza as grades ativas, mesmo sem aviso ou evento prévio de desconexão. Durante a recuperação, uma tentativa de gravação fica bloqueada. Após a atualização o operador deve revisar os dados e iniciar uma nova ação. Nenhuma mutação é repetida automaticamente.

Os testes de reinício com disco temporário ficam em `test/src/service/recuperacao_operacao_carrinho_test.dart`. Os testes de serviço ficam em `test/src/service/service_socket_contract_test.dart` e o teste da tela em `test/src/pages/separar/finalizar_separacao_test.dart`.
