# Build e validação do desktop Windows

## Preparar o ambiente

Para o [F12 do carrinho](./contratos/salvamento-carrinho.md), teste com um servidor que já inclua a implementação posterior à 1.1.40. Em duas sessões, dispute F12 com F12, cancelamento e alteração de quantidade. Simule perda de resposta após commit e erro na trigger. Confira as quantidades físicas, a preservação da QE, a ausência de gravações parciais e a atualização nas duas sessões.

Use o Flutter com suporte a Windows e um Dart compatível com o [pubspec.yaml](../pubspec.yaml). Na raiz do projeto, registre a revisão e as versões usadas. Para o desktop `1.2.11+21`, confira `APP_VERSION=1.2.11` no `.env` antes de compilar.

```powershell
git status --short --branch
git rev-parse --short HEAD
flutter --version
flutter pub get --enforce-lockfile
flutter test --no-pub --reporter expanded
```

## Gerar a versão Windows com F9

```powershell
flutter build windows --release --no-pub
```

Execute `build\windows\x64\runner\Release\app_expedicao.exe`. Para testar em outra máquina, copie a pasta **Release inteira**, incluindo as DLLs e a pasta `data`. Identifique a cópia com versão e commit antes de gerar outra build na mesma pasta.

Na versão distribuída, verifique se o botão **Registrar falta** e a tecla F9 abrem o modal no carrinho em edição. Em consulta ou com separação encerrada, a ação deve ficar bloqueada.

## Roteiro manual em homologação

Use documentos de teste independentes para os cenários que fecham carrinhos ou cancelam ocorrências. Confirme a [compatibilidade da base](./feature/falta-estoque/README.md) com a equipe da API. Registre a situação antes e depois de cada operação.

