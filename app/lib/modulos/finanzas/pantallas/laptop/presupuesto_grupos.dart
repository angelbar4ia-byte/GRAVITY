/// Compromisos fijos agrupados en cinco grupos con sus tres totales (spec 3.1):
/// **cada semana**, **al mes (promedio)** y **en {mes}** (lo que cae de verdad).
/// En lugar de una tabla, cada grupo es una tarjeta con sus cifras rotuladas,
/// así con 360 dp y letra al 200 % nada se recorta.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';

import '../comunes.dart';

class GruposDeCompromisos extends StatelessWidget {
  const GruposDeCompromisos({
    super.key,
    required this.grupos,
    required this.mes,
    this.alEditar,
  });

  final List<TotalDeGrupo> grupos;

  /// Mes de la tercera cifra (por ejemplo «octubre»).
  final String mes;

  /// Si se pasa, tocar un compromiso lo abre para editar (solo quien edita).
  final void Function(Compromiso)? alEditar;

  @override
  Widget build(BuildContext context) {
    if (grupos.isEmpty) {
      return const Text(
        'Aún no hay compromisos fijos.',
        key: ValueKey('grupos-vacio'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in grupos)
          Semantics(
            container: true,
            label: 'Grupo ${g.grupo.etiqueta}',
            child: Container(
              key: ValueKey('grupo-${g.grupo.clave}'),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.grupo.etiqueta,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 16,
                    children: [
                      DatoConMonto('Cada semana', g.semanal),
                      DatoConMonto('Al mes (promedio)', g.mensualPromedio),
                      if (g.enElMes != null)
                        DatoConMonto('En $mes', g.enElMes!),
                    ],
                  ),
                  if (g.sinFecha.isNotEmpty)
                    Text(
                      '${g.sinFecha.length} sin fecha de pago: no suman en '
                      'el mes.',
                    ),
                  for (final c in g.compromisos)
                    InkWell(
                      key: ValueKey('grupo-compromiso-${c.id}'),
                      onTap: alEditar == null ? null : () => alEditar!(c),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(c.nombre),
                              Monto(c.monto),
                              Text(nombreFrecuencia(c.frecuencia)),
                              if (c.tipo == TipoCompromiso.reserva)
                                const Text('· reserva'),
                              if (alEditar != null)
                                const Icon(Icons.edit_outlined, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
