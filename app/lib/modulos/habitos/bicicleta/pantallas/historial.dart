/// B5 · Historial (6.1, CA-B-07, CA-B-11): salidas, barras de kilómetros por
/// semana **con texto alternativo**, la meta del mes (sin racha semanal) y la
/// nota informativa de progresión (no bloquea y no sale en modo foco).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/componentes/tarjeta_modulo.dart';
import '../../../../diseno/valores_diseno.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/modelos_bici.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

/// Cuántas semanas se muestran.
const semanasDelHistorial = 8;

class _VistaHistorial {
  const _VistaHistorial({
    required this.datos,
    required this.reglas,
    required this.progresion,
    required this.foco,
  });

  final DatosBici datos;
  final dom.ReglasBicicleta reglas;
  final dom.ProgresionBici progresion;
  final bool foco;
}

final _historialProvider = FutureProvider<_VistaHistorial?>((ref) async {
  ref.watch(versionBiciProvider);
  final s = ref.watch(servicioBicicletaProvider);
  if (s == null) return null;
  final d = await s.cargar();
  return _VistaHistorial(
    datos: d,
    reglas: await s.reglasDe(d),
    progresion: await s.progresionDe(d),
    foco: await s.enFoco(),
  );
});

/// Las barras: los kilómetros de cada una de las últimas [semanas] semanas (de
/// lunes a domingo, la actual al final). Una semana sin salida lleva icono y
/// palabra; una omitida por clima o seguridad, también (sin culpa).
List<ui.BarraSalidaVista> barrasDelHistorial(
  List<dom.Salida> salidas,
  DateTime hoy, {
  int semanas = semanasDelHistorial,
}) {
  final lunes = dom.lunesDe(hoy);
  final r = <ui.BarraSalidaVista>[];
  for (var i = semanas - 1; i >= 0; i--) {
    final ini = dom.sumarDias(lunes, -7 * i);
    final fin = dom.sumarDias(ini, 6);
    final de = [
      for (final s in salidas)
        if (!dom.soloDia(s.fecha).isBefore(ini) &&
            !dom.soloDia(s.fecha).isAfter(fin))
          s,
    ];
    final cuentan = de.where((s) => s.cuenta).toList();
    final metros = cuentan.fold<int>(0, (a, s) => a + (s.distanciaM ?? 0));
    final omitida = de.where((s) => !s.cuenta).firstOrNull;
    final estado = cuentan.isNotEmpty
        ? ui.EstadoSemanaBici.conSalida
        : switch (omitida?.motivo) {
            dom.MotivoOmision.clima => ui.EstadoSemanaBici.omitidaPorClima,
            dom.MotivoOmision.seguridad =>
              ui.EstadoSemanaBici.omitidaPorSeguridad,
            _ => ui.EstadoSemanaBici.sinSalida,
          };
    r.add(
      ui.BarraSalidaVista(
        etiqueta: 'Sem. ${ini.day} ${_mes(ini)}',
        valor: metros / 1000,
        valorTexto: cuentan.isEmpty ? '0 km' : kmTexto(metros),
        estado: estado,
        detalleTexto: cuentan.length > 1 ? '${cuentan.length} salidas' : null,
      ),
    );
  }
  return r;
}

String _mes(DateTime f) => const [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
][f.month - 1];

class PantallaHistorial extends ConsumerWidget {
  const PantallaHistorial({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.historial,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<_VistaHistorial?>(
              ref.watch(_historialProvider),
              alReintentar: () => ref.invalidate(_historialProvider),
              listo: (h) => h == null
                  ? const SinPersonaBici()
                  : _Cuerpo(vista: h, servicio: servicio),
            ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.vista, required this.servicio});

  final _VistaHistorial vista;
  final ServicioBicicleta servicio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    final d = vista.datos;
    final avance = dom.avanceMensual(
      salidas: d.salidas,
      mes: servicio.hoy,
      reglas: vista.reglas,
    );
    var clima = 0, seguridad = 0;
    for (final s in d.salidas) {
      if (s.estado != dom.EstadoSalida.omitida) continue;
      if (s.fecha.year != avance.anio || s.fecha.month != avance.mes) continue;
      if (s.motivo == dom.MotivoOmision.clima) clima++;
      if (s.motivo == dom.MotivoOmision.seguridad) seguridad++;
    }
    final recientes = d.salidas.take(12).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ui.MetaMensualBici(
          mesTexto: mesTexto(servicio.hoy),
          hechas: avance.salidas,
          meta: avance.meta,
          omitidasPorClima: clima,
          omitidasPorSeguridad: seguridad,
        ),
        gap,
        ui.BarrasHistorialBici(
          titulo: TextosHabitosBici.kmPorSemana,
          barras: d.salidasQueCuentan.isEmpty
              ? const []
              : barrasDelHistorial(d.salidas, servicio.hoy),
          modoFoco: vista.foco,
          notaProgresionTexto: vista.progresion.mostrarNota
              ? dom.MensajesBici.progresionNota
              : null,
        ),
        gap,
        TarjetaModulo(
          titulo: 'Salidas',
          icono: Icons.directions_bike,
          child: recientes.isEmpty
              ? const Text(TextosHabitosBici.sinSalidas)
              : Column(
                  children: [
                    for (final s in recientes)
                      ListTile(
                        key: ValueKey('bici-salida-${s.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          s.cuenta
                              ? Icons.directions_bike
                              : Icons.remove_circle_outline,
                        ),
                        title: Text(fechaCorta(s.fecha)),
                        subtitle: Text(_resumen(s)),
                        trailing: IconButton(
                          tooltip: TextosHabitosBici.borrarSalida,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await servicio.borrarSalida(s);
                            if (context.mounted) recargarBici(ref);
                          },
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  String _resumen(dom.Salida s) {
    if (!s.cuenta) {
      return switch (s.motivo) {
        dom.MotivoOmision.clima => 'No salió: clima',
        dom.MotivoOmision.seguridad => 'No salió: seguridad',
        _ => 'No salió',
      };
    }
    return [
      if (s.duracionMin != null) dom.duracionTexto(s.duracionMin!),
      if (s.distanciaM != null) kmTexto(s.distanciaM!),
      if (s.esfuerzo != null)
        'esfuerzo ${s.esfuerzo} de 5',
      if (s.estado == dom.EstadoSalida.parcial) 'una parte',
    ].join(' · ');
  }
}