| Cenário | Como testar | Resultado esperado |
| --- | --- | --- |
| Produto repetido | Use duas linhas do mesmo produto com o mesmo código de barras. Deixe a primeira completa e a segunda com saldo. Leia uma unidade. | O leitor aceita a linha elegível e a grade reflete a distribuição devolvida pela API. Uma falta na primeira linha não reduz o saldo da segunda. |
| Quantidade no leitor | Na separação e na conferência, deixe o campo em 1 e leia `2*12345` para um produto de teste com código 12345 e fator 1. Depois leia o código sem prefixo. | A primeira leitura usa 2 e a segunda usa o campo Quantidade. Confira também o [fator de conversão](./contratos/conversao-unidade.md). |
| F7 com linhas repetidas | Prepare duas linhas de 5 UN do mesmo produto com uma única falta de 2 UN e sem físico. Execute Separar tudo. | A quantidade física total passa a 8 UN e a marca de 2 UN permanece. |
| Troca rápida de código | Valide um item, informe o motivo e selecione outro código antes do retorno da primeira consulta. | Confira se produto e saldo pertencem ao segundo item. A observação anterior deve desaparecer. |
| Precisão e motivo | Reabra uma falta de 2,1234 com observação anterior. Edite apenas o motivo e confirme sem alterar a quantidade. Reabra a linha. | O total mantém a quarta casa. Nenhuma correção é enviada. A observação original reaparece se a API retornar o motivo. |
| Ocorrência em grade desatualizada | Com a grade ainda indicando zero, consulte pelo F9 uma linha que já recebeu uma falta em outra sessão. Confira os eventos Socket. | Ao receber `[50090] Linha já possui ocorrência.`, o F9 consulta `separacao.falta.correcao.contexto` uma vez, sem repetir o contexto inicial nem enviar registro. |
| Revisão alterada | Abra a correção em duas sessões do mesmo autor. Grave na primeira e tente confirmar um total diferente na segunda, com a revisão antiga e saldo suficiente. | A segunda recebe `[50092]`, recarrega o contexto e aguarda nova confirmação. O total da primeira permanece até uma nova gravação. |
| Registro pelo F9 | Em uma linha única de 10 com 7 físicas, valide o código, avance com Enter e confirme com a observação em branco. Depois informe o motivo e confirme. | O F9 sugere 3. O erro aparece no campo vazio. Após o sucesso há uma marca `QE` de 3 e o físico continua 7. |
| Correção | Com o mesmo autor e estágio aberto, altere uma falta de 2 para 3 em uma linha com saldo suficiente. Preencha a observação. | O total passa a 3 na mesma ocorrência. Uma nova consulta confirma o valor. |
| Migração ausente | Em uma base de teste que já devolva `[50090]` por migração ausente, consulte uma falta existente, leia a mensagem, pressione Esc e leia outro produto com saldo. | O modal fecha e o leitor volta a receber o código. A falta anterior permanece intacta. |
| Cancelamento de várias faltas | Prepare duas faltas e um scan físico no mesmo carrinho. Confira os totais na confirmação. Use Esc, confira que nada mudou e repita confirmando. | Uma única chamada a `separacao.carrinho.cancelar` contém as duas QEs com suas versões. Confira o cancelamento do estágio, a liberação do carrinho e o saldo físico em outra sessão. |
| Concorrência na lixeira | Altere a falta em outra sessão autorizada após abrir a confirmação. Confirme a exclusão antiga. | A versão antiga é recusada. O app atualiza os dados e aguarda nova confirmação. |
| Falha durante a transação | Em base isolada, simule falha na segunda de três faltas. | Nenhuma alteração persiste, inclusive na auditoria e nos scans físicos. |
| Nova falta depois da confirmação | Com a confirmação de um carrinho sem falta aberta, registre uma falta em outra sessão e confirme o cancelamento antigo. | O conjunto vazio diverge do atual. O servidor recusa o cancelamento e o app relê a grade. |
| Resposta perdida | Interrompa a conexão após a confirmação da transação no banco. | Após reconectar, confira a situação real. Não há reenvio automático nem exclusões avulsas. |
| Cancelamento sem recibo | Em ambiente simulado, omita a auditoria CP, duplique-a ou troque o autor. Repita sem faltas e depois com uma QE. | As gravações ficam bloqueadas até a leitura coerente da auditoria, do cadastro liberado, do estágio cancelado e dos físicos CA, sem QE. |
| F12 sem recibo | Simule resposta perdida e devolva um físico SP, uma QE ausente ou uma diferença de 0,0001. Repita com uso posterior do carrinho. | O coletor bloqueia gravações. Com o estágio original salvo, autor correto e foto exata de FN e QE, a recuperação atualiza as telas sem repetir o F12. |
| Servidor anterior | Teste o cancelamento com uma API sem o novo evento. | O cliente avisa que não pôde confirmar e não envia operações legadas. |
| API sem versão da quebra | Simule um contexto válido sem `VersaoQuebra`. | A lixeira informa a incompatibilidade sem enviar exclusão. |
| Lixeira de uma falta | Com o carrinho aberto, use a lixeira da marca `QE` e confirme. | A marca desaparece após a releitura e a quantidade física permanece igual. |
| F12 do carrinho | Salve um carrinho com 7 físicas e 3 de falta para demanda 10. | O fechamento preserva a marca e as 7 unidades físicas. |
| F12 do documento | Com todos os carrinhos fechados, finalize na tela principal. Compare com uma nova consulta do cabeçalho. | A tela acompanha a situação persistida. Se vier `SEPARANDO`, o documento permanece aberto. A criação de conferência cabe ao servidor. |

Os testes automatizados cobrem partes desses fluxos com dados simulados. Para registrar o resultado manual, anote o commit, a base, o documento, o item, o evento e a mensagem recebida. Em caso de resposta perdida, [reconcilie o estado](./contratos/consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) antes de tentar novamente.

## Abertura e reabertura transacionais

