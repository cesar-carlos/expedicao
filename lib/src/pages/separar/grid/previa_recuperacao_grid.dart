import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_core/theme.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';

import '../../../repository/expedicao_carrinho_percurso/recuperacao_carrinho_repository.dart';

class PreviaRecuperacaoGrid extends StatefulWidget {
  const PreviaRecuperacaoGrid({
    super.key,
    required this.itens,
    required this.nomes,
    this.confirmada = false,
    this.historico = false,
  });

  final List<ItemRecuperacao> itens;
  final bool confirmada, historico;
  final Map<int, String> nomes;

  @override
  State<PreviaRecuperacaoGrid> createState() => _PreviaRecuperacaoGridState();
}

class _PreviaRecuperacaoGridState extends State<PreviaRecuperacaoGrid> {
  // A prévia é imutável durante a confirmação e não compartilha a grade de edição.
  late final _source = _FontePrevia(
    widget.itens,
    widget.nomes,
    widget.confirmada,
  );
  static const _alturaCabecalho = 36.0;
  static const _alturaLinha = 46.0;

  @override
  void dispose() {
    _source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _alturaCabecalho + _alturaLinha * widget.itens.length,
      child: SfDataGridTheme(
        data: const SfDataGridThemeData(headerColor: Color(0xff296581)),
        child: SfDataGrid(
          source: _source,
          headerRowHeight: _alturaCabecalho,
          rowHeight: _alturaLinha,
          isScrollbarAlwaysShown: true,
          highlightRowOnHover: false,
          columnWidthMode: ColumnWidthMode.fill,
          columns: [
            _coluna('Produto'),
            _coluna('UN', largura: 74),
            _coluna('Recuperar', largura: 122, numero: true),
            _coluna('Retirar', largura: 122, numero: true),
            _coluna('Situação', largura: 224),
          ],
        ),
      ),
    );
  }

  GridColumn _coluna(
    String nome, {
    double largura = double.nan,
    bool numero = false,
  }) => GridColumn(
    columnName: nome,
    width: largura,
    minimumWidth: nome == 'Produto' ? 180 : double.nan,
    label: Container(
      alignment: numero ? Alignment.centerRight : Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 10, right: 16),
      child: Text(
        switch (nome) {
          'Recuperar' when widget.confirmada => 'Recuperado',
          'Retirar' when widget.historico => 'Sobra',
          _ => nome,
        },
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

enum _Situacao {
  integral(
    'Recuperar integralmente',
    BootstrapIcons.check_circle_fill,
    Color(0xff196638),
  ),
  parcial(
    'Recuperar parcialmente',
    BootstrapIcons.circle_half,
    Color(0xff8a4200),
    fundo: Color(0xfffff3df),
  ),
  retirar(
    'Retirar integralmente',
    BootstrapIcons.dash_circle_fill,
    Color(0xffa32424),
    fundo: Color(0xffffeded),
  ),
  semAjuste('Sem ajuste', BootstrapIcons.dash_circle, Color(0xff455a64));

  const _Situacao(
    this.texto,
    this.icone,
    this.cor, {
    this.fundo = Colors.white,
  });

  final String texto;
  final IconData icone;
  final Color cor;
  final Color fundo;

  static _Situacao doItem(ItemRecuperacao item) =>
      switch ((item.recuperar != '0.0000', item.retirar != '0.0000')) {
        (true, false) => integral,
        (true, true) => parcial,
        (false, true) => retirar,
        (false, false) => semAjuste,
      };
}

class _FontePrevia extends DataGridSource {
  final bool confirmada;
  _FontePrevia(
    List<ItemRecuperacao> itens,
    Map<int, String> nomes,
    this.confirmada,
  ) : rows = [
        for (final item in itens)
          DataGridRow(
            cells: [
              DataGridCell<String>(
                columnName: 'Produto',
                value: nomes[item.produto] == null
                    ? '${item.produto}'
                    : '${item.produto}  ${nomes[item.produto]}',
              ),
              DataGridCell<String>(columnName: 'UN', value: item.unidade),
              DataGridCell<String>(
                columnName: 'Recuperar',
                value: item.recuperar,
              ),
              DataGridCell<String>(columnName: 'Retirar', value: item.retirar),
              DataGridCell<_Situacao>(
                columnName: 'Situação',
                value: _Situacao.doItem(item),
              ),
            ],
          ),
      ];

  @override
  final List<DataGridRow> rows;

  static String _numero(String valor) =>
      valor.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');

  @override
  DataGridRowAdapter buildRow(DataGridRow row) {
    final dados = row.getCells();
    final situacao = dados.last.value as _Situacao;
    return DataGridRowAdapter(
      color: situacao.fundo,
      cells: [
        for (final celula in dados)
          if (celula.columnName == 'Situação')
            _situacao(situacao)
          else
            _celula(celula, situacao),
      ],
    );
  }

  Widget _situacao(_Situacao situacao) => Padding(
    padding: const EdgeInsets.only(left: 10, right: 16),
    child: Row(
      children: [
        Icon(situacao.icone, color: situacao.cor, size: 16),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            !confirmada
                ? situacao.texto
                : switch (situacao) {
                    _Situacao.integral => 'Recuperado integralmente',
                    _Situacao.parcial => 'Recuperado parcialmente',
                    _Situacao.retirar => 'Sobra integral',
                    _Situacao.semAjuste => 'Sem ajuste',
                  },
            style: TextStyle(
              color: situacao.cor,
              fontWeight: FontWeight.w600,
              fontSize: 14,
              height: 1.25,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _celula(DataGridCell celula, _Situacao situacao) {
    final destaque =
        celula.columnName == 'Retirar' &&
        (situacao == _Situacao.parcial || situacao == _Situacao.retirar);
    final bruto = celula.value as String;
    final numero =
        celula.columnName == 'Recuperar' || celula.columnName == 'Retirar';
    final texto = numero ? _numero(bruto) : bruto;
    final valor = Text(
      texto,
      maxLines: numero ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        height: 1.25,
        fontWeight: destaque ? FontWeight.w600 : FontWeight.normal,
        color: destaque ? situacao.cor : Colors.black87,
      ),
    );
    return Container(
      alignment: numero ? Alignment.centerRight : Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 10, right: 16),
      child: Tooltip(
        message: texto,
        child: numero ? FittedBox(fit: BoxFit.scaleDown, child: valor) : valor,
      ),
    );
  }
}
