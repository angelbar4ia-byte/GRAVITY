/// Presupuesto en el teléfono (Fase 8, etapa 6; decisión del dueño del
/// 12/dic/2026, excepción acotada a D4).
///
/// Lo que hay: la tarjeta **«Hoy»** de solo lectura (qué cae hoy y cuánto
/// queda de la semana), y quien administra el libro puede **crear y editar
/// compromisos** y **editar el monto** de una partida. Lo que **no** hay: la
/// baja (ni pausar o reanudar) de compromisos y partidas, los sobres de pagos
/// grandes (crear, ajustar, pagar, convertir reservas), los ingresos y el
/// armado de la semana: eso sigue solo en la laptop.
///
/// Reutiliza los diálogos y casos de uso de la laptop ([DialogoCompromiso],
/// [DialogoSobre], `ServicioFinanzas`): el permiso, las reglas del servidor y
/// los mensajes son los mismos. Sin señal no hay botones y la pantalla dice por
/// qué (en la laptop esas operaciones tampoco usan la cola). Nada de esto va a
/// la IA ni a la voz (D3, D6) y la tablet de la casa no lo ve.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/dispositivo.dart';
import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/diseno.dart';
import '../../../../nucleo/contratos/dispositivo.dart';
import '../../../../nucleo/contratos/roles.dart';
import '../../../../nucleo/contratos/rutas.dart';
import '../../estado/presupuesto_armar.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../../estado/resumen_hoy.dart' show CifrasSemana;
import '../comunes.dart';
import '../laptop/dialogos_config.dart';
import '../laptop/presupuesto.dart' show puedeEditarPresupuesto;

/// ¿Este equipo y esta persona ven el presupuesto en el teléfono? Solo el
/// teléfono (no la tablet de la casa), solo el dueño y la pareja (D5) y solo
/// un libro que se lee sin consulta de la cuenta maestra.
bool veLaTarjetaDePresupuesto(ContextoFinanzas c, TipoDispositivo dispositivo) =>
    dispositivo == TipoDispositivo.telefono &&
    c.libro != null &&
    c.permiso.leer &&
    !c.requiereConsulta &&
    (c.rol == Rol.dueno || c.rol == Rol.coadministrador);

/// ¿Puede cambiar el presupuesto desde el teléfono ahora? Administra el libro
/// y tiene conexión (la copia local solo se lee), como en la laptop.
bool puedeEditarPresupuestoEnTelefono(
  ContextoFinanzas c,
  TipoDispositivo dispositivo,
) => veLaTarjetaDePresupuesto(c, dispositivo) && puedeEditarPresupuesto(c);

const _botonMin48 = ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48)));

/// Tarjeta «Hoy» de solo lectura: lo que cae hoy y cuánto queda de la semana.
/// Sin edición y sin cifras en avisos.
class TarjetaHoyPresupuesto extends ConsumerWidget {
  const TarjetaHoyPresupuesto({
    super.key,
    required this.contexto,
    this.conEnlace = true,
  });

  final ContextoFinanzas contexto;

  /// Muestra el botón que abre el presupuesto (no en esa misma pantalla).
  final bool conEnlace;