Em homologação, use dois coletores na mesma separação. Repita para documentos OB e CP. Confira o [contrato](./contratos/cancelamento-carrinho.md#contrato-de-abertura-do-desktop).

- F4 com carrinho ativo e livre deve emitir um contexto e uma abertura. Duplo clique não pode gerar outro comando. Confira o mesmo estágio nas duas telas e a ausência de reserva ou insert de estágio pelo cliente.
- Tente abrir um cadastro inativo ou ocupado. Simule versão vencida e resposta perdida após o commit. Verifique o bloqueio, a releitura e a ausência de reenvio ao reconectar.
- No F6, teste outro operador com e sem permissão de edição. Confira o mesmo percurso e item, os físicos em SP e as faltas em QE com as quantidades originais. Nenhum update de item deve partir do desktop.
- Confira que a abertura de conferência continua independente.

## Recuperação atômica por F11

- No documento SEPARANDO com percurso SE aberto, recupere um carrinho liberado. Verifique um único `separacao.carrinho.recuperar` com abertura e grupos, sem F4 ou insert adicional.
- No carrinho aberto, confirme o F11 com origem imediatamente anterior cancelada. Verifique `separacao.carrinho.recuperar.itens` com destino exato e atualização das grades de outra sessão.
- Teste origem parcial, setor incompatível, saldo zero, OB fora de S/P e destino de outro operador sem permissão. Confira a recusa sem alteração parcial. Repita com histórico ambíguo recente e empate antigo irrelevante.
- Simule perda de resposta e reconexão. Confira releitura, revisão e ausência de reenvio. Valide que QE, bipagem manual, F6 e F12 continuam independentes.

## Cancelamento após reabertura pelo F6

1. Em homologação, salve o carrinho pelo F12 e mantenha a separação em andamento. Registre empresa, documento, carrinho, percurso e estágio.
2. Reabra pelo F6 como autor. Releia o estágio e confira as [condições do percurso](./contratos/cancelamento-carrinho.md) antes de cancelar.
3. Confirme uma vez. Com todos os requisitos atendidos, verifique um estágio cancelado, um registro de auditoria e a liberação do carrinho. Em caso de recusa, registre a mensagem e os estados observados. Confira se a tentativa preservou os itens e as faltas.
4. Repita em documentos independentes com e sem falta. Compare com um carrinho que permaneceu aberto desde o início.

## Concorrência e falhas parciais

Use uma base de homologação com as validações de percurso posteriores à API 1.1.40. Registre a revisão do servidor e do desktop. Os testes de serviço estão em [percurso_separacao_test.dart](../test/src/service/percurso_separacao_test.dart).

| Cenário | Resultado esperado |
| --- | --- |
| Dois operadores iniciam o mesmo documento | Um único percurso aberto. Após conflito, o segundo consulta o percurso novamente. |
| F6 com percurso de outro documento ou fechado | A operação termina antes de alterar o cadastro. Nenhum percurso é criado. |
| Dois percursos com o mesmo número de estágio | F6 e Delete respeitam a linha selecionada, inclusive após recarregar. |
| F12 concorrente durante a reabertura | Releitura antes de editar ou cancelar. Se houver divergência, interromper e conferir os registros. |
| Queda após reservar o carrinho e antes de criar o estágio | Conferir cadastro mesmo com grade vazia. Nenhuma liberação automática. |
| Recusa do cancelamento | Nenhuma nova auditoria. Reconsultar as marcas e confirmar novamente. |
| Reabrir com falta e itens físicos | A marca continua `QE`. Apenas itens físicos voltam a `SP`. |

## Teste com os dois coletores

Homologação manual pendente. Use a API com os eventos de salvamento e cancelamento em base de teste com V000019 verificada e registro de falta habilitado. Abra o mesmo documento em duas sessões, uma no Windows e outra no `exp` com as correções de cancelamento e a falta habilitada em debug ou por `--dart-define=FALTA_ESTOQUE_TESTE=true`. Registre as versões dos dois aplicativos. Use o autor da falta para os testes de alteração.

1. Registre uma falta de 2 unidades em uma linha com saldo suficiente. No outro coletor, releia a linha e altere o total para 3. Confira uma única ocorrência de 3 e o físico inalterado.
2. Abra a confirmação de cancelamento no Windows. Altere a falta no móvel e confirme a operação antiga. Espere a recusa por conflito, releia a linha e verifique que o carrinho continua aberto com o novo total.
3. Confirme novamente com os dados atuais. Confira um único cancelamento, o estágio cancelado e o carrinho liberado nas duas sessões. Verifique que a situação do documento corresponde à consulta do servidor.
4. Repita em outro carrinho com os papéis invertidos. Teste também sem faltas e confira o envio de `Quebras: []`. Se a resposta se perder, confira o estágio e o histórico antes de qualquer nova tentativa.
