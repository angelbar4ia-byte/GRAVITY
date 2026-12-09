/// Campo de un importe **con signo** (el límite disponible de un estado de
/// cuenta puede salir negativo: la tarjeta pasada del límite). Acepta `-120.00`,
/// `(120.00)` y `1,234.56`; rechaza lo ambiguo (`1.234,56`).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show importeConSigno;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CampoImporteConSigno extends StatelessWidget {
  const CampoImporteConSigno({
    super.key,
    required this.controlador,
    required this.etiqueta,
    this.ayuda,
    this.obligatorio = true,
    this.alCambiar,
  });

  final TextEditingController controlador;
  final String etiqueta;
  final String? ayuda;
  final bool obligatorio;
  final ValueChanged<String>? alCambiar;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controlador,
    onChanged: alCambiar,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[\d.,$ ()\-]')),
    ],
    decoration: InputDecoration(
      labelText: etiqueta,
      prefixText: r'$ ',
      helperText: ayuda ?? 'Si es negativo, escribe el signo menos.',
      helperMaxLines: 2,
    ),
    validator: (v) {
      if ((v ?? '').trim().isEmpty) {
        return obligatorio ? 'Escribe el importe' : null;
      }
      return importeConSigno(v!) == null ? 'Importe no válido' : null;
    },
  );
}
