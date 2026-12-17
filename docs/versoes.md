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
| `app_expedicao` | `*` | `app_expedicao` | `S` | `1.3.0+22` | Recomenda a atualização a versões inferiores. |
| `app_expedicao.minima` | `*` | `app_expedicao` | `S` | `1.3.0+22` | Exige pelo menos esta versão. |

Cadastre as regras na administração da base correspondente, com o código e a data da versão. A publicação no GitHub não grava esses dados. A API de consulta não implementa criação ou alteração. Desative com `Ativo=N` as regras substituídas. Cada chave usa a maior versão ativa. A mínima tem prioridade. Uma versão igual à mínima está liberada.

O [cliente](../lib/src/service/controle_versao.dart) consulta `GET /expedicao/versaoapp?NomeApp=app_expedicao&Page=1&Limit=1500`. Como o servidor filtra por trecho, o cliente lê todas as páginas e confere os nomes completos, sem distinguir maiúsculas e minúsculas. Campos de escopo vazios também indicam regra global. Registros específicos de outras empresas ou executáveis ficam fora da seleção. Os campos `ServerHost` e `PathExec` não controlam o download.

Use `major.minor.patch+build`. O cliente aceita também `major.minor.patch.build` e trata uma versão de três números como build zero. A comparação é numérica, componente por componente.

**Limites da proteção.** Versões anteriores a 1.3.0+22 não fazem essa consulta. A primeira atualização precisa ser distribuída às estações. A política informa a exigência cadastrada e não verifica a migração SQL. Confirme a [compatibilidade do servidor](README.md#antes-de-atualizar-os-coletores) antes de liberar o uso.

## Gerar e distribuir

1. Atualize apenas `version` no [pubspec.yaml](../pubspec.yaml) e registre as mudanças no histórico. Use um número de build novo a cada publicação.
2. Execute os [testes e a compilação de release](validacao-windows.md). O Flutter grava a versão no executável. O desktop não precisa de `.env`.
3. Com o Inno Setup 7 instalado, execute o comando na raiz do projeto. O [script do instalador](../tool/setup.iss) lê a versão diretamente do executável. Se o compilador estiver em outra pasta, passe `-ISCC` com o caminho de `ISCC.exe`.

```powershell
./tool/empacotar-windows.ps1
```

4. Confira os pacotes e os arquivos `.sha256` em `build/dist`. O script recusa divergência entre o executável e o manifesto. Crie a tag `v<versão+build>` no commit testado e publique os quatro arquivos na mesma Release.
5. Feche o coletor e abra o arquivo `-Setup.exe`. A pasta inicial é `C:\Data7\Expedicao`. Escolha outra pasta se necessário. Para atualizar uma cópia existente, selecione a pasta onde está `app_expedicao.exe`, inclusive na reinstalação. O instalador substitui os arquivos de mesmo caminho que fazem parte do pacote, mesmo com versão igual ou superior, e preserva arquivos extras. Confira o caminho usado pelo sistema que chama o coletor com argumentos.
6. Para uso portátil, extraia todo o ZIP em pasta própria. Ao atualizar outra estação, confira o SHA-256 do pacote escolhido.

Se for necessário gerar MSIX separadamente, derive os quatro números do manifesto para preservar o build e use o certificado da organização fora do repositório.

```powershell
$versao = (Select-String -Path pubspec.yaml -Pattern '^version: (.+)$').Matches.Groups[1].Value
dart run msix:create --version $versao.Replace('+','.')
```
