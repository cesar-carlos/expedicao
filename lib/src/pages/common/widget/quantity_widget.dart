import 'package:material_ui/material_ui.dart';

import 'package:number_text_input_formatter/number_text_input_formatter.dart';

class QuantityWidget extends StatelessWidget {
  final int casasDecimais;
  final bool viewMode;
  final TextInputAction textInputAction;

  final FocusNode qtdFocusNode;
  final TextEditingController qtdController;
  final Function(String value) onSubmittedQtd;

  const QuantityWidget({
    super.key,
    this.casasDecimais = 3,
    required this.viewMode,
    required this.qtdController,
    required this.qtdFocusNode,
    required this.onSubmittedQtd,
    this.textInputAction = TextInputAction.done,
  });

  @override
  Widget build(BuildContext context) {
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(5)),
      borderSide: BorderSide(color: Colors.black38),
    );

    return SizedBox(
      width: double.infinity,
      child: TextField(
        enabled: viewMode,
        cursorHeight: 22,
        controller: qtdController,
        focusNode: qtdFocusNode,
        onSubmitted: onSubmittedQtd,
        textInputAction: textInputAction,
        keyboardType: TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          // Em SE, F9 e CO, validar o texto integral na confirmação. O formatador
          // descartaria silenciosamente dígitos excedentes ao colar.
          if (casasDecimais != 4)
            NumberTextInputFormatter(
              integerDigits: 10,
              decimalDigits: casasDecimais,
              decimalSeparator: ',',
              groupDigits: 3,
              groupSeparator: '.',
              allowNegative: false,
              overrideDecimalPoint: true,
              insertDecimalPoint: false,
              insertDecimalDigits: true,
            ),
        ],
        textAlign: TextAlign.right,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.only(left: 10, right: 10),
          border: outline,
          enabledBorder: outline,
          disabledBorder: outline,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(5)),
            borderSide: BorderSide(color: Colors.black87),
          ),
          labelText: 'Quantidade',
          labelStyle: TextStyle(fontSize: 12, color: Colors.black87),
        ),
      ),
    );
  }
}
