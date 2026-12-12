/// Sección «Presupuesto» de la laptop (Fase 8, etapa 4;
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, secciones 5.1 a 5.4):
/// las pestañas **Hoy**, **Armar**, **Primera vez** (el asistente de
/// arranque), **Mes** y **Calendario** (esta última llega en la etapa 5).
///
/// - La pestaña sale de la ruta (`?pestana=`), así «Primera vez» se abre con
///   `/finanzas/presupuesto?pestana=primera-vez` y los enlaces y la orden de
///   voz no se rompen. Sin pestaña: «Hoy» si la semana ya está activada y
///   «Armar» si no.
/// - Quien administra el libro edita; quien solo lee ve todo en lectura, con
///   la nota «Solo lectura» y sin botones (D5). Sin conexión se ve la copia
///   local y los cambios esperan a la conexión.
/// - Nada de esta sección va a la IA ni a las bocinas (D3, D6): las cifras
///   respetan «ocultar montos».
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../diseno/diseno.dart';
import '../../../../nucleo/herramientas/navegacion.dart'
    show RutasDeHerramientas;
import '../../estado/proveedores.dart';
import 'arranque.dart';
import 'marco_laptop.dart';
import 'presupuesto_armar.dart';
import 'presupuesto_hoy.dart';
import 'presupuesto_mes.dart';

/// Las pestañas de la sección, con el valor que lleva la ruta.
enum PestanaPresupuesto {
  hoy('hoy', 'Hoy', Icons.today_outlined),
  armar('armar', 'Armar', Icons.build_circle_outlined),
  primeraVez(
    RutasDeHerramientas.pestanaPrimeraVez,
    'Primera vez',
    Icons.rocket_launch_outlined,
  ),
  mes('mes', 'Mes', Icons.calendar_view_month_outlined),
  calendario('calendario', 'Calendario', Icons.event_note_outlined);

  const PestanaPresupuesto(this.clave, this.titulo, this.icono);

  final String clave;
  final String titulo;
  final IconData icono;

  /// Ruta de la pestaña.
  String get ruta => '${SeccionFinanzas.presupuesto.ruta}?pestana=$clave';

  static PestanaPresupuesto? deClave(String? clave) {
    for (final p in values) {
      if (p.clave == clave) return p;
    }
    return null;
  }
}

class PantallaPresupuesto extends StatelessWidget {
  const PantallaPresupuesto({super.key});

  @override
  Widget build(BuildContext context) {
    final pedida = PestanaPresupuesto.deClave(
      GoRouterState.of(context).uri.queryParameters['pestana'],
    );
    return MarcoFinanzasLaptop(
      seccion: SeccionFinanzas.presupuesto,
      builder: (context, c) => CuerpoPresupuesto(contexto: c, pedida: pedida),
    );
  }
}

/// ¿Puede esta persona cambiar el presupuesto ahora? Administra el libro y
/// tiene conexión (la copia local solo se lee).
bool puedeEditarPresupuesto(ContextoFinanzas c) =>
    c.puedeAdministrar && !c.carga.desdeCopia;

class CuerpoPresupuesto extends StatelessWidget {
  const CuerpoPresupuesto({
    super.key,
    required this.contexto,
    required this.pedida,
  });

  final ContextoFinanzas contexto;

  /// La pestaña que pidió la ruta; nula = la que corresponde por omisión.
  final PestanaPresupuesto? pedida;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    final semanaActivada =
        c.datos.semanaGuardada(c.libroId, Semana.de(c.hoy)) != null;
    final pestana =
        pedida ??
        (semanaActivada ? PestanaPresupuesto.hoy : PestanaPresupuesto.armar);
    final e = ValoresDiseno.de(context).espacio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(e * 3, 0, e * 3, e),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Pestanas(actual: pestana),
              if (!c.puedeAdministrar)
                Padding(
                  padding: EdgeInsets.only(top: e),
                  child: Row(
                    key: const ValueKey('presupuesto-solo-lectura'),
                    children: [
                      const Icon(Icons.visibility_outlined, size: 18),
                      SizedBox(width: e),
                      const Expanded(
                        child: Text(
                          'Solo lectura: ves el presupuesto, pero no lo '
                          'cambias.',
                        ),
                      ),
                    ],
                  ),
                )
              else if (c.carga.desdeCopia)
                Padding(
                  padding: EdgeInsets.only(top: e),
                  child: Row(
                    key: const ValueKey('presupuesto-sin-conexion'),
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 18),
                      SizedBox(width: e),
                      const Expanded(
                        child: Text(
                          'Sin conexión: para cambiar el presupuesto '
                          'necesitas conexión.',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (pestana) {
            PestanaPresupuesto.hoy => PestanaHoy(contexto: c),
            PestanaPresupuesto.armar => PestanaArmar(contexto: c),
            PestanaPresupuesto.primeraVez =>
              c.puedeAdministrar
                  ? AsistenteDeArranque(contexto: c)
                  : const EstadoVacio(
                      key: ValueKey('presupuesto-primera-vez-sin-permiso'),
                      icono: Icons.lock_outline,
                      mensaje: 'Solo quien lleva este libro lo configura.',
                    ),
            PestanaPresupuesto.mes => PestanaMes(contexto: c),
            PestanaPresupuesto.calendario => const _Proximamente(
              key: ValueKey('presupuesto-calendario'),
              icono: Icons.event_note_outlined,
              mensaje: 'Calendario de 13 semanas: próximamente.',
              detalle:
                  'Aquí verás, semana por semana, lo que entra, lo que sale '
                  'y los pagos grandes que se acercan.',
            ),
          },
        ),
      ],
    );
  }
}

/// Estado vacío «Próximamente» de lo que llega en la etapa 5.
class _Proximamente extends StatelessWidget {
  const _Proximamente({
    super.key,
    required this.icono,
    required this.mensaje,
    required this.detalle,
  });

  final IconData icono;
  final String mensaje;
  final String detalle;

  @override
  Widget build(BuildContext context) =>
      EstadoVacio(icono: icono, mensaje: mensaje, detalle: detalle);
}

class _Pestanas extends StatelessWidget {
  const _Pestanas({required this.actual});

  final PestanaPresupuesto actual;

  @override
  Widget build(BuildContext context) => Wrap(
    key: const ValueKey('presupuesto-pestanas'),
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final p in PestanaPresupuesto.values)
        Semantics(
          selected: p == actual,
          button: true,
          label: p.titulo,
          excludeSemantics: true,
          child: _BotonPestana(
            key: ValueKey('presupuesto-pestana-${p.clave}'),
            pestana: p,
            seleccionada: p == actual,
          ),
        ),
    ],
  );
}

class _BotonPestana extends StatelessWidget {
  const _BotonPestana({
    super.key,
    required this.pestana,
    required this.seleccionada,
  });

  final PestanaPresupuesto pestana;
  final bool seleccionada;

  @override
  Widget build(BuildContext context) {
    const minimo = Size(48, 48);
    void ir() => context.go(pestana.ruta);
    final icono = Icon(pestana.icono, size: 18);
    final texto = Text(pestana.titulo);
    return seleccionada
        ? FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: minimo),
            onPressed: ir,
            icon: icono,
            label: texto,
          )
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: minimo),
            onPressed: ir,
            icon: icono,
            label: texto,
          );
  }
}
