# Build e validação do desktop Windows

## Preparar o ambiente

Use um ambiente de homologação isolado. Para o código atual, confirme as [migrações até a V000055](./README.md#antes-de-atualizar-os-coletores), todas as instâncias da API atualizadas e compatibilidade SQL 130 ou superior. Confirme os canais de [edição e processamento dos lotes](./contratos/consultas.md#expedição--separar). Identifique empresa, base e commit antes de testar gravações. Confira a versão 1.3.0+31 no instalador e no rodapé do aplicativo.

Para o [F12 do carrinho](./contratos/salvamento-carrinho.md), dispute o salvamento com outra sessão, cancelamento e alteração de quantidade. Simule perda de resposta após a gravação e falha na transação em ambiente isolado. Confira as quantidades físicas e a preservação das faltas nas duas sessões.

Use o Flutter com suporte a Windows e um Dart compatível com o [pubspec.yaml](../pubspec.yaml). Na raiz do projeto, registre a revisão e as versões usadas. Confira se o executável e o rodapé mostram a mesma versão do manifesto, incluindo o build. Para gerar o instalador Inno Setup e o ZIP, consulte o [guia de versões](versoes.md).

```powershell
git status --short --branch
git rev-parse --short HEAD
flutter --version
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
```

## Gerar a versão Windows com F9

```powershell
flutter build windows --release --no-pub
```

Execute `build\windows\x64\runner\Release\app_expedicao.exe`. Para testar em outra máquina, copie a pasta **Release inteira**, incluindo as DLLs e a pasta `data`. Identifique a cópia com versão e commit antes de gerar outra build na mesma pasta.

Na versão distribuída, verifique se o botão **Registrar falta** e a tecla F9 abrem o modal no carrinho em edição. Em consulta ou com separação encerrada, a ação deve ficar bloqueada.

## Validar a distribuição

1. Gere o [instalador Inno Setup e o ZIP](versoes.md#gerar-e-distribuir). Confira a versão do executável e do instalador e compare os dois hashes SHA-256 com os arquivos publicados.
2. Extraia o ZIP em pasta vazia. Confira o aviso `LEIA-ME-ANTES-DE-ATUALIZAR.txt`, exclusivo do ZIP. Compare os demais caminhos e hashes com a pasta Release. Confira os recursos do Flutter com o `pubspec.yaml` e os seis sons compartilhados com [windows/som](../windows/som).
3. No instalador, confira a sugestão `C:\Data7\Expedicao` e selecione uma pasta alternativa de teste. Instale duas vezes. Verifique a substituição do executável e dos arquivos em subpastas, inclusive quando estiverem marcados como somente leitura.
4. Personalize uma imagem do pacote, reinstale e confira o caminho de backup na tela final. Verifique a cópia antes de personalizar novamente a imagem. Desinstale e confira se a última alteração, os arquivos extras e o backup permaneceram intactos.

### Testar atualizações do Inno Setup

Use PowerShell 7 e Inno Setup 7. Por padrão, o [teste automatizado](../tool/testar-atualizacao-windows.ps1) compila uma cópia do instalador com identificador de teste e raiz Data7 temporária. Executa em modo de usuário atual, sem abrir o aplicativo ou acessar a API. O teste usa o conteúdo dos ZIP anteriores para simular cada atualização.

1. Obtenha o ZIP e o respectivo `.sha256` das versões [1.3.0+22](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B22), [1.3.0+23](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B23), [1.3.0+24](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B24) e [1.3.0+25](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B25). Guarde cada conjunto em `build/dist/Expedicao-1.3.0-<build>-Windows-x64`, mantendo os nomes publicados.
2. Gere os pacotes atuais conforme o [guia de distribuição](versoes.md#gerar-e-distribuir). Se houver um `native_assets.json` de teste na raiz de Release, gere uma compilação limpa antes de empacotar.
3. Execute na raiz do repositório.

```powershell
./tool/testar-atualizacao-windows.ps1
```

O roteiro executa o instalador em modo silencioso e confere o SHA-256 de cada arquivo instalado com o ZIP da respectiva versão.

| Cenário | Resultado esperado |
| --- | --- |
| ZIP portátil | O aviso coincide com o guia versionado e os seis WAV conferem com o projeto. |
| Som bloqueado no ERP | A preparação é interrompida. Uma nova tentativa aceita o backup parcial. |
| Edição do WAV do ERP enquanto o instalador copia arquivos | Código 27 em modo silencioso. A nova edição permanece e recebe backup na tentativa seguinte. |
| Reinstalação com `som` e `Backups` | Preserva as cópias antigas. Arquivo alheio diretamente em `Backups` bloqueia a instalação sem aplicativo. |
| Pasta nova ou vazia | Instalação completa. Após desinstalar, apenas os seis WAV permanecem. |
| Só existe a pasta `som` | Instalação e reinstalação após desinstalar são aceitas. Um arquivo alheio ao lado de `som` bloqueia a operação. |
| Build 25, destino alternativo e Data7 simulado | Os seis WAV são instalados nos dois caminhos. As duas personalizações de `Alert.wav` geram backups distintos. O WAV extra, os backups e os sons permanecem após desinstalar. |
| Pasta de outro programa com os mesmos nomes de arquivos | Recusa antes da cópia, com inventário e hashes intactos. |
| Build 22 diretamente ou passando pelo 23 | Limpeza dos 11 obsoletos originais. Preservação de cópias em outro caminho, preferências locais e imagem obsoleta personalizada. |
| Build 24 com imagem personalizada somente leitura | Backup confirmado antes de substituir. Reinstalar sem novas alterações não duplica a cópia. |
| Arquivo ou junção no lugar de `Backups` | Recusa antes da substituição. O pacote anterior permanece intacto e a pasta externa continua vazia. |
| Nova alteração após a reinstalação | A imagem alterada, o backup anterior e as preferências sobrevivem à desinstalação. |

Ao final, o roteiro confere e remove os próprios arquivos de controle e as pastas vazias de teste. Qualquer arquivo inesperado reprova a validação.

Em uma estação descartável sem `C:\Data7`, atalho ou instalação registrada, use `-InstaladoresReais` para testar também os executáveis de distribuição. Guarde os instaladores históricos com os respectivos arquivos SHA-256 junto dos ZIP. A simulação da raiz Data7 e o teste de dois destinos são exclusivos do modo isolado.

## Roteiro manual em homologação

Valide a abertura sem regra, com atualização opcional, com mínima superior à instalada e com a API indisponível. Confira se F12 só permite continuar no aviso opcional. Nos demais casos, verifique se a nova consulta mantém o bloqueio até uma resposta compatível. Teste o acesso à página de downloads e a chamada do executável pelo sistema de origem.

Use documentos de teste independentes para os cenários que fecham carrinhos ou cancelam ocorrências. Confirme a [compatibilidade da base](./feature/falta-estoque/README.md) com a equipe da API. Registre a situação antes e depois de cada operação.

| Cenário | Como testar | Resultado esperado |
| --- | --- | --- |
| Produto repetido na bipagem da separação | Use duas linhas do mesmo produto com o mesmo código de barras. Deixe a primeira completa e a segunda com saldo. Leia uma unidade. | Mesmo que o leitor encontre a segunda linha, o servidor exige uma linha única por produto e recusa a gravação com `[50090] Produto sem linha inequivoca.` Confira que o saldo e as leituras permanecem iguais. |
| Quantidade no leitor | Na separação e na conferência, deixe o campo em 1 e leia `2*12345` para um produto de teste com código 12345 e fator 1. Depois leia o código sem prefixo. | A primeira leitura usa 2 e a segunda usa o campo Quantidade. Confira também o [fator de conversão](./contratos/conversao-unidade.md). |
| F7 e F8 com produto repetido | Em um pedido com duas linhas do mesmo produto e uma falta ativa, tente cada ação. | O desktop recusa o pedido ambíguo antes de gravar. Os totais, a falta e as leituras permanecem iguais. |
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

## Quedas consecutivas durante a bipagem e o F9

Em homologação, use uma linha sem ambiguidade e confira os canais e UUIDs sem registrar dados de sessão. Repita o roteiro para bipagem, registro de falta e correção.

1. Interrompa a resposta após a gravação no servidor e reconecte com o mesmo operador e a mesma separação. Confira uma resolução pelo comando original e nenhuma nova mutação comercial.
2. Depois de persistida a decisão, interrompa a leitura da grade. Feche e abra o coletor. O arquivo `.leitura` precisa continuar presente até a conferência da linha. Na segunda recuperação devem ocorrer somente consultas, sem novo `.resolver`.
3. Repita com uma falha de grade após recibo normal. Verifique que a cobertura e a grade conferem antes de liberar novas ações. Uma falta corrigida por outra sessão pode ter total diferente do recibo original.
4. Com novos lançamentos de falta desativados na API de teste, confirme que a resolução e a cobertura continuam disponíveis. Confira também que uma recusa de setor mantém a pendência até revisão, sem repetir a gravação.

Veja o [contrato de cobertura](contratos/bipagem-separacao.md#cobertura-antes-de-liberar-a-próxima-ação) e os [testes de recuperação](../test/src/service/pendencia_leitura_test.dart).

## F7 e F8 por setor

Abra a mesma separação no Windows e no móvel. Use o [exemplo com dois carrinhos](./separacao/f7-f8-por-setor.md#exemplo-com-dois-carrinhos) como referência para as quantidades. Mantenha saldo pendente para evitar o fechamento automático ao salvar o outro carrinho. Prepare os testes de falha e concorrência em documentos independentes.

| Cenário | Resultado esperado |
| --- | --- |
| Operador do setor 7 executa F7 e depois F8 | O F7 adiciona duas leituras. O F8 remove três, incluindo a bipagem manual anterior. A falta e o físico dos demais setores e estágios permanecem. |
| Operador ou produto com setor nulo ou zero | Testar nulo e zero separadamente. Produtos sem setor entram no lote. Operador sem setor alcança todos os produtos elegíveis. |
| Só existem pendências ou leituras de outro setor | O desktop informa a ausência de itens elegíveis. Não envia mutação. A grade continua completa. |
| Duplo clique ou Esc na identificação | Cada confirmação gera uma única mutação. Esc encerra sem escrita. |
| Outra sessão altera o carrinho enquanto a confirmação está aberta | A confirmação antiga não grava. O operador revisa a grade antes de confirmar novamente. Testar também salvamento ou cancelamento pendente durante F7 ou F8. |
| A lixeira está aberta enquanto outro operador executa F8 e depois F7 | A nova leitura recebe outro número. A confirmação antiga não a exclui. |
| O móvel acompanha outra parte da mesma separação | Os saldos são relidos e o carrinho selecionado é mantido. Se a atualização falhar, o operador recebe um aviso e pode recarregar os dados. |
| Queda após o envio ou falha durante o lote | Em caso de queda, conferir a gravação após reconectar. Em caso de falha na transação, nenhuma parte do lote persiste. Em ambos os casos, o cliente não reenvia a mutação. |
| Reinício após commit sem resposta | Entre com o mesmo operador e abra a mesma separação. O recibo deve ser consultado com a nova sessão. Confira também o F7 após um F8 posterior. |
| Consulta vazia, tardia ou divergente | Sem confirmação anterior, escolha Não para manter o bloqueio. Confira o recibo tardio na releitura. Recibo incompatível ou ausência após confirmação mantêm o bloqueio. |
| Revisão sem recibo | Escolha Sim. Se a resolução devolver `false`, tente o mesmo UUID no simulador e confirme a recusa `[50091]`. Se devolver `true`, confira o recibo e a contagem. Interrompa a conexão durante a resolução e confirme que a pendência permanece. |
| Duas sessões com o mesmo usuário | Perca a resposta de salvar ou cancelar. Encerre na outra sessão após F8 e F7. Verifique os UUIDs distintos, o estágio, a auditoria CP e a ausência de reenvio após reiniciar. |
| Precisão do saldo | Use demanda `99999999999999.0002`, físico `99999999999999.0001` e falta `0.0001`. Confirme a conclusão e simule uma diferença de `0.0001` nas leituras. A divergência deve impedir a liberação. |
| Outro operador executa F8, F7 e encerra o carrinho durante uma pendência | O histórico, o cadastro, os itens e a auditoria CP devem estar estáveis. O encerramento mantém o autor real. |
| F6 após salvamento pendente | Somente a prova da versão salva e a validação do ciclo atual liberam uma confirmação antiga. |
| Mensagem grande | Em ambiente isolado, testar 15 mil itens dentro do limite e uma mensagem acima de 8 MiB. A segunda deve ser recusada no desktop sem envio, fracionamento ou desconexão. |

Para executar os testes automatizados do desktop relativos aos lotes e às pendências, use a raiz do projeto.

```powershell
flutter test --no-pub test/src/service/separar_tudo_test.dart test/src/service/recuperacao_operacao_carrinho_test.dart test/src/model/cancelamento_quebra_test.dart
```

## Abertura e reabertura transacionais

Em homologação, use dois coletores na mesma separação. Repita para documentos OB e CP. Confira o [contrato](./contratos/cancelamento-carrinho.md#contrato-de-abertura-do-desktop).

- F4 com carrinho ativo e livre deve emitir um contexto e uma abertura. Duplo clique não pode gerar outro comando. Confira o mesmo estágio nas duas telas e a ausência de reserva ou insert de estágio pelo cliente.
- Tente abrir um cadastro inativo ou ocupado. Simule versão vencida e resposta perdida após o commit. Verifique o bloqueio, a releitura e a ausência de reenvio ao reconectar.
- No F6, teste outro operador com e sem permissão de edição. Confira o mesmo percurso e item, os físicos em SP e as faltas em QE com as quantidades originais. Nenhum update de item deve partir do desktop.
- Confira que a abertura de conferência continua independente.

## Recuperação atômica por F11

Use duas sessões do desktop com o mesmo documento de homologação. Registre empresa, separação, etiqueta, percurso e estágio de origem. Prepare carrinhos ativos e `LIBERADO` com origens distintas para cada teste. Inclua um estágio `CANCELADA` da própria separação com leituras `CA` e outra separação cancelada pelo ERP, com auditoria `SE` e físicos `SP` ou `FN`. Confira o [contrato dos dois fluxos](./contratos/recuperar-carrinho.md).

| Cenário | Resultado esperado |
| --- | --- |
| Em `AGUARDANDO`, pressione F11 duas vezes e desista com Esc. | Uma janela **Iniciar separação e recuperar** e nenhuma gravação. |
| Com o estágio cancelado em percurso SE aberto, leia a etiqueta, selecione **Continuar** e confirme **1 - Sim**. Teste OB liberada e CP. | Uma mutação `separacao.carrinho.recuperar` com as duas chaves de origem e sem as de destino. O percurso é reutilizado, a origem permanece cancelada e o novo estágio abre em edição após a ciência. Confira a faixa `SEPARANDO`, as grades e a lista na outra estação. |
| Em `AGUARDANDO`, tente recuperar quando o percurso inteiro estiver cancelado e a base admitir um só percurso por documento. | `[50092]`, sem reativar o percurso nem reservar o carrinho. Teste a criação de um percurso novo somente em ambiente que admita outro percurso para o mesmo documento. |
| Recupere na nova separação em `AGUARDANDO` com o percurso anterior cancelado. | A prévia identifica os dois documentos. Esc mantém tudo intacto. F12 confirma uma vez, com percurso da nova separação, origem preservada e recibo com `CodSepararEstoqueOrigem`. |
| Nos dois fluxos do F11, confira as colunas Recuperar e Retirar. Teste 6 e 0, 4 e 2, 0 e 6. No carrinho aberto, inclua também 0 e 0. | A coluna Situação exibe, respectivamente, Recuperar integralmente, Recuperar parcialmente, Retirar integralmente e Sem ajuste. A grade distingue as ações por texto, ícone e cor. |
| Abra a prévia dos dois fluxos do F11 com 500 produtos. Role até o último produto e clique na grade. | A barra de rolagem fica visível. O cabeçalho, os avisos e os botões ficam fixos. Confira a última quantidade e o destaque de sobras. Esc desiste e F12 confirma quando há saldo. |
| Altere o saldo em outra sessão entre a prévia e a confirmação. | O servidor recusa a versão antiga, sem gravação parcial. A próxima prévia mostra o novo saldo. |
| Em `SEPARANDO`, recupere o carrinho pela tela inicial. | O mesmo comando leva o percurso aberto, sem estágio de destino. A abertura e a recuperação geram um único recibo, sem F4 adicional. |
| Em edição, bipe parte do produto antes do F11. Use o [exemplo com falta ativa](./contratos/recuperar-carrinho.md#quantidade-recuperada). | `separacao.carrinho.recuperar.itens` indica o estágio aberto exato. Confira 3 unidades recuperadas em um grupo, 1 unidade a retirar, 9 físicas e 1 falta, sem criar outro estágio. |
| Combine produtos permitidos, ausentes, com outra unidade e de outro setor. Repita sem saldo elegível. | Confira o destaque das sobras em **Retirar**. Somente os grupos permitidos com saldo entram. Sem nenhum grupo, o documento, o cadastro e os itens permanecem como estavam. |
| Teste origem vazia, parcial, de outro documento ainda aberto ou sem auditoria, venda OB fora de S/P, destino de outro operador sem permissão e empate que torne o uso ambíguo. | Recusa sem gravação parcial. Um empate antigo que não afeta a origem nem o destino permite continuar. |
| Inicie a separação em outra sessão durante a seleção. Depois simule uma queda após a gravação e antes da resposta, em cada fluxo. | A mudança de situação exige nova decisão. Ao reconectar, confira o estado persistido e a ausência de reenvio ou leituras duplicadas. |

Nos dois fluxos, teste a revisão da V000032 com o mesmo operador em duas estações.

- Confira o tempo restante na segunda estação. Renove na primeira e use **Atualizar** na segunda. Mesmo em zero, exija nova consulta. Libere e confira a retomada sem fechar a separação.
- Com sobra 10 e retirada registrada 4, simule a queda após retirar outras 3 unidades fisicamente. Na retomada, recuse 7 de sobra, confirme 3 e confira o total retirado 7 e o pendente 3. Interrompa novamente. Contar 3 outra vez não deve emitir progresso.
- Inclua uma linha com retirada concluída. Exija a contagem de zero. Antes de conferir todas as linhas, não permita retirar mais unidades nem concluir com F12.
- No histórico alterado com sobras, confira que o autor sem permissão não recebe o botão de conclusão nem reserva o carrinho. Verifique também a perda de permissão antes da confirmação.
- Envie em ambiente isolado um novo pedido sem prévia na própria separação. Confirme a recusa antes da abertura de um estágio ou inserção de itens.

- Confira o plano completo após o sucesso. Um código de barras seguido de Enter não pode confirmar a retirada. Use Esc e reabra pelo F11. A revisão deve reaparecer antes de qualquer nova gravação.
- Adie e reinicie o aplicativo. Confira o mesmo UUID, destino, produtos, unidades, quantidades e itens gerados. Confirme em outra estação. Na original, verifique que não se pede a mesma retirada outra vez ao consultar o recibo revisado.
- Interrompa a conexão antes e depois da gravação da ciência. Se o servidor a registrou, a pendência deve desaparecer após consulta. Se não a registrou, o operador deve revisar de novo, sem repetir retiradas já feitas.
- Com a primeira estação reservada, verifique a recusa da segunda inclusive com o mesmo usuário. Aguarde uma renovação, depois adie e assuma na segunda. Interrompa também uma sessão e confira a retomada após o vencimento de 120 segundos.
- Nos dois F11, faça outra estação reservar e liberar sem progresso antes da primeira consulta da estação original. Repita deixando a reserva vencer. Com sobras e plano intacto, confira `TeveReserva=true`, `EmUso=false`, total registrado zero e **Contar** em cada linha de sobra. Sem reserva anterior, a primeira revisão permite **Registrar**.
- Registre 2 de 4 unidades. Simule queda após gravar e antes de receber a resposta. Confira 2 já retiradas e 2 pendentes ao retomar. Registre 4 como total final. Verifique a recusa de 2 novamente, redução, excesso, versão antiga e ciência incompleta.
- Enquanto houver revisão de sobras pendente, tente editar, salvar, cancelar e finalizar a separação em outra estação. Verifique que o bloqueio desaparece após a ciência.
- Em cenário histórico com o carrinho já alterado, use **Supervisão F11**. Verifique a recusa de um usuário sem as permissões e a ciência de um supervisor pela própria sessão, sem novo progresso. Se o histórico original divergir da prévia, o desktop mantém o bloqueio.
- Desconecte o supervisor após a ciência de uma recuperação de outro operador e antes da resposta. Teste reconexão e reinício na mesma estação. Confira a consulta do UUID com `Supervisao=S` e o aviso **Revisão confirmada**. Não deve haver nova ciência, retirada nem execução do F11. Repita antes da gravação e confira a exigência de confirmação explícita.
- Repita nos dois F11 com o próprio autor autorizado como supervisor. Adie a revisão e altere o histórico de um carrinho com sobras previstas. Confirme a supervisão com e sem perda da resposta. Verifique que resta somente o aviso do mesmo UUID, sem segunda recuperação ou ciência. Repita com histórico alterado sem sobras e verifique que a revisão comum do autor não gera esse aviso.
- Nos dois F11, feche o aplicativo com o aviso aberto e reabra a mesma separação com o supervisor. Repita com **Ler depois** e Esc. Confira que o aviso permanece em `.f11.supervisao.aviso` até clicar em **Li o aviso** ou pressionar F12. Digitar um código de barras seguido de Enter e trocar de operador não devem confirmar a leitura. Depois da leitura, reinicie e confira que o aviso não retorna, a pendência do autor em outra estação permanece intacta e nenhuma gravação adicional foi enviada.

Simule também o encerramento do desktop antes de receber o recibo. Reabra o destino com o mesmo operador. Confira a resolução do UUID, a nova leitura das grades e a revisão antes de gravar. Teste tanto a operação aplicada quanto a tentativa impedida. Após recuperar, exclua uma leitura e confirme que outro F11 com a mesma origem não a recria.

Após recuperar, confira a bipagem manual, o salvamento pelo F12 e a reabertura pelo F6 em um documento que continue `SEPARANDO`. Verifique que as faltas canceladas não foram recriadas.

## Cancelamento após reabertura pelo F6

1. Em homologação, salve o carrinho pelo F12 e mantenha a separação em andamento. Registre empresa, documento, carrinho, percurso e estágio.
2. Reabra pelo F6 como autor. Releia o estágio e confira as [condições do percurso](./contratos/cancelamento-carrinho.md) antes de cancelar.
3. Confirme uma vez. Com todos os requisitos atendidos, verifique um estágio cancelado, um registro de auditoria e a liberação do carrinho. Em caso de recusa, registre a mensagem e os estados observados. Confira se a tentativa preservou os itens e as faltas.
4. Repita em documentos independentes com e sem falta. Compare com um carrinho que permaneceu aberto desde o início.

## Retomada da conferência pelo F4 e F12

Use uma conferência com carrinho disponível para o F4 e outra com o último F10 concluído para o F12 da tela principal. Registre empresa, conferência, operador e UUID em cada tentativa. Simule falhas apenas com dados descartáveis. Consulte o [contrato de recuperação](./contratos/finalizacao-conferencia.md#recuperação-do-f4-e-do-f12).

| Cenário | Resultado esperado |
| --- | --- |
| Abra pelo ERP uma conferência em `EM PAUSA` e repita em `PAUSADA`. Desista da confirmação. | A fila ignora ambas. Abrir a tela, reconectar e desistir mantêm a pausa. |
| Com vínculo, tente retomar com outro operador e depois com o responsável. Sem vínculo, teste com e sem setor. | Só o responsável pode retomar com vínculo. Sem vínculo, apenas conferente sem setor. Cada estágio aberto continua com seu autor. |
| Troque a pausa por outra entre a consulta e a confirmação. | A versão anterior não autoriza a nova retomada. Releia e confirme de novo. |
| Confirme o F4 no próprio estágio ou em carrinho separado. Teste também fora de pausa em `EM ANDAMENTO`. | Cabeçalho e percurso ficam em `EM CONFERENCIA`. Não há estágio duplicado. Fora de pausa, o comando inclui UUID e omite os dois campos da pausa. |
| Depois do último F10, confirme **Retomar e finalizar** pelo F12. | Documento e percurso são encerrados com recibo, sem abertura adicional. |
| Nos dois comandos, interrompa a conexão antes da gravação e, em outro teste, após o commit e antes da resposta. | Confira o resultado do `.resolver` antes das grades. Uma decisão negativa impede execução tardia do UUID. Uma decisão positiva exige verificar o estágio do F4 ou o recibo do F12. Não há reenvio da mutação. |
| Simule uma falha na leitura das grades ou reinicie antes de **Li e conferi**. Desconecte de novo com o aviso aberto. | A decisão permanece salva. O aviso antigo não libera gravações. A nova conexão exige resolução e releitura mesmo se o identificador da sessão se repetir. |
| Em teste isolado, simule perda de uma cópia local e depois decisões conflitantes. | A cópia íntegra restaura a ausente. Divergência mantém o bloqueio. Após ciência válida, a pendência não reaparece. |
| Abra **Operações F4/F12** em outra estação como supervisor autorizado. | Confira até 50 decisões da conferência. A consulta não resolve tentativas nem confirma a leitura na estação original. |

## Concorrência e falhas parciais

Registre a revisão do servidor e do desktop. Os testes de serviço estão em [percurso_separacao_test.dart](../test/src/service/percurso_separacao_test.dart).

| Cenário | Resultado esperado |
| --- | --- |
| Dois operadores iniciam o mesmo documento | Um único percurso aberto. Após conflito, o segundo consulta o percurso novamente. |
| F6 com percurso de outro documento ou fechado | A operação termina antes de alterar o cadastro. Nenhum percurso é criado. |
| Dois percursos com o mesmo número de estágio | F6 e Delete respeitam a linha selecionada, inclusive após recarregar. |
| F12 concorrente durante a reabertura | Releitura antes de editar ou cancelar. Se houver divergência, interromper e conferir os registros. |
| Queda ao abrir o carrinho | Verificar após a reconexão que cadastro e estágio foram gravados juntos ou que ambos permaneceram inalterados. |
| Recusa do cancelamento | Nenhuma nova auditoria. Reconsultar as marcas e confirmar novamente. |
| Reabrir com falta e itens físicos | A marca continua `QE`. Apenas itens físicos voltam a `SP`. |

## Queda ao salvar ou cancelar o carrinho

Em homologação, use os dois coletores na mesma API atualizada e separe uma tentativa por cenário. Registre o UUID e confira que o cliente nunca repete o comando original. Consulte a [prova por UUID](contratos/finalizacao-separacao.md#prova-de-recuperação-por-uuid).

| Cenário | Resultado esperado |
| --- | --- |
| Interromper antes da execução. Após `Aplicada=false`, encerrar o coletor durante a releitura e reabrir. | A decisão permanece em disco. O cliente retoma só as consultas. A revisão exige duas provas iguais e os saldos atuais. |
| Na outra estação, corrigir ou retirar QE. Repetir com duas linhas do mesmo produto e unidade, cada uma com sua marca. | Após decisão negativa, aceitar os vínculos distintos e estáveis. Recusar marca repetida, vínculo ambíguo ou saldo divergente. Não mudar a regra para novas gravações. |
| Perder a resposta positiva e, na outra estação, avançar o carrinho para CO e agrupar. | Exigir `VinculoCOValido=S`, cadastro `LIBERADO` e destino válido. Ao desagrupar, conferir `CONFERIDO` e ausência de destino. Uma mudança durante a conferência conserva a pendência. |
| Cancelar o documento pelo ERP com a tentativa pendente. | Exigir cabeçalho, percurso e estágio cancelados, decisão do UUID e auditoria SE compatível. Se aplicada, conferir CP e itens no cancelamento ou o ciclo F6 no salvamento. Preservar histórico e bloqueio da edição. |
| Nos dois F11, alterar o histórico de uma recuperação com sobras e retomar como autor sem supervisão. | Adiar com aviso. F5 e demais carrinhos liberados continuam disponíveis. Se cair ao liberar a reserva própria, manter a pendência até a releitura. |

## Teste com os dois coletores

Para validar faltas e cancelamento em duas telas, use uma base de teste com V000046 verificada e registro de falta habilitado. Abra o mesmo documento em duas sessões, uma no Windows e outra no `exp` com as correções de cancelamento e a falta habilitada em debug ou por `--dart-define=FALTA_ESTOQUE_TESTE=true`. Registre as versões dos dois aplicativos. Use o autor da falta para os testes de alteração.

1. Registre uma falta de 2 unidades em uma linha com saldo suficiente. No outro coletor, releia a linha e altere o total para 3. Confira uma única ocorrência de 3 e o físico inalterado.
2. Abra a confirmação de cancelamento no Windows. Altere a falta no móvel e confirme a operação antiga. Espere a recusa por conflito, releia a linha e verifique que o carrinho continua aberto com o novo total.
3. Confirme novamente com os dados atuais. Confira um único cancelamento, o estágio cancelado e o carrinho liberado nas duas sessões. Verifique que a situação do documento corresponde à consulta do servidor.
4. Repita em outro carrinho com os papéis invertidos. Teste também sem faltas e confira o envio de `Quebras: []`. Se a resposta se perder, confira o estágio e o histórico antes de qualquer nova tentativa.