  static (IconData, String) _tipo(TipoEventoDelDia t) => switch (t) {
    TipoEventoDelDia.ingreso => (Icons.south_west, 'Entra'),
    TipoEventoDelDia.compromiso => (Icons.receipt_long_outlined, 'Se paga'),
    TipoEventoDelDia.abono => (Icons.credit_card_outlined, 'Abono a deuda'),
    TipoEventoDelDia.vencimientoDeSobre => (
      Icons.event_outlined,
      'Vence un pago grande',
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final prevision = ref.watch(previsionDelLibroProvider(c.libroId));
    final resumen = resumenDeArmar(
      c.datos,
      c.libroId,
      c.hoy,
      prevision: prevision,
    );
    final plan = planDeHoyDeLibro(
      c.datos,
      c.libroId,
      c.hoy,
      resumen.vista,
      prevision: prevision,
    );
    final cifras = CifrasSemana.de(resumen.vista);
    return TarjetaModulo(
      key: const ValueKey('telefono-hoy'),
      titulo: 'Hoy · ${fechaLarga(aDateTime(c.hoy))}',
      icono: Icons.today_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (plan.eventos.isEmpty)
            const Text(
              'Hoy no cae ningún pago ni ingreso.',
              key: ValueKey('telefono-hoy-vacio'),
            )
          else
            for (final e in plan.eventos)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Icon(_tipo(e.tipo).$1, size: 18),
                    Text('${_tipo(e.tipo).$2}: ${e.nombre}'),
                    Monto(e.monto),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          if (!resumen.semanaActivada)
            const Text(
              'La semana aún no está activada: se arma en la laptop.',
              key: ValueKey('telefono-hoy-sin-activar'),
            )
          else
            Wrap(
              key: const ValueKey('telefono-hoy-queda'),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  cifras.disponible < 0
                      ? 'Te pasaste de la semana: '
                      : 'Te queda de la semana: ',
                ),
                Monto(cifras.disponible, signo: cifras.disponible < 0),
              ],
            ),
          if (conEnlace) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const ValueKey('telefono-hoy-abrir'),
                style: _botonMin48,
                onPressed: () => context.go('${Rutas.finanzas}/presupuesto'),
                child: const Text('Ver el presupuesto'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Presupuesto del teléfono: la tarjeta «Hoy», los compromisos (crear y
/// editar) y las partidas (editar el monto). Sin baja ni sobres de pagos
/// grandes.
class PantallaPresupuestoTelefono extends ConsumerWidget {
  const PantallaPresupuestoTelefono({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TemaModulo(
    modulo: Modulo.finanzas,
    child: MarcoPantalla(
      titulo: 'Presupuesto',
      rutaAnterior: Rutas.finanzas,
      acciones: const [BotonMontos()],
      cuerpo: ConDatosFinanzas(
        builder: (context, c) => RefreshIndicator(
          onRefresh: () =>
              ref.read(sincroniaFinanzasProvider).actualizarAhora(),
          child: _CuerpoPresupuestoTelefono(contexto: c),
        ),
      ),
    ),
  );
}

class _CuerpoPresupuestoTelefono extends ConsumerWidget {
  const _CuerpoPresupuestoTelefono({required this.contexto});

  final ContextoFinanzas contexto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final dispositivo = ref.watch(tipoDispositivoProvider);
    if (!veLaTarjetaDePresupuesto(c, dispositivo)) {
      return const EstadoVacio(
        key: ValueKey('presupuesto-telefono-sin-permiso'),
        icono: Icons.lock_outline,
        mensaje: 'El presupuesto no está disponible para ti aquí.',
      );
    }
    final editar = puedeEditarPresupuestoEnTelefono(c, dispositivo);
    final espacio = SizedBox(height: ValoresDiseno.de(context).espacio * 2);
    final compromisos = [
      for (final x in c.datos.compromisosDe(c.libroId))
        if (estadoDeCompromiso(x, c.hoy) != EstadoDeConfiguracion.deBaja) x,
    ];
    final sobres = [
      for (final s in c.datos.sobresDe(c.libroId))
        if (s.activo) s,
    ];
    return ListView(
      key: const ValueKey('presupuesto-telefono'),
      padding: const EdgeInsets.all(16),
      children: [
        SelectorLibroFinanzas(contexto: c),
        if (c.libros.length > 1) const SizedBox(height: 8),
        marcaDe(c),
        const SizedBox(height: 8),
        if (!c.puedeAdministrar)
          const _Nota(
            clave: 'presupuesto-solo-lectura',
            icono: Icons.visibility_outlined,
            texto: 'Solo lectura: ves el presupuesto, pero no lo cambias.',
          )
        else if (c.carga.desdeCopia)
          const _Nota(
            clave: 'presupuesto-sin-conexion',
            icono: Icons.cloud_off_outlined,
            texto:
                'Sin conexión: para cambiar el presupuesto necesitas '
                'conexión.',
          ),
        espacio,
        TarjetaHoyPresupuesto(contexto: c, conEnlace: false),
        espacio,
        TarjetaModulo(
          key: const ValueKey('telefono-compromisos'),
          titulo: 'Compromisos',
          icono: Icons.event_repeat_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compromisos.isEmpty)
                const Text('Aún no hay compromisos en este libro.'),
              for (final x in compromisos)
                _FilaEditable(
                  key: ValueKey('telefono-compromiso-${x.id}'),
                  nombre: x.nombre,
                  detalle: switch (estadoDeCompromiso(x, c.hoy)) {
                    EstadoDeConfiguracion.pausado => 'Pausado',
                    EstadoDeConfiguracion.terminaPronto =>
                      'Termina el ${textoFecha(x.hasta!)}',
                    _ =>
                      x.calendario == null
                          ? nombreFrecuencia(x.frecuencia)
                          : descripcionCalendario(x.calendario!, salida: true),
                  },
                  monto: x.monto,
                  accion: 'Cambiar compromiso',
                  alTocar: editar
                      ? () => showDialog<void>(
                          context: context,
                          builder: (_) => DialogoCompromiso(
                            contexto: c,
                            compromiso: x,
                            conBaja: false,
                          ),
                        )
                      : null,
                ),
              if (editar) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    key: const ValueKey('telefono-compromiso-nuevo'),
                    style: _botonMin48,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) =>
                          DialogoCompromiso(contexto: c, conBaja: false),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo compromiso'),
                  ),
                ),
              ],
            ],
          ),
        ),
        espacio,
        TarjetaModulo(
          key: const ValueKey('telefono-partidas'),
          titulo: 'Partidas por semana',
          icono: Icons.donut_large_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sobres.isEmpty)
                const Text('Aún no hay partidas en este libro.'),
              for (final s in sobres)
                _FilaEditable(
                  key: ValueKey('telefono-partida-${s.id}'),
                  nombre: s.nombre,
                  detalle: 'Por semana',
                  monto: s.montoSemanal,
                  accion: 'Cambiar el monto de la partida',
                  alTocar: editar
                      ? () => showDialog<void>(
                          context: context,
                          builder: (_) => DialogoSobre(
                            contexto: c,
                            sobre: s,
                            conBaja: false,
                            soloMonto: true,
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ),
        espacio,
        const Text(
          'Las bajas, los pagos grandes, los ingresos y armar la semana se '
          'hacen en la laptop.',
          key: ValueKey('telefono-nota-laptop'),
        ),
      ],
    );
  }
}

