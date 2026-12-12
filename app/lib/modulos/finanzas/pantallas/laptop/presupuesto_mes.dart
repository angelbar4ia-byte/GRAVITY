/// Pestaña **Mes** de Presupuesto (spec 4.5 y 5.3): el presupuesto del mes
/// **real**, por calendario (cada pago en su fecha ya ajustada), contra el
/// promedio mensual de referencia. Una semana que cruza dos meses se reparte
/// por días y las dos partes suman exacto. El selector **Mensual | Semanal**
/// cambia entre el mes completo y sus semanas.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../estado/presupuesto_armar.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import 'marco_laptop.dart';
import 'presupuesto_grupos.dart';

enum _Vista { mensual, semanal }

class PestanaMes extends ConsumerStatefulWidget {
  const PestanaMes({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  ConsumerState<PestanaMes> createState() => _PestanaMesState();
}

class _PestanaMesState extends ConsumerState<PestanaMes> {
  late int _anio = widget.contexto.hoy.anio;
  late int _mes = widget.contexto.hoy.mes;
  _Vista _vista = _Vista.mensual;

  void _mover(int delta) => setState(() {
    final m = _mes - 1 + delta;
    _anio += (m / 12).floor();
    _mes = m % 12 + 1;
  });

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final d = c.datos;
    final mes = presupuestoDelMesDeLibro(
      d,
      c.libroId,
      _anio,
      _mes,
      c.hoy,
      prevision: ref.watch(previsionDelLibroProvider(c.libroId)),
    );
    final sinIngresos = ingresosVigentes(d, c.libroId, c.hoy).isEmpty;
    final esHoy = _anio == c.hoy.anio && _mes == c.hoy.mes;
    final nombre = nombreDelMes(_mes);
    return ContenidoLaptop(
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              key: const ValueKey('mes-anterior'),
              tooltip: 'Mes anterior',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _mover(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              '$nombre $_anio',
              key: const ValueKey('mes-titulo'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            IconButton(
              key: const ValueKey('mes-siguiente'),
              tooltip: 'Mes siguiente',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _mover(1),
              icon: const Icon(Icons.chevron_right),
            ),
            if (!esHoy)
              TextButton(
                key: const ValueKey('mes-hoy'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => setState(() {
                  _anio = c.hoy.anio;
                  _mes = c.hoy.mes;
                }),
                child: const Text('Hoy'),
              ),
            SegmentedButton<_Vista>(
              key: const ValueKey('mes-selector'),
              showSelectedIcon: false,
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(48, 48)),
              ),
              segments: const [
                ButtonSegment(value: _Vista.mensual, label: Text('Mensual')),
                ButtonSegment(value: _Vista.semanal, label: Text('Semanal')),
              ],
              selected: {_vista},
              onSelectionChanged: (s) => setState(() => _vista = s.first),
            ),
          ],
        ),
        if (sinIngresos)
          const EstadoVacio(
            key: ValueKey('mes-sin-ingresos'),
            icono: Icons.savings_outlined,
            mensaje: 'Agrega un ingreso para ver tu plan.',
            detalle: 'El mes se calcula con las fechas reales de tus pagos.',
          )
        else if (_vista == _Vista.mensual) ...[
          _CascadaDelMes(mes: mes, nombre: nombre),
          _GruposDelMes(contexto: c, mes: mes, nombre: nombre),
          _VariablesDelMes(contexto: c, anio: _anio, mes: _mes),
          _Cruces(mes: mes),
          const _NotaDelMes(),
        ] else ...[
          _SemanasDelMes(contexto: c, anio: _anio, mes: _mes),
          const _NotaDelMes(),
        ],
      ],
    );
  }
}

class _FilaDosCifras extends StatelessWidget {
  const _FilaDosCifras(this.etiqueta, this.real, this.promedio, {this.signo});

  final String etiqueta;
  final int real;
  final int? promedio;
  final bool? signo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 2,
      children: [
        Text(etiqueta, style: Theme.of(context).textTheme.titleSmall),
        DatoConMonto('Este mes', real, signo: signo ?? false),
        if (promedio != null)
          DatoConMonto('Promedio', promedio!, signo: signo ?? false),
      ],
    ),
  );
}

class _CascadaDelMes extends StatelessWidget {
  const _CascadaDelMes({required this.mes, required this.nombre});

  final PresupuestoDelMes mes;
  final String nombre;

  @override
  Widget build(BuildContext context) {
    final p = mes.promedio;
    final tasa = mes.tasaRemanentePuntosBase;
    return TarjetaModulo(
      key: const ValueKey('mes-cascada'),
      titulo: 'Cascada de $nombre',
      icono: Icons.waterfall_chart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Este mes (calendario real) contra el promedio mensual '
            '(referencia).',
          ),
          if (mes.diaDeHoy != null) ...[
            const SizedBox(height: 8),
            BarraProgreso(
              valor: mes.diaDeHoy! / mes.diasDelMes,
              etiqueta: 'Día ${mes.diaDeHoy} de ${mes.diasDelMes}',
              textoValor: '${mes.diaDeHoy} / ${mes.diasDelMes}',
            ),
          ],
          const SizedBox(height: 8),
          _FilaDosCifras('Ingreso', mes.ingreso, p?.ingreso),
          if (mes.ingresoPotencial > 0)
            DatoConMonto('Potencial (no cuenta)', mes.ingresoPotencial),
          _FilaDosCifras('− Presupuesto', mes.presupuesto, p?.presupuesto),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DatoConMonto('Compromisos fijos', mes.compromisosFijos),
                DatoConMonto('Reservas', mes.reservasYPrevision),
                DatoConMonto('Partidas variables', mes.variables),
              ],
            ),
          ),
          _FilaDosCifras('− Deuda', mes.deuda, p?.deuda),
          _FilaDosCifras(
            '= Remanente',
            mes.remanente,
            p?.remanente,
            signo: true,
          ),
          if (tasa == null)
            const Text(
              'Sin ingreso en este mes: no se calcula el porcentaje.',
              key: ValueKey('mes-sin-ingreso-mes'),
            )
          else
            Text('Remanente del mes: ${formatearPuntosBase(tasa)} del ingreso.'),
          if (mes.sinFecha.isNotEmpty)
            Text(
              '${mes.sinFecha.length} pago(s) sin fecha se reparten por días.',
            ),
        ],
      ),
    );
  }
}

