import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../app/app_error.dart';
import '../app/app_socket_config.dart';
import '../model/cancelamento_quebra.dart';
import 'cobertura_leitura.dart';
import 'pendencia_carrinho.dart';

/// A lixeira não aceita replay. A consulta comprova o estado da ocorrência,
/// sem identificar qual sessão a cancelou.
class PendenciaExclusaoQE {
  final AppSocketConfig socket;
  final int empresa, documento, usuario, setor;
  final String servidor;
  final ArquivoPendencia arquivo;

  PendenciaExclusaoQE(
    this.socket,
    this.empresa,
    this.documento,
    this.usuario,
    this.setor, {
    Directory? diretorio,
  }) : servidor = socket.servidor,
       arquivo = ArquivoPendencia.base(
         socket.servidor,
         empresa,
         documento,
         usuario,
         diretorio,
       );

  Never _falha() => throw AppError(
    'Exclusão da falta sem comprovação. Confira a ocorrência e o carrinho com a supervisão. Não repita a exclusão.',
  );

  void _validar(Map<String, dynamic> d) {
    if (socket.servidor != servidor ||
        d.length != 10 ||
        d['CodEmpresa'] != empresa ||
        d['CodSepararEstoque'] != documento ||
        d['CodUsuario'] != usuario ||
        d['CodSetorEstoqueUsuario'] != setor ||
        setor < 0 ||
        setor > 2147483647 ||
        d['CodSetorEstoqueUsuario'] is! int ||
        [
          'CodEmpresa',
          'CodSepararEstoque',
          'CodUsuario',
          'CodCarrinho',
          'CodCarrinhoPercurso',
        ].any((k) => d[k] is! int || d[k] <= 0 || d[k] > 2147483647) ||
        ['Item', 'ItemMarca', 'ItemCarrinhoPercurso'].any(
          (k) =>
              d[k] is! String ||
              d[k] == '00000' ||
              !RegExp(r'^\d{5}$').hasMatch(d[k]),
        ) ||
        d['Ocorrencia'] is! String ||
        !RegExp(
          r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$',
          caseSensitive: false,
        ).hasMatch(d['Ocorrencia'])) {
      _falha();
    }
  }

  String _registro(Map<String, dynamic> d) {
    final dados = {'Servidor': servidor, 'Chave': d};
    return jsonEncode({
      ...dados,
      'Hash': sha256.convert(utf8.encode(jsonEncode(dados))).toString(),
    });
  }

  void agendar() {
    if (arquivo.exclusaoQE.existsSync()) {
      socket.recovery.requireCheck(
        () => arquivo.exclusivo(() async {
          final f = arquivo.exclusaoQE;
          if (!await f.exists()) return;
          final texto = await f.readAsString();
          final d = jsonDecode(texto)['Chave'] as Map<String, dynamic>;
          _validar(d);
          if (texto != _registro(d)) _falha();
          await _provar(d);
          socket.recovery.registrarResultadoLote(
            'Ocorrência cancelada e falta zerada. Confira a grade. Nenhuma exclusão foi repetida.',
          );
        }),
      );
    }
  }

  Future<void> _provar(Map<String, dynamic> d) async {
    final sessao = socket.sessionId;
    final revisao = socket.recovery.revision;
    final resposta = await socket.request(
      eventSuffix: 'separacao.falta.exclusao.consulta',
      payload: {
        'Where': [
          for (final e in d.entries) {'key': e.key, 'value': e.value},
        ],
      },
    );
    final dados = resposta['Data'];
    final r = dados is List ? dados.singleOrNull : null;
    if (r is! Map ||
        r.length != 12 ||
        r['Cancelada'] != true ||
        r['Falta'] != '0.0000' ||
        d.entries.any((e) {
          final v = r[e.key];
          if (e.key == 'Ocorrencia') {
            return v is! String || v.toLowerCase() != e.value.toLowerCase();
          }
          return v != e.value || (e.value is int && v is! int);
        })) {
      _falha();
    }
    final saldo = await CoberturaLeitura(
      socket,
      setor,
    ).conferir(d, atualizar: socket.recovery.relerGrades);
    if (saldo['QuantidadeFaltaEstoque'] != '0.0000' ||
        sessao == null ||
        sessao != socket.sessionId ||
        socket.servidor != servidor ||
        revisao != socket.recovery.revision ||
        !socket.recovery.canRead()) {
      _falha();
    }
    socket.recovery.conferirSaldo(saldo);
    await arquivo.exclusaoQE.delete();
  }

  Future<void> executar(
    CancelamentoQuebra falta,
    Future<void> Function() enviar,
  ) => arquivo.exclusivo(() async {
    final c = falta.contexto;
    final d = <String, dynamic>{
      'CodEmpresa': c.codEmpresa,
      'CodSepararEstoque': c.codSepararEstoque,
      'Item': c.item,
      'CodUsuario': falta.marca.codSeparador,
      'CodSetorEstoqueUsuario': setor,
      'Ocorrencia': c.ocorrencia,
      'ItemMarca': c.itemMarca,
      'CodCarrinho': c.codCarrinho,
      'CodCarrinhoPercurso': c.codCarrinhoPercurso,
      'ItemCarrinhoPercurso': c.itemCarrinhoPercurso,
    };
    _validar(d);
    final f = arquivo.exclusaoQE;
    if (f.existsSync() ||
        arquivo.temLote ||
        arquivo.temCarrinho ||
        arquivo.leitura.existsSync() ||
        arquivo.temRecuperacao) {
      agendar();
      _falha();
    }
    final sessao = socket.sessionId;
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(_registro(d), flush: true);
    await tmp.rename(f.path);
    try {
      await socket.recovery.monitorMutation(
        () async {
          if (sessao == null ||
              sessao != socket.sessionId ||
              servidor != socket.servidor) {
            _falha();
          }
          await enviar();
        },
        onRejected: () async {
          await f.delete();
        },
        reconcile: () async {},
      );
      await _provar(d);
    } finally {
      agendar();
    }
  });
}
