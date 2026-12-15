import 'finalizar_separacao_test.dart' show cenario;

// Cada cenário inicializa o socket permanente dos listeners em seu isolate.
void main() => cenario(semAviso: true);
