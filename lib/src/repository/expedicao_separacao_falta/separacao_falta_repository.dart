import 'dart:io';

import '../../service/pendencia_leitura.dart';

import 'package:get/get.dart';

import 'package:app_expedicao/src/app/app_error.dart';
import 'package:app_expedicao/src/app/app_socket_config.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_contexto_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_correcao_model.dart';
import 'package:app_expedicao/src/model/expedicao_separacao_falta_registro_model.dart';
import 'package:app_expedicao/src/model/pagination/query_builder.dart';

class SeparacaoFaltaRepository {
  final AppSocketConfig? _socket;

  final Directory? diretorio;
  SeparacaoFaltaRepository({this._socket, this.diretorio});

  AppSocketConfig get socket => _socket ?? Get.find<AppSocketConfig>();

  Future<ExpedicaoSeparacaoFaltaContextoModel> consultar(
    QueryBuilder queryBuilder,
  ) async {
    final rows = await socket.queryMapped(
      eventSuffix: 'separacao.falta.contexto',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoSeparacaoFaltaContextoModel.fromJson,
    );
    if (rows.isEmpty) {
      throw AppError('[NOT_FOUND] Contexto da falta não retornou dados.');
    }
    if (rows.length != 1) {
      throw AppError('[INVALID_PAYLOAD] Contexto da falta ambíguo.');
    }
    return rows.single;
  }

  Future<ExpedicaoSeparacaoFaltaCorrecaoContextoModel> consultarCorrecao(
    QueryBuilder queryBuilder,
  ) async {
    final rows = await socket.queryMapped(
      eventSuffix: 'separacao.falta.correcao.contexto',
      queryBuilder: queryBuilder,
      fromJson: ExpedicaoSeparacaoFaltaCorrecaoContextoModel.fromJson,
    );
    if (rows.isEmpty) {
      throw AppError(
        '[NOT_FOUND] Contexto da correção da falta não retornou dados.',
      );
    }
    if (rows.length != 1) {
      throw AppError(
        '[INVALID_PAYLOAD] Contexto da correção retornou mais de uma linha.',
      );
    }
    return rows.single;
  }

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> registrar(
    ExpedicaoSeparacaoFaltaRegistroModel comando,
  ) => _executar(PendenciaLeitura.registrar, comando.toJson());

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> corrigir(
    ExpedicaoSeparacaoFaltaCorrecaoModel comando,
  ) => _executar(PendenciaLeitura.corrigir, comando.toJson());

  Future<ExpedicaoSeparacaoFaltaRegistroResultadoModel> _executar(
    String canal,
    Map<String, dynamic> dados,
  ) =>
      PendenciaLeitura(
        socket,
        dados['CodEmpresa'],
        dados['CodSepararEstoque'],
        dados['CodUsuario'],
        diretorio: diretorio,
      ).executar(canal, dados, (linha) async {
        if (linha['CodEmpresa'] != dados['CodEmpresa'] ||
            linha['CodSepararEstoque'] != dados['CodSepararEstoque'] ||
            linha['Item'] != dados['Item'] ||
            linha['Operacao']?.toString().toLowerCase() !=
                dados['Operacao'].toString().toLowerCase() ||
            linha['Falta'] != dados['Total'] ||
            linha['Ocorrencia'] is! String ||
            (linha['Ocorrencia'] as String).trim().isEmpty ||
            (canal == PendenciaLeitura.corrigir &&
                linha['Ocorrencia'].toLowerCase() !=
                    dados['Ocorrencia'].toLowerCase())) {
          throw AppError(
            'Confirmação da falta divergente. Confira a separação.',
          );
        }
        return ExpedicaoSeparacaoFaltaRegistroResultadoModel.fromJson(linha);
      });
}
