# Controle de versões do coletor Windows

A partir da 1.3.0+22, o rodapé mostra a versão e o número de compilação do executável. O [histórico](../CHANGELOG.md) reúne as mudanças e os links de cada publicação.

## O que o operador vê

Após configurar a API, o coletor consulta as versões a cada abertura, antes de carregar o processo de separação ou conferência. O Socket.IO pode conectar durante a inicialização. A regra não interrompe um documento em andamento.

| Situação | Ação disponível |
| --- | --- |
| Versão compatível ou consulta válida sem regra aplicável | O aplicativo segue normalmente. |
| Há atualização opcional | **Continuar** ou F12 entra com a versão atual. |
| Versão abaixo da mínima | **Verificar novamente** ou F12 repete a consulta. O acesso aos documentos permanece bloqueado enquanto a exigência persistir. |
| Erro de rede, resposta incompleta ou cadastro aplicável inválido | Confira a configuração da API e tente novamente. Uma falha de leitura do executável exige verificar a instalação. |

**Abrir downloads** leva à [página de Releases](https://github.com/cesar-carlos/expedicao/releases). Feche o coletor antes de instalar. Esc sai do aplicativo na tela de aviso. O aplicativo não executa arquivos indicados pelo servidor nem instala atualizações em segundo plano.

## Configuração no servidor

O endpoint atual não tem um campo de versão mínima. O desktop diferencia duas entradas globais de `Expedicao.VersaoApp` pelo nome exato. Os exemplos abaixo são independentes.

| NomeApp | IdEmpresa | IdExecutavel | Ativo | Versao | Efeito |
| --- | --- | --- | --- | --- | --- |
| `app_expedicao` | `*` | `app_expedicao` | `S` | `1.3.0+30` | Recomenda a atualização a versões inferiores. |
| `app_expedicao.minima` | `*` | `app_expedicao` | `S` | `1.3.0+22` | Exige pelo menos esta versão. |

Com os dois exemplos ativos, as estações do build 22 ao 29 recebem o aviso e podem continuar. A versão `1.3.0+30` abre diretamente.

Cadastre as regras na administração da base correspondente, com o código e a data da versão. A publicação no GitHub não grava esses dados. A API de consulta não implementa criação ou alteração. Desative com `Ativo=N` as regras substituídas. Cada chave usa a maior versão ativa. A mínima tem prioridade. Uma versão igual à mínima está liberada.

O [cliente](../lib/src/service/controle_versao.dart) consulta `GET /expedicao/versaoapp?NomeApp=app_expedicao&Page=1&Limit=1500`. Como o servidor filtra por trecho, o cliente lê todas as páginas e confere os nomes completos, sem distinguir maiúsculas e minúsculas. Campos de escopo vazios também indicam regra global. Registros específicos de outras empresas ou executáveis ficam fora da seleção. Os campos `ServerHost` e `PathExec` não controlam o download.

Use `major.minor.patch+build`. O cliente aceita também `major.minor.patch.build` e trata uma versão de três números como build zero. A comparação é numérica, componente por componente.

**Limites da proteção.** Versões anteriores a 1.3.0+22 não fazem essa consulta. A primeira atualização precisa ser distribuída às estações. A política informa a exigência cadastrada e não verifica a migração SQL. Confirme a [compatibilidade do servidor](README.md#antes-de-atualizar-os-coletores) antes de liberar o uso.

## Gerar e distribuir

Há dois formatos oficiais para Windows x64. O instalador Inno Setup permite escolher o destino. O ZIP contém a pasta portátil completa. Ambos são gerados a partir da mesma compilação.

1. Defina `version` no [pubspec.yaml](../pubspec.yaml) e atualize o [README](../README.md) e o [histórico](../CHANGELOG.md). Use um número de build novo a cada publicação.
2. Execute os [testes e a compilação de release](validacao-windows.md). O Flutter grava a versão no executável. O desktop não precisa de `.env`.
3. Com o Inno Setup 7 instalado, execute o comando na raiz do projeto. O [script do instalador](../tool/setup.iss) lê a versão diretamente do executável. Se o compilador estiver em outra pasta, passe `-ISCC` com o caminho de `ISCC.exe`.

```powershell
./tool/empacotar-windows.ps1
```

4. Confira os pacotes e os arquivos `.sha256` em `build/dist`. O script recusa divergência entre o executável e o manifesto. Crie a tag `v<versão+build>` no commit testado e publique os quatro arquivos na mesma Release.

O instalador e o ZIP portátil identificam o **Coletor Desktop** no nome. No build 30, os arquivos são `Expedicao-Coletor-Desktop-1.3.0-30-Windows-x64-Setup.exe` e `Expedicao-Coletor-Desktop-1.3.0-30-Windows-x64.zip`. Para conferir o SHA-256, use o arquivo de mesmo nome com a extensão adicional `.sha256`. Os builds 22 a 24 mantêm os nomes anteriores.

Use sempre o [empacotador](../tool/empacotar-windows.ps1). Ele gera `build/arquivos.iss` e `build/verificacoes.iss` a partir da mesma lista de caminhos e hashes. Essas informações ficam incorporadas ao instalador e ao desinstalador. Antes de cada novo build, adicione ao [histórico por caminho](../tool/hashes-anteriores.json) os SHA-256 dos arquivos originais do ZIP publicado que serão substituídos por conteúdo diferente. O histórico serve apenas para reconhecer versões anteriores e evitar backups desnecessários.

## Instalar ou atualizar uma estação

Baixe da [Release](https://github.com/cesar-carlos/expedicao/releases) o pacote escolhido e o arquivo `.sha256` correspondente. Confira o hash antes de abrir o pacote e feche o coletor.

- **Inno Setup** — execute o arquivo terminado em `-Setup.exe`. A pasta inicial é `C:\Data7\Expedicao`. Para atualizar uma cópia existente, escolha a pasta onde está `app_expedicao.exe`, inclusive na reinstalação. Os arquivos que integram o pacote atual são substituídos, mesmo com versão igual ou superior.
- **ZIP portátil** — leia [LEIA-ME-ANTES-DE-ATUALIZAR.txt](../tool/LEIA-ME-ANTES-DE-ATUALIZAR.txt) dentro do ZIP. Guarde a versão anterior e os sons compartilhados. Extraia em uma pasta nova e vazia. Cancele se o Windows pedir para substituir arquivos. Transfira só as personalizações e confira os sons antes de trocar o caminho no sistema de origem. A extração não inclui validação, backup ou limpeza. Mantenha o executável, as DLLs e as pastas `data` e `som` juntos.

Confira o caminho configurado no sistema que chama o coletor com argumentos. Ao abrir um documento, verifique a versão completa no rodapé.

## Sons compartilhados do Data7

Desde o build 26, a pasta `som` contém `Alert.wav`, `BarcodeScan.wav`, `Disconected.wav`, `Error.wav`, `Fail.wav` e `Notification.wav`. Mantenha a grafia dos nomes. O painel de separação, a coleta por transportadora e a montagem de palete procuram sons em `Expedicao\som` a partir da raiz do Data7. O Flutter continua usando seus próprios recursos em `data\flutter_assets\assets\sounds`.

| Instalação | Onde ficam os sons |
| --- | --- |
| Coletor na pasta padrão | Uma cópia em `C:\Data7\Expedicao\som`. |
| Coletor em outra pasta e `C:\Data7\bin\Data7.exe` presente | Uma cópia na pasta `som` do coletor e outra em `C:\Data7\Expedicao\som`. |
| Coletor em outra pasta sem esse executável ou versão portátil | Apenas na pasta `som` junto do coletor. Para outra raiz do ERP, instale o coletor em `<raiz do Data7>\Expedicao` ou copie os seis WAV para `<raiz do Data7>\Expedicao\som` depois de guardar as personalizações. |

Feche os módulos que usam os sons antes da atualização. Na pasta de backup, procure `som\<nome>.wav.bak` para a cópia local e `Data7\Expedicao\som\<nome>.wav.bak` para a cópia adicional do ERP. A desinstalação preserva as duas pastas de sons, inclusive os arquivos originais. A limpeza dos antigos recursos do Flutter não atinge esses caminhos.

Os WAV ficam versionados em [windows/som](../windows/som). O [CMake](../windows/CMakeLists.txt) inclui os seis na compilação do Windows. O empacotador confere os nomes e hashes com o repositório. A geração dos pacotes independe da instalação local do Data7.

## Backup e restauração

Escolha uma pasta local nova, vazia, com o coletor instalado ou contendo apenas `som`, `Backups` ou ambas. Para reconhecer a instalação, o assistente exige `app_expedicao.exe` e `data\app.so`. Pelo menos um deles deve corresponder pelo SHA-256 ao arquivo oficial daquele caminho. A verificação também ocorre em modo silencioso. Sem o aplicativo, a raiz de `Backups` deve estar vazia ou conter apenas subpastas locais com nomes no formato `AAAAMMDD-HHMMSS-N`. Arquivos soltos ou pastas alheias na raiz impedem a reinstalação. Guarde os arquivos em outro local antes de prosseguir. Evite links e junções no destino.

1. Antes de substituir arquivos, o assistente compara cada arquivo existente com os originais conhecidos do mesmo caminho. Uma versão personalizada, inclusive somente leitura, ganha uma cópia em `Backups\AAAAMMDD-HHMMSS-N\` na pasta do coletor. A cópia mantém as subpastas e recebe a extensão adicional `.bak`.
2. O assistente confere o SHA-256 da cópia e do arquivo de origem. Se não conseguir salvar ou verificar, interrompe a instalação antes da substituição. Confira espaço, permissões e se já existe um arquivo chamado `Backups` impedindo a criação da pasta. Cópias já feitas podem permanecer.
3. Imediatamente antes de copiar cada arquivo, o instalador confere de novo o conteúdo do destino e o backup correspondente. Se detectar criação, remoção, mudança ou falha de leitura, preserva o arquivo em questão e interrompe as próximas cópias. Em modo silencioso, o código 27 indica instalação incompleta. O código 7 indica bloqueio na preparação. Arquivos anteriores podem já ter sido instalados. Feche os módulos e editores, guarde a alteração mais recente e execute o instalador novamente antes de usar o coletor. A verificação não bloqueia gravações simultâneas de outros programas.
4. Ao concluir, consulte o caminho mostrado pelo assistente. Para restaurar uma imagem, feche o aplicativo, copie o arquivo desejado para o caminho original e retire apenas o final `.bak`. Por exemplo, `data\flutter_assets\assets\images\log_white.png.bak` volta a se chamar `log_white.png`. Guarde o backup. Evite restaurar executáveis ou bibliotecas de outra versão.

## Limpeza durante a atualização

Ao atualizar uma instalação reconhecida, após a cópia do pacote o instalador procura somente os 11 recursos abaixo em `data\flutter_assets\assets`. Isso também remove as sobras de uma atualização anterior do build 22 para o 23.

| Subpasta | Arquivos obsoletos |
| --- | --- |
| `icons` | `cart_in_full.json`, `play_store.png` |
| `images` | `background.png`, `data7-Icon.png`, `icons8-globo.gif`, `log_black_icon.ico`, `log_black_icon.png`, `log_se7e_white.png` |
| `sounds` | `disconected.wav`, `fail.wav`, `notification.wav` |

O instalador exclui o arquivo apenas se o SHA-256 coincidir com o original do ZIP `1.3.0+22`. Arquivos alterados nesses caminhos, cópias em outras pastas e arquivos pessoais extras são preservados. A limpeza ignora links e junções. Se o arquivo estiver inacessível, pode permanecer na pasta. Feche o coletor e repita a instalação para tentar novamente.

Desde o build 25, o **desinstalador** só exclui um arquivo do pacote se o caminho e o SHA-256 corresponderem ao build instalado. A pasta compartilhada `som` é sempre preservada. Arquivos modificados após a instalação, extras e backups permanecem no disco. Os desinstaladores antigos continuam com as regras anteriores. Se mudar de pasta, a instalação anterior permanece no local de origem.

Para descontinuar outros recursos, use os caminhos relativos e os hashes do último ZIP que os distribuiu. Mantenha os registros anteriores no [script do Inno Setup](../tool/setup.iss) para atender a quem pula versões. Execute o [teste de atualização](validacao-windows.md#testar-atualizações-do-inno-setup) antes de publicar.
