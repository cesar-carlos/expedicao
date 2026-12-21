import 'dart:io';

import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_socket_recovery_test.dart' show MemorySocket;

class SocketRetomada extends AppSocketConfig {
  @override
  final Directory diretorioPendencias;
  @override
  String get servidor => 'http://teste:7777';
  SocketRetomada(MemorySocket socket, {Directory? diretorio})
    : diretorioPendencias =
          diretorio ?? Directory.systemTemp.createTempSync('retomada-co-'),
      super(socketFactory: (_, _) => socket) {
    if (diretorio == null) {
      addTearDown(() => diretorioPendencias.deleteSync(recursive: true));
    }
  }
}