class _Nota extends StatelessWidget {
  const _Nota({required this.clave, required this.icono, required this.texto});

  final String clave;
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    key: ValueKey(clave),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icono, size: 18),
      const SizedBox(width: 8),
      Expanded(child: Text(texto)),
    ],
  );
}

/// Una fila con nombre, detalle y monto; si [alTocar] no es nulo, es un botón
/// de al menos 48 dp. Con letra grande el monto baja debajo del nombre.
class _FilaEditable extends StatelessWidget {
  const _FilaEditable({
    super.key,
    required this.nombre,
    required this.detalle,
    required this.monto,
    required this.accion,
    required this.alTocar,
  });

  final String nombre;
  final String detalle;
  final int monto;
  final String accion;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final contenido = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  // Con acción, el nombre ya va en la etiqueta del botón.
                  alTocar == null
                      ? Text(nombre, style: Theme.of(context).textTheme.bodyLarge)
                      : ExcludeSemantics(
                          child: Text(
                            nombre,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                  Text(detalle, style: Theme.of(context).textTheme.bodySmall),
                  Monto(monto),
                ],
              ),
            ),
            if (alTocar != null) const Icon(Icons.edit_outlined, size: 18),
          ],
        ),
      ),
    );
    if (alTocar == null) return contenido;
    return Semantics(
      button: true,
      label: '$accion $nombre',
      child: InkWell(onTap: alTocar, child: contenido),
    );
  }
}