class _GruposDelMes extends StatelessWidget {
  const _GruposDelMes({
    required this.contexto,
    required this.mes,
    required this.nombre,
  });

  final ContextoFinanzas contexto;
  final PresupuestoDelMes mes;
  final String nombre;

  @override
  Widget build(BuildContext context) => TarjetaModulo(
    key: const ValueKey('mes-grupos'),
    titulo: 'Compromisos por grupo',
    icono: Icons.event_repeat_outlined,
    child: GruposDeCompromisos(grupos: mes.porGrupo, mes: nombre),
  );
}

class _VariablesDelMes extends StatelessWidget {
  const _VariablesDelMes({
    required this.contexto,
    required this.anio,
    required this.mes,
  });

  final ContextoFinanzas contexto;
  final int anio;
  final int mes;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    final semanas = semanasQueTocanElMes(anio, mes);
    final filas = <(String, int, bool)>[];
    for (final s in c.datos.sobresDe(c.libroId).where((s) => s.activo)) {
      var total = 0;
      for (final sem in semanas) {
        final foto = c.datos.semanaGuardada(c.libroId, sem);
        final asignado =
            foto?.partidas
                .where((p) => p.origenId == s.id)
                .map((p) => p.asignado)
                .firstOrNull ??
            s.montoSemanal;
        total += montoDeSemanaEnMes(sem, asignado, anio, mes);
      }
      filas.add((s.nombre, total, s.esImprevistos));
    }
    filas.sort((a, b) {
      if (a.$3 != b.$3) return a.$3 ? -1 : 1;
      return a.$1.compareTo(b.$1);
    });
    return TarjetaModulo(
      key: const ValueKey('mes-variables'),
      titulo: 'Partidas variables del mes',
      icono: Icons.mail_outline,
      child: filas.isEmpty
          ? const Text('Aún no hay partidas variables.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in filas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(f.$3 ? '${f.$1} (imprevistos)' : f.$1),
                        Monto(f.$2),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Cruces extends StatelessWidget {
  const _Cruces({required this.mes});

  final PresupuestoDelMes mes;

  @override
  Widget build(BuildContext context) {
    if (mes.cruces.isEmpty) return const SizedBox.shrink();
    return TarjetaModulo(
      key: const ValueKey('mes-cruces'),
      titulo: 'Semanas que cruzan de mes',
      icono: Icons.swap_horiz,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final x in mes.cruces)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('${textoSemana(x.semana)}: ${x.nota}'),
            ),
        ],
      ),
    );
  }
}

class _SemanasDelMes extends StatelessWidget {
  const _SemanasDelMes({
    required this.contexto,
    required this.anio,
    required this.mes,
  });

  final ContextoFinanzas contexto;
  final int anio;
  final int mes;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    return TarjetaModulo(
      key: const ValueKey('mes-semanas'),
      titulo: 'Semanas de ${nombreDelMes(mes)}',
      icono: Icons.date_range_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in semanasQueTocanElMes(anio, mes))
            _FilaSemana(contexto: c, semana: s, anio: anio, mes: mes),
        ],
      ),
    );
  }
}

class _FilaSemana extends StatelessWidget {
  const _FilaSemana({
    required this.contexto,
    required this.semana,
    required this.anio,
    required this.mes,
  });

  final ContextoFinanzas contexto;
  final Semana semana;
  final int anio;
  final int mes;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    final foto = c.datos.semanaGuardada(c.libroId, semana);
    final presupuesto =
        foto?.presupuesto ??
        armarPlanDelLibro(c.datos, c.libroId, semana).plan.presupuesto;
    final parte = montoDeSemanaEnMes(semana, presupuesto, anio, mes);
    final cruce = cruceDeMes(semana);
    return Padding(
      key: ValueKey('mes-semana-${semana.inicio}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            textoSemana(semana),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Wrap(
            spacing: 16,
            children: [
              DatoConMonto('Presupuesto de la semana', presupuesto),
              DatoConMonto('En ${nombreDelMes(mes)}', parte),
            ],
          ),
          if (cruce != null) Text(cruce.nota),
        ],
      ),
    );
  }
}

class _NotaDelMes extends StatelessWidget {
  const _NotaDelMes();

  @override
  Widget build(BuildContext context) => const Text(
    'El mes se calcula con la fecha real de cada pago. El promedio mensual es '
    'el plan semanal × 52 ÷ 12, por eso no coincide con un mes en particular.',
    key: ValueKey('mes-nota'),
  );
}
