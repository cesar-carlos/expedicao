import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'package:app_expedicao/src/app/app_helper.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/usuario_consulta.dart';

/// Log de diagnóstico do bind de setor (processo × consulta do usuário × itens).
abstract class AppSetorLog {
  static const tag = 'SETOR';

  static String resumoProcesso({
    required String fonte,
    required int codProcessoExecutavel,
    required int codUsuario,
    required String nomeUsuario,
    required String origem,
    required int? processoCodSetorEstoque,
    required int? processoCodSetorConferencia,
    int? consultaCodSetorEstoque,
    String? consultaDescricaoSetorEstoque,
    int? consultaCodSetorConferencia,
    String? consultaDescricaoSetorConferencia,
    bool temConsulta = false,
  }) {
    final bindSeparacao = AppHelper.setorDefinido(processoCodSetorEstoque);
    final bindConferencia = AppHelper.setorDefinido(
      processoCodSetorConferencia,
    );
    final divergeEstoque =
        temConsulta && processoCodSetorEstoque != consultaCodSetorEstoque;
    final divergeConferencia =
        temConsulta &&
        processoCodSetorConferencia != consultaCodSetorConferencia;

    return 'fonte=$fonte processo=$codProcessoExecutavel origem=$origem '
        'usuario=$codUsuario ($nomeUsuario) '
        'processo.codSetorEstoque=${_setor(processoCodSetorEstoque)} '
        'processo.codSetorConferencia=${_setor(processoCodSetorConferencia)} '
        'bindSeparacao=${bindSeparacao ? 'sim' : 'nao'} '
        'bindConferencia=${bindConferencia ? 'sim' : 'nao'} '
        'consulta.codSetorEstoque=${_setor(consultaCodSetorEstoque)}'
        '${_descricao(consultaDescricaoSetorEstoque)} '
        'consulta.codSetorConferencia=${_setor(consultaCodSetorConferencia)}'
        '${_descricao(consultaDescricaoSetorConferencia)}'
        '${divergeEstoque ? ' DIVERGE_ESTOQUE' : ''}'
        '${divergeConferencia ? ' DIVERGE_CONFERENCIA' : ''}';
  }

  static String resumoGrade({
    required int? setorUsuario,
    required List<ExpedicaoSepararItemConsultaModel> itens,
  }) {
    final bind = AppHelper.setorDefinido(setorUsuario);
    var bloqueados = 0;
    final setores = <String>{};
    for (final item in itens) {
      if (!AppHelper.setorPermitido(setorUsuario, item.codSetorEstoque)) {
        bloqueados++;
      }
      final nome = item.nomeSetorEstoque?.trim();
      setores.add(
        '${_setor(item.codSetorEstoque)}'
        '${nome == null || nome.isEmpty ? '' : ':$nome'}',
      );
    }
    return 'grade setorUsuario=${_setor(setorUsuario)} '
        'bind=${bind ? 'sim' : 'nao'} '
        'itens=${itens.length} bloqueados=$bloqueados '
        'setoresItem=${setores.isEmpty ? '-' : setores.join(',')}';
  }

  static String dumpUsuario(UsuarioConsultaMoldel usuario) {
    return 'USUARIO ${usuario.toJson()}';
  }

  static String dumpProcesso(ProcessoExecutavelModel processo) {
    return 'PROCESSO ${processo.toJson()}';
  }

  static void processo({
    required String fonte,
    required ProcessoExecutavelModel processo,
  }) {
    _write(
      resumoProcesso(
        fonte: fonte,
        codProcessoExecutavel: processo.codProcessoExecutavel,
        codUsuario: processo.codUsuario,
        nomeUsuario: processo.nomeUsuario,
        origem: processo.origem,
        processoCodSetorEstoque: processo.codSetorEstoque,
        processoCodSetorConferencia: processo.codSetorConferencia,
      ),
    );
    _write(dumpProcesso(processo));
  }

  static void processoEUsuario({
    required String fonte,
    required ProcessoExecutavelModel processo,
    required UsuarioConsultaMoldel usuario,
  }) {
    _write(
      resumoProcesso(
        fonte: fonte,
        codProcessoExecutavel: processo.codProcessoExecutavel,
        codUsuario: processo.codUsuario,
        nomeUsuario: processo.nomeUsuario,
        origem: processo.origem,
        processoCodSetorEstoque: processo.codSetorEstoque,
        processoCodSetorConferencia: processo.codSetorConferencia,
        consultaCodSetorEstoque: usuario.codSetorEstoque,
        consultaDescricaoSetorEstoque: usuario.descricaoSetorEstoque,
        consultaCodSetorConferencia: usuario.codSetorConferencia,
        consultaDescricaoSetorConferencia: usuario.descricaoSetorConferencia,
        temConsulta: true,
      ),
    );
    _write(dumpProcesso(processo));
    _write(dumpUsuario(usuario));
  }

  static void gradeSeparacao({
    required int? setorUsuario,
    required List<ExpedicaoSepararItemConsultaModel> itens,
  }) {
    _write(resumoGrade(setorUsuario: setorUsuario, itens: itens));
  }

  static String _setor(int? setor) => setor == null ? 'null' : '$setor';

  static String _descricao(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? '' : '($text)';
  }

  static void _write(String message) {
    final line = '[$tag] $message';
    debugPrint(line);
    developer.log(line, name: tag);
  }
}
