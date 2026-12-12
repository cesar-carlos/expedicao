# Coletor de expedição Data7

Aplicativo Flutter para Windows usado na separação e na conferência de estoque por carrinho. O coletor consulta documentos, registra bipagens e acompanha mudanças de situação via Socket.IO. A configuração da API usa `GET /health` para testar a conexão.

## Executar em desenvolvimento

Com o Flutter para Windows e um SDK Dart compatível com o [pubspec.yaml](./pubspec.yaml), execute na raiz do projeto.

```powershell
flutter pub get
flutter run -d windows
```

O F9 de falta de estoque está habilitado em debug. Nas demais compilações, `--dart-define=FALTA_ESTOQUE_TESTE=true` é reservado a testes. A distribuição ao cliente mantém o recurso desabilitado.

Para gerar uma versão de teste, siga o [roteiro de build e validação para Windows](./docs/validacao-windows.md).

## Documentação

- [Contratos do coletor](./docs/contratos/README.md) — eventos, consultas, paginação, erros e recuperação de conexão.
- [Separação](./docs/separacao/separacao_estoque_documentation.md) e [conferência](./docs/conferencia/README.md) — telas, atalhos e regras por processo.
- [Falta de estoque](./docs/feature/falta-estoque/README.md) — registro, correção do total e cancelamento da ocorrência.
- [Índice de documentação](./docs/README.md) e [orientações para manutenção](./AGENTS.md).
