import 'package:flutter_test/flutter_test.dart';

import 'package:app_expedicao/src/app/app_setor_log.dart';
import 'package:app_expedicao/src/model/expedicao_separar_item_consulta_model.dart';
import 'package:app_expedicao/src/model/processo_executavel_model.dart';
import 'package:app_expedicao/src/model/usuario_consulta.dart';

void main() {
  group('AppSetorLog.resumoProcesso', () {
    test('mostra null e bind inativo quando o processo não tem setor', () {
      final texto = AppSetorLog.resumoProcesso(
        fonte: 'argumentos',
        codProcessoExecutavel: 10,
        codUsuario: 1,
        nomeUsuario: 'Administrador',
        origem: 'SE',
        processoCodSetorEstoque: null,
        processoCodSetorConferencia: 1,
        consultaCodSetorEstoque: null,
        consultaCodSetorConferencia: 1,
        consultaDescricaoSetorConferencia: 'CONFERENCIA',
        temConsulta: true,
      );

      expect(texto, contains('fonte=argumentos'));
      expect(texto, contains('processo.codSetorEstoque=null'));
      expect(texto, contains('bindSeparacao=nao'));
      expect(texto, contains('bindConferencia=sim'));
      expect(texto, contains('consulta.codSetorConferencia=1(CONFERENCIA)'));
      expect(texto, isNot(contains('DIVERGE_ESTOQUE')));
    });

    test('marca DIVERGE_ESTOQUE quando processo e consulta diferem', () {
      final texto = AppSetorLog.resumoProcesso(
        fonte: 'processo.executavel.select',
        codProcessoExecutavel: 10,
        codUsuario: 1,
        nomeUsuario: 'Administrador',
        origem: 'SE',
        processoCodSetorEstoque: 5,
        processoCodSetorConferencia: 1,
        consultaCodSetorEstoque: null,
        consultaCodSetorConferencia: 1,
        temConsulta: true,
      );

      expect(texto, contains('processo.codSetorEstoque=5'));
      expect(texto, contains('consulta.codSetorEstoque=null'));
      expect(texto, contains('bindSeparacao=sim'));
      expect(texto, contains('DIVERGE_ESTOQUE'));
    });
  });

  group('AppSetorLog.resumoGrade', () {
    test('conta bloqueados quando o setor do processo diverge do item', () {
      final texto = AppSetorLog.resumoGrade(
        setorUsuario: 5,
        itens: [
          _item(setor: 2, nome: 'COMPRA'),
          _item(setor: 2, nome: 'COMPRA'),
        ],
      );

      expect(texto, contains('setorUsuario=5'));
      expect(texto, contains('bind=sim'));
      expect(texto, contains('itens=2'));
      expect(texto, contains('bloqueados=2'));
      expect(texto, contains('2:COMPRA'));
    });

    test('não bloqueia quando o setor do processo é nulo', () {
      final texto = AppSetorLog.resumoGrade(
        setorUsuario: null,
        itens: [_item(setor: 2, nome: 'COMPRA')],
      );

      expect(texto, contains('setorUsuario=null'));
      expect(texto, contains('bind=nao'));
      expect(texto, contains('bloqueados=0'));
    });
  });

  group('AppSetorLog.dump', () {
    test('dumpUsuario inclui todos os campos carregados da consulta', () {
      final texto = AppSetorLog.dumpUsuario(
        UsuarioConsultaMoldel(
          codEmpresa: 1,
          codUsuario: 1,
          nomeUsuario: 'Administrador',
          ativo: 'S',
          nomeCaixaOperador: 'CAIXA 1',
          codLocalArmazenagem: 3,
          nomeLocalArmazenagem: 'DEPOSITO',
          codSetorEstoque: null,
          descricaoSetorEstoque: null,
          permiteSepararForaSequencia: 'N',
          visualizaTodasSeparacoes: 'S',
          codSetorConferencia: 1,
          descricaoSetorConferencia: 'CONFERENCIA',
          permiteConferirForaSequencia: 'N',
          visualizaTodasConferencias: 'S',
          salvaCarrinhoOutroUsuario: 'N',
          editaCarrinhoOutroUsuario: 'N',
          excluiCarrinhoOutroUsuario: 'N',
        ),
      );

      expect(texto, startsWith('USUARIO '));
      expect(texto, contains('CodUsuario: 1'));
      expect(texto, contains('NomeUsuario: Administrador'));
      expect(texto, contains('CodSetorEstoque: null'));
      expect(texto, contains('CodSetorConferencia: 1'));
      expect(texto, contains('NomeCaixaOperador: CAIXA 1'));
      expect(texto, contains('CodLocalArmazenagem: 3'));
      expect(texto, contains('VisualizaTodasSeparacoes: S'));
    });

    test('dumpProcesso inclui os setores do processo', () {
      final texto = AppSetorLog.dumpProcesso(
        ProcessoExecutavelModel.empty().copyWith(
          codProcessoExecutavel: 10,
          codUsuario: 1,
          nomeUsuario: 'Administrador',
          origem: 'SE',
          codSetorEstoque: 5,
          codSetorConferencia: 1,
        ),
      );

      expect(texto, startsWith('PROCESSO '));
      expect(texto, contains('CodProcessoExecutavel: 10'));
      expect(texto, contains('CodSetorEstoque: 5'));
      expect(texto, contains('CodSetorConferencia: 1'));
    });
  });
}

ExpedicaoSepararItemConsultaModel _item({int? setor, String? nome}) {
  return ExpedicaoSepararItemConsultaModel(
    codEmpresa: 1,
    codSepararEstoque: 1,
    item: '00001',
    origem: 'VD',
    codOrigem: 1,
    itemOrigem: '00001',
    codProduto: 122,
    nomeProduto: 'FILTRO',
    ativo: 'S',
    codTipoProduto: 'PA',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'UNIDADE',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'GRUPO',
    codMarca: 1,
    nomeMarca: 'MARCA',
    codSetorEstoque: setor,
    nomeSetorEstoque: nome,
    ncm: '00000000',
    codigoBarras: '',
    codigoBarras2: '',
    codigoReferencia: '',
    codigoFornecedor: '',
    codigoFabricante: '',
    codigoOriginal: '',
    endereco: '',
    enderecoDescricao: '',
    codLocalArmazenagem: 1,
    nomeLocaArmazenagem: 'Local',
    quantidade: 1,
    quantidadeInterna: 1,
    quantidadeExterna: 0,
    quantidadeSeparacao: 0,
  );
}
