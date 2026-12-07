/// B7 · Mi bici y mantenimiento (4.8, F-B7; CA-B-05, CA-B-06): bicicletas, el
/// odómetro **calculado** (última lectura o kilómetros iniciales más las salidas
/// que cuentan; una `omitida` no suma), las tareas con su intervalo y *Hecho* en
/// dos toques.
///
/// **Sin registro no es «vencida»** (sin culpa) y nada bloquea. Los intervalos
/// son un punto de partida `borrador`: «Confirma los intervalos con el manual de
/// tu bici o con tu taller.»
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
import 'hoy_bici.dart' show nombreTipoBici;
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

class PantallaMiBici extends ConsumerWidget {
  const PantallaMiBici({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.miBici,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<DatosBici?>(
              ref.watch(datosBiciProvider),
              alReintentar: () => ref.invalidate(datosBiciProvider),
              listo: (d) => d == null
                  ? const SinPersonaBici()
                  : _Cuerpo(datos: d, servicio: servicio),
            ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.datos, required this.servicio});

  final DatosBici datos;
  final ServicioBicicleta servicio;

  Future<void> _seguro(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() hacer,
  ) async {
    try {
      await hacer();
    } on Exception {
      if (context.mounted) {
        avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      }
      return;
    }
    if (context.mounted) recargarBici(ref);
  }

  Future<void> _nuevaBici(BuildContext context, WidgetRef ref) async {
    final nombre = TextEditingController();
    final km = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text(TextosHabitosBici.nuevaBici),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('nueva-bici-nombre'),
                controller: nombre,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: TextosHabitosBici.nombreBici,
                ),
              ),
              TextField(
                key: const ValueKey('nueva-bici-km'),
                controller: km,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: TextosHabitosBici.odometroActual,
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text(TextosHabitosBici.cancelar),
            ),
            FilledButton(
              key: const ValueKey('nueva-bici-guardar'),
              onPressed: () {
                try {
                  metrosDeKm(km.text);
                } on FormatException {
                  setS(() => error = TextosHabitosBici.distanciaInvalida);
                  return;
                }
                if (nombre.text.trim().isEmpty) {
                  setS(() => error = TextosHabitosBici.nombreBici);
                  return;
                }
                Navigator.of(c).pop(true);
              },
              child: const Text(TextosHabitosBici.agregarBici),
            ),
          ],
        ),
      ),
    );
    final n = nombre.text;
    final k = km.text;
    if (ok != true || !context.mounted) return;
    await _seguro(context, ref, () async {
      await servicio.crearBicicleta(
        nombre: n,
        odometroInicialM: metrosDeKm(k) ?? 0,
      );
    });
  }

  Future<void> _lectura(
    BuildContext context,
    WidgetRef ref,
    dom.Bicicleta bici,
  ) async {
    final km = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(TextosHabitosBici.anotarLectura),
        content: TextField(
          key: const ValueKey('lectura-km'),
          controller: km,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: TextosHabitosBici.lecturaKm,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text(TextosHabitosBici.cancelar),
          ),
          FilledButton(
            key: const ValueKey('lectura-guardar'),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text(ui.TextosBici.guardar),
          ),
        ],
      ),
    );
    final texto = km.text;
    if (ok != true || !context.mounted) return;
    int? metros;
    try {
      metros = metrosDeKm(texto);
    } on FormatException {
      avisarBici(context, TextosHabitosBici.distanciaInvalida);
      return;
    }
    if (metros == null) return;
    await _seguro(context, ref, () async {
      await servicio.anotarLectura(bici, metros!);
    });
  }

  Future<void> _intervalos(
    BuildContext context,
    WidgetRef ref,
    dom.Bicicleta bici,
  ) async {
    final km = {
      for (final t in dom.TareaMantenimiento.catalogo)
        t: TextEditingController(
          text: bici.intervaloDe(t)?.km?.toString() ?? '',
        ),
    };
    final sem = {
      for (final t in dom.TareaMantenimiento.catalogo)
        t: TextEditingController(
          text: bici.intervaloDe(t)?.semanas?.toString() ?? '',
        ),
    };
    String? error;
    final res = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text(TextosHabitosBici.cambiarIntervalos),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(TextosHabitosBici.intervalosAyuda),
                for (final t in dom.TareaMantenimiento.catalogo) ...[
                  const SizedBox(height: 8),
                  Text(nombreTarea(t)),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: ValueKey('intervalo-km-${t.id}'),
                          controller: km[t],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: TextosHabitosBici.intervaloKm,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: ValueKey('intervalo-sem-${t.id}'),
                          controller: sem[t],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: TextosHabitosBici.intervaloSemanas,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      key: const ValueKey('intervalo-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop('inicial'),
              child: const Text(TextosHabitosBici.volverAValoresIniciales),
            ),
            TextButton(
              onPressed: () => Navigator.of(c).pop(null),
              child: const Text(TextosHabitosBici.cancelar),
            ),
            FilledButton(
              key: const ValueKey('intervalo-guardar'),
              onPressed: () {
                for (final t in dom.TareaMantenimiento.catalogo) {
                  final k = int.tryParse(km[t]!.text.trim());
                  final s = int.tryParse(sem[t]!.text.trim());
                  final malo =
                      (km[t]!.text.trim().isNotEmpty && (k == null || k <= 0)) ||
                      (sem[t]!.text.trim().isNotEmpty && (s == null || s <= 0));
                  if (malo) {
                    setS(
                      () => error = 'Un intervalo de 0 o que no es un número '
                          'no vale: ${nombreTarea(t)}.',
                    );
                    return;
                  }
                }
                Navigator.of(c).pop('guardar');
              },
              child: const Text(ui.TextosBici.guardar),
            ),
          ],
        ),
      ),
    );
    final intervalos = {
      for (final t in dom.TareaMantenimiento.catalogo)
        t: dom.IntervaloMantenimiento(
          km: int.tryParse(km[t]!.text.trim()),
          semanas: int.tryParse(sem[t]!.text.trim()),
        ),
    };
    if (res == null || !context.mounted) return;
    await _seguro(
      context,
      ref,
      () => servicio.guardarIntervalos(
        bici,
        res == 'inicial' ? const {} : intervalos,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    final bici = datos.activa;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (bici == null) ...[
          ui.AvisoBici(
            texto: TextosHabitosBici.mantenimientoSinBici,
            acciones: [
              ui.AccionAvisoBici(
                texto: TextosHabitosBici.agregarBici,
                alTocar: () => _nuevaBici(context, ref),
              ),
            ],
          ),
        ] else ...[
          ui.TarjetaMantenimiento(
            bicicletaTexto: bici.nombre,
            odometroTexto: kmTexto(
              dom.odometroM(
                bici: bici,
                mantenimientos: datos.mantenimientos,
                salidas: datos.salidas,
                hasta: servicio.hoy,
              ),
            ),
            tareas: tareasVista(
              bici,
              servicio.mantenimientoDe(datos),
              datos.mantenimientos,
            ),
            alHecho: (id) async {
              final tarea = dom.TareaMantenimiento.deId(id);
              if (tarea == null) return;
              late dom.RegistroMantenimiento r;
              try {
                r = await servicio.marcarMantenimiento(datos, tarea);
              } on Exception {
                if (context.mounted) {
                  avisarBici(context, TextosHabitosBici.noSePudoGuardar);
                }
                return;
              }
              if (!context.mounted) return;
              recargarBici(ref);
              avisarBici(
                context,
                TextosHabitosBici.hechoGuardado,
                alDeshacer: () async {
                  await servicio.deshacerMantenimiento(r.id);
                  recargarBici(ref);
                },
              );
            },
            alAnotarLectura: () => _lectura(context, ref, bici),
            alCambiarIntervalos: () => _intervalos(context, ref, bici),
          ),
        ],
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.susBicis,
          icono: Icons.directions_bike,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final b in datos.bicicletas)
                ListTile(
                  key: ValueKey('bici-fila-${b.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    b.id == bici?.id
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                  ),
                  title: Text(b.nombre),
                  subtitle: Text(
                    [
                      if (b.tipo != null) nombreTipoBici(b.tipo!),
                      kmTexto(
                        dom.odometroM(
                          bici: b,
                          mantenimientos: datos.mantenimientos,
                          salidas: datos.salidas,
                          hasta: servicio.hoy,
                        ),
                      ),
                      if (b.id == bici?.id) TextosHabitosBici.activa,
                    ].join(' · '),
                  ),
                  trailing: Wrap(
                    children: [
                      if (b.id != bici?.id)
                        TextButton(
                          onPressed: () => _seguro(
                            context,
                            ref,
                            () => servicio.elegirActiva(datos, b.id),
                          ),
                          child: const Text(TextosHabitosBici.hacerActiva),
                        ),
                      IconButton(
                        tooltip: TextosHabitosBici.borrarBici,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await confirmarBici(
                            context,
                            titulo: TextosHabitosBici.borrarBici,
                            texto: TextosHabitosBici.borrarBiciAyuda,
                            si: TextosHabitosBici.borrarBici,
                          );
                          if (!ok || !context.mounted) return;
                          await _seguro(
                            context,
                            ref,
                            () => servicio.borrarBicicleta(b.id),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('bici-otra'),
                  onPressed: () => _nuevaBici(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text(TextosHabitosBici.nuevaBici),
                ),
              ),
            ],
          ),
        ),
        gap,
        const ui.TarjetaContenidoEnRevisionBici(),
      ],
    );
  }
}
