# Coletor de expedição Data7

Aplicativo Flutter para Windows usado na separação e na conferência de estoque por carrinho. O coletor consulta documentos, registra bipagens e acompanha mudanças de situação via Socket.IO. A configuração da API usa `GET /health` para testar a conexão.

**Antes de instalar o desktop 1.2.11+21, atualize o servidor.** O [cancelamento integral do carrinho](./docs/feature/falta-estoque/implementacao.md#cancelamento-com-controle-de-versão) exige o evento `separacao.carrinho.cancelar`, inclusive em carrinhos sem faltas. Use o servidor 1.1.40 ou uma versão posterior compatível. O instalador 1.1.39 não inclui esse evento. A lixeira individual exige `VersaoQuebra` no contexto de correção.

**Para distribuir esta revisão**, confirme que o servidor oferece [salvamento transacional do carrinho](./docs/contratos/salvamento-carrinho.md). O evento `separacao.carrinho.salvar` foi implementado depois da 1.1.40. O instalador original dessa versão não basta para o F12 desta revisão.

## Executar em desenvolvimento

Com o Flutter para Windows e um SDK Dart compatível com o [pubspec.yaml](./pubspec.yaml), execute na raiz do projeto.

```powershell
flutter pub get
flutter run -d windows
```

Desde a versão 1.2.10+20, **Registrar falta** (F9) está disponível em produção no carrinho de separação. A API precisa aceitar os eventos de falta de estoque.

Para gerar uma versão de teste, siga o [roteiro de build e validação para Windows](./docs/validacao-windows.md).

## Documentação

- [Contratos do coletor](./docs/contratos/README.md) — eventos, consultas, paginação, erros e recuperação de conexão.
- [Separação](./docs/separacao/separacao_estoque_documentation.md) e [conferência](./docs/conferencia/README.md) — telas, atalhos e regras por processo.
- [Falta de estoque](./docs/feature/falta-estoque/README.md) — registro, correção do total e cancelamento da ocorrência.
- [Índice de documentação](./docs/README.md) e [orientações para manutenção](./AGENTS.md).
