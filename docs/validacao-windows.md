# Build e validação do desktop Windows

## Preparar o ambiente

Use o Flutter com suporte a Windows e um Dart compatível com o [pubspec.yaml](../pubspec.yaml). Na raiz do projeto, registre a revisão e as versões usadas. Commits diferentes podem manter o número `1.2.8+18`.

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

Antes de compilar, confira se `APP_VERSION` no `.env` corresponde à versão do pubspec sem o número de build. Na versão distribuída, verifique se o botão **Registrar falta** e a tecla F9 abrem o modal no carrinho em edição. Em consulta ou com separação encerrada, a ação deve ficar bloqueada.

## Roteiro manual em homologação

Use documentos de teste independentes para os cenários que fecham carrinhos ou cancelam ocorrências. Confirme a [compatibilidade da base](./feature/falta-estoque/README.md) com a equipe da API. Registre a situação antes e depois de cada operação.

| Cenário | Como testar | Resultado esperado |
| --- | --- | --- |
| Produto repetido | Use duas linhas do mesmo produto com o mesmo código de barras. Deixe a primeira completa e a segunda com saldo. Leia uma unidade. | O leitor aceita a linha elegível e a grade reflete a distribuição devolvida pela API. Uma falta na primeira linha não reduz o saldo da segunda. |
| Quantidade no leitor | Na separação e na conferência, deixe o campo em 1 e leia `2*12345` para um produto de teste com código 12345 e fator 1. Depois leia o código sem prefixo. | A primeira leitura usa 2 e a segunda usa o campo Quantidade. Confira também o [fator de conversão](./contratos/conversao-unidade.md). |
| F7 com linhas repetidas | Prepare duas linhas de 5 UN do mesmo produto com uma única falta de 2 UN e sem físico. Execute Separar tudo. | A quantidade física total passa a 8 UN e a marca de 2 UN permanece. |
| Troca rápida de código | Valide um item, informe o motivo e selecione outro código antes do retorno da primeira consulta. | Confira se produto e saldo pertencem ao segundo item. A observação anterior deve desaparecer. |
| Precisão e motivo | Reabra uma falta de 2,1234 com observação anterior e confirme sem alterar a quantidade. | O total mantém a quarta casa e nenhuma correção é enviada. A observação é preenchida se a API retornar o motivo. |
| Registro pelo F9 | Em uma linha única de 10 com 7 físicas, valide o código, avance com Enter e confirme com a observação em branco. Depois informe o motivo e confirme. | O F9 sugere 3. O erro aparece no campo vazio. Após o sucesso há uma marca `QE` de 3 e o físico continua 7. |
| Correção | Com o mesmo autor e estágio aberto, altere uma falta de 2 para 3 em uma linha com saldo suficiente. Preencha a observação. | O total passa a 3 na mesma ocorrência. Uma nova consulta confirma o valor. |
| Migração ausente | Em uma base de teste que já devolva `[50090]` por migração ausente, consulte uma falta existente, leia a mensagem, pressione Esc e leia outro produto com saldo. | O modal fecha e o leitor volta a receber o código. A falta anterior permanece intacta. |
| Cancelamento de várias faltas | Prepare duas faltas e um scan físico no mesmo carrinho. Confira os totais na confirmação. Use Esc, confira que nada mudou e repita confirmando. | Uma única chamada a `separacao.carrinho.cancelar` contém as duas QEs com suas versões. Confira o cancelamento do estágio, a liberação do carrinho e o saldo físico em outra sessão. |
| Concorrência na lixeira | Altere a falta em outra sessão autorizada após abrir a confirmação. Confirme a exclusão antiga. | A versão antiga é recusada. O app atualiza os dados e aguarda nova confirmação. |
| Falha durante a transação | Em base isolada, simule falha na segunda de três faltas. | Nenhuma alteração persiste, inclusive na auditoria e nos scans físicos. |
| Nova falta depois da confirmação | Com a confirmação de um carrinho sem falta aberta, registre uma falta em outra sessão e confirme o cancelamento antigo. | O conjunto vazio diverge do atual. O servidor recusa o cancelamento e o app relê a grade. |
| Resposta perdida | Interrompa a conexão após a confirmação da transação no banco. | Após reconectar, confira a situação real. Não há reenvio automático nem exclusões avulsas. |
| Servidor anterior | Teste o cancelamento com uma API sem o novo evento. | O cliente avisa que não pôde confirmar e não envia operações legadas. |
| API sem versão da quebra | Simule um contexto válido sem `VersaoQuebra`. | A lixeira informa a incompatibilidade sem enviar exclusão. |
| Cancelamento | Com o carrinho aberto, use a lixeira da marca `QE` e confirme. | A marca desaparece após a releitura e a quantidade física permanece igual. |
| F12 do carrinho | Salve um carrinho com 7 físicas e 3 de falta para demanda 10. | O fechamento preserva a marca e as 7 unidades físicas. |
| F12 do documento | Com todos os carrinhos fechados, finalize na tela principal. Compare com uma nova consulta do cabeçalho. | A tela acompanha a situação persistida. Se vier `SEPARANDO`, o documento permanece aberto. A criação de conferência cabe ao servidor. |

Os testes automatizados cobrem partes desses fluxos com dados simulados. Para registrar o resultado manual, anote o commit, a base, o documento, o item, o evento e a mensagem recebida. Em caso de resposta perdida, [reconcilie o estado](./contratos/consulta-socket.md#recuperação-da-conexão-e-gravação-incerta) antes de tentar novamente.

## Teste com os dois coletores

Homologação manual pendente. Use a API 1.1.40 em base de teste com V000019 verificada e registro de falta habilitado. Abra o mesmo documento em duas sessões, uma no Windows e outra no `exp` com as correções de cancelamento e a falta habilitada em debug ou por `--dart-define=FALTA_ESTOQUE_TESTE=true`. Registre as versões dos dois aplicativos. Use o autor da falta para os testes de alteração.

1. Registre uma falta de 2 unidades em uma linha com saldo suficiente. No outro coletor, releia a linha e altere o total para 3. Confira uma única ocorrência de 3 e o físico inalterado.
2. Abra a confirmação de cancelamento no Windows. Altere a falta no móvel e confirme a operação antiga. Espere a recusa por conflito, releia a linha e verifique que o carrinho continua aberto com o novo total.
3. Confirme novamente com os dados atuais. Confira um único cancelamento, o estágio cancelado e o carrinho liberado nas duas sessões. Verifique que a situação do documento corresponde à consulta do servidor.
4. Repita em outro carrinho com os papéis invertidos. Teste também sem faltas e confira o envio de `Quebras: []`. Se a resposta se perder, confira o estágio e o histórico antes de qualquer nova tentativa.
