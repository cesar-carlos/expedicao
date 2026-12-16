# Coletor de expedição Data7

Aplicativo Flutter para Windows usado na separação e na conferência de estoque por carrinho. O coletor consulta documentos, registra bipagens e acompanha mudanças de situação via Socket.IO. A configuração da API usa `GET /health` para testar a conexão.

**Esta revisão exige o servidor com a migração V000028 aplicada na base atendida.** Para distribuir, pause a operação, atualize o servidor e depois os dois coletores. Valide a integração antes de liberar a separação. O instalador original 1.1.40 cobre o cancelamento integral, mas é anterior à versão de edição e aos lotes por setor.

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

- [Contratos do coletor](./docs/contratos/README.md) — eventos, consultas, paginação, erros e recuperação de conexão.
- [Separação](./docs/separacao/separacao_estoque_documentation.md) e [conferência](./docs/conferencia/README.md) — telas, atalhos e regras por processo.
- [Falta de estoque](./docs/feature/falta-estoque/README.md) — registro, correção do total e cancelamento da ocorrência.
- [Índice de documentação](./docs/README.md) e [orientações para manutenção](./AGENTS.md).
