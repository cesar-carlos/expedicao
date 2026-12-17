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
| `app_expedicao` | `*` | `app_expedicao` | `S` | `1.3.0+23` | Recomenda a atualização a versões inferiores. |
| `app_expedicao.minima` | `*` | `app_expedicao` | `S` | `1.3.0+22` | Exige pelo menos esta versão. |

Com os dois exemplos ativos, uma estação na versão `1.3.0+22` recebe o aviso e pode continuar. A versão `1.3.0+23` abre diretamente.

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

## Instalar ou atualizar uma estação

Baixe da [Release](https://github.com/cesar-carlos/expedicao/releases) o pacote escolhido e o arquivo `.sha256` correspondente. Confira o hash antes de abrir o pacote e feche o coletor.

- **Inno Setup** — execute o arquivo terminado em `-Setup.exe`. A pasta inicial é `C:\Data7\Expedicao`. Para atualizar uma cópia existente, escolha a pasta onde está `app_expedicao.exe`, inclusive na reinstalação. O instalador substitui os arquivos do pacote no mesmo caminho, mesmo com versão igual ou superior. Preserva arquivos extras, inclusive recursos de versões anteriores que saíram do pacote.
- **ZIP portátil** — extraia todo o conteúdo em uma pasta vazia para evitar sobras de versões anteriores. Mantenha o executável, as DLLs e a pasta `data` juntos.

Confira o caminho configurado no sistema que chama o coletor com argumentos. Ao abrir um documento, verifique a versão completa no rodapé.
