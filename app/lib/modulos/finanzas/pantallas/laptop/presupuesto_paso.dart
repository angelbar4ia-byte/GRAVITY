/// Tarjeta de cada paso de Armar (spec 5.2): título numerado, chip con icono y
/// texto («Listo», «Falta», «Revisa» u «Opcional»), su total y sus hijos. El
/// estado nunca se dice solo con color.
library;

import 'package:flutter/material.dart';

import '../../../../diseno/diseno.dart';
import '../../estado/presupuesto_armar.dart';
import '../comunes.dart';

// ---------------------------------------------------------- tarjeta de paso

class ChipDePaso extends StatelessWidget {
  const ChipDePaso(this.paso, {super.key});

  final PasoDeArmar paso;

  @override
  Widget build(BuildContext context) {
    final (icono, estado) = switch (paso.estado) {
      EstadoDePaso.listo => (Icons.check_circle_outline, EstadoSemaforo.verde),
      EstadoDePaso.falta => (Icons.error_outline, EstadoSemaforo.rojo),
      EstadoDePaso.revisa => (
        Icons.warning_amber_rounded,
        EstadoSemaforo.ambar,
      ),
      EstadoDePaso.opcional => (
        Icons.remove_circle_outline,
        EstadoSemaforo.ambar,
      ),
    };
    final v = ValoresDiseno.de(context);
    final color = paso.estado == EstadoDePaso.opcional
        ? v.textoTenue
        : estado.color(v);
    return Row(
      key: ValueKey('armar-chip-${paso.clave.name}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            paso.estado.texto,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class TarjetaDePaso extends StatelessWidget {
  const TarjetaDePaso({
    super.key,
    required this.paso,
    required this.hijos,
    this.total,
    this.etiquetaTotal,
  });

  final PasoDeArmar paso;
  final List<Widget> hijos;
  final int? total;
  final String? etiquetaTotal;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: paso.etiquetaSemantica,
    child: TarjetaModulo(
      key: ValueKey('armar-paso-${paso.clave.name}'),
      titulo: '${paso.clave.numero}. ${paso.clave.titulo}',
      accion: ChipDePaso(paso),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (total != null)
            DatoConMonto(etiquetaTotal ?? 'Por semana', total!),
          if (paso.nota != null && paso.estado != EstadoDePaso.listo)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                paso.nota!,
                key: ValueKey('armar-nota-${paso.clave.name}'),
              ),
            ),
          ...hijos,
        ],
      ),
    ),
  );
}

ButtonStyle get botonMin48 =>
    TextButton.styleFrom(minimumSize: const Size(48, 48));

