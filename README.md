# Coletor de expedição Data7

**Windows x64 · 1.3.0+31** · [Inno Setup e ZIP](https://github.com/cesar-carlos/expedicao/releases/tag/v1.3.0%2B31) · [Histórico de versões](./CHANGELOG.md) · [Configurar aviso e versão mínima](./docs/versoes.md)

[Regras de negócio e atalhos por tela](docs/regras-de-negocio.md) · [Como retomar após uma queda](docs/regras-de-negocio.md#se-a-conexão-cair)

Para atualizar, feche o coletor, execute o **Setup.exe** e selecione a pasta do aplicativo. O assistente valida o destino e guarda as personalizações em `Backups` antes de substituir os arquivos do pacote. Consulte [como recuperar uma cópia](./docs/versoes.md#backup-e-restauração) e [quais arquivos são removidos](./docs/versoes.md#limpeza-durante-a-atualização).

**Extraia o ZIP em uma pasta nova e vazia.** Siga o [guia de atualização portátil](./tool/LEIA-ME-ANTES-DE-ATUALIZAR.txt) para conservar seus arquivos.

O instalador e o ZIP incluem a pasta [`som` usada pelos módulos Data7](./docs/versoes.md#sons-compartilhados-do-data7). O desinstalador preserva essa pasta.

Aplicativo Flutter para Windows usado na separação e na conferência de estoque por carrinho. O coletor consulta documentos, registra bipagens e acompanha mudanças de situação via Socket.IO. Usa HTTP para testar a conexão em `GET /health` e verificar a versão ao abrir em `GET /expedicao/versaoapp`.

Para usar todos os recursos da versão 1.3.0+31, confirme as migrações até a V000055 e atualize todas as instâncias da API antes dos coletores. Consulte os [requisitos por operação](./docs/README.md#antes-de-atualizar-os-coletores) e o [roteiro de validação no Windows](./docs/validacao-windows.md).

Na separação, o F4 exige vínculo prévio do operador com o setor da separação quando o setor é positivo. Para recuperar um carrinho cancelado, use [F11 na tela de separação](./docs/separacao/separacao_estoque_documentation.md#recuperar-carrinho-ou-itens-pelo-f11). A origem pode ser da própria separação ou de outra integralmente cancelada. Confira os itens a recuperar e os excedentes na prévia. Em `AGUARDANDO`, a confirmação inicia a separação e recupera os itens com saldo na mesma operação. Após a confirmação do servidor, confira as sobras e registre a revisão. Para editar um carrinho salvo, use F6.

Na tela de edição, consulte [F7 e F8 por setor](./docs/separacao/f7-f8-por-setor.md) para saber quais leituras entram ou saem do carrinho. O guia inclui um exemplo com dois setores, uma falta e dois carrinhos.

## Executar em desenvolvimento

Com o Flutter para Windows e um SDK Dart compatível com o [pubspec.yaml](./pubspec.yaml), execute na raiz do projeto.

```powershell
flutter pub get
flutter run -d windows
```

Desde a versão 1.2.10+20, **Registrar falta** (F9) está disponível em produção no carrinho de separação. A API precisa aceitar os eventos de falta de estoque.

Para gerar uma versão de teste, siga o [roteiro de build e validação para Windows](./docs/validacao-windows.md).

## Documentação

Implementações por tarefa — [Separação](docs/implementacoes/separacao.md) · [Conferência](docs/implementacoes/conferencia.md) · [Infraestrutura, interface e distribuição](docs/implementacoes/comum.md)

- [Contratos do coletor](./docs/contratos/README.md) — eventos, consultas, paginação, erros e recuperação de conexão.
- [Separação](./docs/separacao/separacao_estoque_documentation.md) e [conferência](./docs/conferencia/README.md) — telas, atalhos e regras por processo.
- [Falta de estoque](./docs/feature/falta-estoque/README.md) — registro, correção do total e cancelamento da ocorrência.
- [Índice de documentação](./docs/README.md) e [orientações para manutenção](./AGENTS.md).
