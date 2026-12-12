/// Diálogos de los sobres de pagos grandes (Fase 8, etapa 5; spec 4.2, 5.2 y
/// 8.3): **nuevo pago grande**, **ajustar** (solo este ciclo o este y los
/// siguientes), **pagar desde el sobre** (vincular un gasto ya registrado) y
/// **convertir una reserva**.
///
/// Todos usan [FormaDialogo] con `necesitaSenal`: sin conexión «Guardar» queda
/// deshabilitado con la razón escrita, y los botones se apilan con *Guardar*
/// arriba de *Cancelar* con letra grande. El id del gasto se genera **una vez
/// por formulario**: un doble toque o un reintento no crea otro.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../diseno/diseno.dart';
import '../../datos/repositorio.dart' show ErrorFinanzas;
import '../../datos/repositorio_prevision.dart';
import '../../estado/presupuesto_prevision.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import '../fase2/dialogos_fase2.dart' show FormaDialogo;
import 'dialogos_config.dart' show campoCategoria;
import 'marco_laptop.dart';

/// Etiqueta de cada ciclo en meses; `null` = una sola vez.
String nombreDelCiclo(int? meses) => switch (meses) {
  null => 'Una sola vez',
  2 => 'Cada 2 meses',
  3 => 'Cada 3 meses',
  6 => 'Cada 6 meses',
  12 => 'Cada año',
  _ => 'Cada $meses meses',
};

String nombreDeLaRegla(ReglaDiaInhabil r) => switch (r) {
  ReglaDiaInhabil.siguienteDiaHabil => 'Pasa al siguiente día hábil',
  ReglaDiaInhabil.diaHabilAnterior => 'Se adelanta al día hábil anterior',
  ReglaDiaInhabil.sinCambio => 'Se queda en su fecha',
};

String _semanas(int n) => n == 1 ? '1 semana' : '$n semanas';

/// Botón de fecha de 48 dp que dice qué falta si no se eligió.
class _CampoFecha extends StatelessWidget {
  const _CampoFecha({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.alCambiar,
    required this.inicial,
    this.error,
  });

  final String etiqueta;
  final Fecha? valor;

  /// Fecha con que abre el calendario si aún no se eligió (el «hoy» de la
  /// app, nunca la hora real).
  final Fecha inicial;
  final ValueChanged<Fecha> alCambiar;
  final String? error;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () async {
          final f = await elegirFecha(context, valor ?? inicial);
          if (f != null) alCambiar(f);
        },
        child: Text(
          valor == null ? '$etiqueta: elige la fecha' : '$etiqueta: ${fechaLarga(aDateTime(valor!))}',
        ),
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}

List<Cuenta> _cuentasDeDinero(ContextoFinanzas c) => [
  for (final x in c.datos.cuentasDe(c.libroId))
    if (x.clase == ClaseCuenta.activo && x.estado == EstadoCuenta.activa) x,
];

Widget _campoCuentaDestino(
  ContextoFinanzas c,
  String? valor,
  ValueChanged<String?> alCambiar,
) {
  final cuentas = _cuentasDeDinero(c);
  return DropdownButtonFormField<String?>(
    key: const ValueKey('prevision-cuenta-destino'),
    initialValue: cuentas.any((x) => x.id == valor) ? valor : null,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Cuenta donde lo guardas (opcional)',
      helperText: 'Solo para ver cuánto es tuyo y cuánto está apartado.',
    ),
    items: [
      const DropdownMenuItem<String?>(value: null, child: Text('Sin cuenta')),
      for (final x in cuentas)
        DropdownMenuItem<String?>(value: x.id, child: Text(x.nombre)),
    ],
    onChanged: alCambiar,
  );
}

Widget _campoCiclo(int? valor, ValueChanged<int?> alCambiar) =>
    DropdownButtonFormField<int?>(
      key: const ValueKey('prevision-ciclo'),
      initialValue: valor,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Cada cuánto llega'),
      items: [
        for (final m in [null, ...ciclosPermitidosEnMeses.toList()..sort()])
          DropdownMenuItem<int?>(value: m, child: Text(nombreDelCiclo(m))),
      ],
      onChanged: alCambiar,
    );

Widget _campoRegla(
  ReglaDiaInhabil valor,
  ValueChanged<ReglaDiaInhabil> alCambiar,
) => DropdownButtonFormField<ReglaDiaInhabil>(
  key: const ValueKey('prevision-regla'),
  initialValue: valor,
  isExpanded: true,
  decoration: const InputDecoration(
    labelText: 'Si cae en día inhábil',
  ),
  items: [
    for (final r in ReglaDiaInhabil.values)
      DropdownMenuItem(value: r, child: Text(nombreDeLaRegla(r))),
  ],
  onChanged: (r) => alCambiar(r!),
);

/// «Apartarías X por semana durante N semanas».
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({
    required this.objetivo,
    required this.apartado,
    required this.vence,
    required this.regla,
    required this.hoy,
    required this.calendario,
  });

  final int objetivo;
  final int apartado;
  final Fecha vence;
  final ReglaDiaInhabil regla;
  final Fecha hoy;
  final CalendarioDiasInhabiles calendario;

  @override
  Widget build(BuildContext context) {
    final ajustada = ajustarADiaHabil(vence, regla, calendario);
    final n = semanasRestantes(hoy, ajustada);
    final a = aportacionSemanal(
      objetivo: objetivo,
      apartado: apartado,
      semanasRestantes: n,
    );
    return Column(
      key: const ValueKey('prevision-vista-previa'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ajustada != vence)
          Text(
            'Vence el ${fechaLarga(aDateTime(ajustada))} '
            '(pasó del ${fechaLarga(aDateTime(vence))}).',
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Apartarías '),
            Monto(a),
            Text(' por semana durante ${_semanas(n)}.'),
          ],
        ),
      ],
    );
  }
}

// ======================================================= nuevo pago grande

class DialogoPagoGrande extends ConsumerStatefulWidget {
  const DialogoPagoGrande({super.key, required this.contexto, this.sugerencia});

  final ContextoFinanzas contexto;

  /// Un gasto que se repitió (P7): se usa como punto de partida, la persona
  /// confirma o cambia cada dato.
  final SugerenciaDePrevisible? sugerencia;

  @override
  ConsumerState<DialogoPagoGrande> createState() => _DialogoPagoGrandeState();
}

class _DialogoPagoGrandeState extends ConsumerState<DialogoPagoGrande> {
  final _forma = GlobalKey<FormState>();

  /// Una vez por formulario: reintentar no crea un segundo pago grande.
  final String _gastoId = const Uuid().v4();
  final _nombre = TextEditingController();
  final _monto = TextEditingController();
  final _apartado = TextEditingController();
  String? _categoria;
  int? _ciclo = 12;
  Fecha? _vence;
  bool _sinFecha = false;
  ReglaDiaInhabil _regla = ReglaDiaInhabil.siguienteDiaHabil;
  String? _cuentaDestino;
  Prioridad _prioridad = Prioridad.necesario;
  bool _protegida = false;

  @override
  void initState() {
    super.initState();
    final s = widget.sugerencia;
    if (s != null) {
      _categoria = s.categoriaId;
      _monto.text = textoDeCentavos(s.montoSugerido);
      final d = widget.contexto.datos.arbol.porId(s.categoriaId);
      if (d != null) _nombre.text = d.nombre;
      _vence = Fecha.enMes(
        s.ultimaFecha.anio + 1,
        s.ultimaFecha.mes,
        s.ultimaFecha.dia,
      );
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    _apartado.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final monto = centavosDeTexto(_monto.text);
    final apartado = centavosDeTexto(_apartado.text) ?? 0;
    return FormaDialogo(
      titulo: 'Nuevo pago grande',
      textoGuardar: 'Crear pago grande',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        const Text(
          'Un pago que llega una o dos veces al año. La app te propone cuánto '
          'apartar cada semana; tú confirmas.',
        ),
        campoCategoria(c.datos, _categoria, (v) {
          setState(() {
            _categoria = v;
            final cat = c.datos.arbol.porId(v);
            if (cat != null) {
              if (_nombre.text.trim().isEmpty) _nombre.text = cat.nombre;
              _prioridad = cat.prioridad;
              _protegida = cat.protegida;
            }
          });
        }),
        TextFormField(
          key: const ValueKey('prevision-nombre'),
          controller: _nombre,
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Nombre (por ejemplo, Predial)',
          ),
          validator: (v) =>
              (v ?? '').trim().isEmpty ? 'Escribe un nombre' : null,
        ),
        CampoMonto(
          key: const ValueKey('prevision-monto'),
          controlador: _monto,
          etiqueta: 'Cuánto cuesta cada pago',
          alCambiar: (_) => setState(() {}),
        ),
        _campoCiclo(_ciclo, (v) => setState(() => _ciclo = v)),
        _CampoFecha(
          key: const ValueKey('prevision-fecha'),
          inicial: c.hoy,
          etiqueta: 'Primer vencimiento',
          valor: _vence,
          error: _sinFecha && _vence == null
              ? 'Elige cuándo vence el primer pago'
              : null,
          alCambiar: (f) => setState(() {
            _vence = f;
            _sinFecha = false;
          }),
        ),
        _campoRegla(_regla, (r) => setState(() => _regla = r)),
        CampoMonto(
          key: const ValueKey('prevision-apartado'),
          controlador: _apartado,
          etiqueta: 'Lo que ya tienes guardado para este pago (opcional)',
          obligatorio: false,
          alCambiar: (_) => setState(() {}),
        ),
        _campoCuentaDestino(c, _cuentaDestino, (v) => _cuentaDestino = v),
        DropdownButtonFormField<Prioridad>(
          initialValue: _prioridad,
          decoration: const InputDecoration(
            labelText: 'Prioridad (orden de recortes)',
          ),
          items: [
            for (final p in Prioridad.values)
              DropdownMenuItem(value: p, child: Text(nombrePrioridad(p))),
          ],
          onChanged: (p) => setState(() => _prioridad = p!),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _protegida,
          onChanged: (x) => setState(() => _protegida = x),
          title: const Text('Protegido'),
        ),
        if (monto != null && monto > 0 && _vence != null && apartado <= monto)
          _VistaPrevia(
            objetivo: monto,
            apartado: apartado,
            vence: _vence!,
            regla: _regla,
            hoy: c.hoy,
            calendario: c.datos.calendario,
          ),
      ],
      alGuardar: () async {
        if (_vence == null) {
          setState(() => _sinFecha = true);
          throw const ErrorFinanzas('Elige cuándo vence el primer pago.');
        }
        final cuenta = c.datos.arbol.cuentaGastoDe(_categoria!);
        if (cuenta == null) {
          throw const ErrorFinanzas('La categoría no tiene cuenta de gasto.');
        }
        await ref
            .read(servicioPrevisionProvider)
            .crear(
              gastoId: _gastoId,
              libroId: c.libroId,
              nombre: _nombre.text,
              cuentaGastoId: cuenta,
              categoriaId: _categoria,
              monto: centavosDeTexto(_monto.text)!,
              cicloMeses: _ciclo,
              primerVencimiento: _vence!,
              regla: _regla,
              apartadoInicial: centavosDeTexto(_apartado.text) ?? 0,
              cuentaDestinoId: _cuentaDestino,
              prioridad: _prioridad,
              protegida: _protegida,
            );
      },
    );
  }
}

// ================================================================= ajustar

class DialogoAjustarSobre extends ConsumerStatefulWidget {
  const DialogoAjustarSobre({
    super.key,
    required this.contexto,
    required this.evaluacion,
  });

  final ContextoFinanzas contexto;
  final EvaluacionDeSobre evaluacion;

  @override
  ConsumerState<DialogoAjustarSobre> createState() =>
      _DialogoAjustarSobreState();
}

class _DialogoAjustarSobreState extends ConsumerState<DialogoAjustarSobre> {
  final _forma = GlobalKey<FormState>();
  late final _monto = TextEditingController(
    text: textoDeCentavos(widget.evaluacion.sobre.objetivo),
  );
  late Fecha _vence = widget.evaluacion.sobre.vencimiento;
  AlcanceDelAjuste _alcance = AlcanceDelAjuste.soloEste;

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final e = widget.evaluacion;
    final nuevo = centavosDeTexto(_monto.text);
    final cambio =
        nuevo != null && (nuevo != e.sobre.objetivo || _vence != e.sobre.vencimiento);
    // Lo que se apartaba antes es lo que la semana tenía asignado: si lo
    // nuevo pide más, el sobre «no alcanza» (P6).
    EvaluacionDeSobre? despues;
    if (nuevo != null && nuevo > 0 && nuevo >= e.sobre.apartadoInicial) {
      despues = evaluarSobre(
        gasto: e.gasto,
        sobre: e.sobre.copiar(objetivo: nuevo, vencimiento: _vence),
        hoy: c.hoy,
        aportaciones: [
          AportacionDeSemana(
            sobreId: e.sobre.id,
            semana: Semana.de(c.hoy).anterior,
            asignado: e.saldoApartado - e.sobre.apartadoInicial,
            cerrada: true,
          ),
        ],
        calendario: c.datos.calendario,
        asignadoEstaSemana: e.aportacionNecesaria,
      );
    }
    return FormaDialogo(
      titulo: 'Ajustar ${e.gasto.nombre}',
      textoGuardar: 'Guardar cambio',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        CampoMonto(
          key: const ValueKey('ajustar-monto'),
          controlador: _monto,
          etiqueta: 'Cuánto cuesta este pago',
          alCambiar: (_) => setState(() {}),
        ),
        _CampoFecha(
          key: const ValueKey('ajustar-fecha'),
          inicial: c.hoy,
          etiqueta: 'Vence',
          valor: _vence,
          alCambiar: (f) => setState(() => _vence = f),
        ),
        RadioGroup<AlcanceDelAjuste>(
          groupValue: _alcance,
          onChanged: (v) => setState(() => _alcance = v!),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RadioListTile<AlcanceDelAjuste>(
                key: ValueKey('ajustar-solo-este'),
                contentPadding: EdgeInsets.zero,
                value: AlcanceDelAjuste.soloEste,
                title: Text('Solo este ciclo'),
              ),
              RadioListTile<AlcanceDelAjuste>(
                key: ValueKey('ajustar-este-y-siguientes'),
                contentPadding: EdgeInsets.zero,
                value: AlcanceDelAjuste.esteYSiguientes,
                title: Text('Este y los siguientes'),
                subtitle: Text(
                  'Cambia también el monto de los ciclos que vienen.',
                ),
              ),
            ],
          ),
        ),
        if (despues != null && cambio)
          Column(
            key: const ValueKey('ajustar-vista-previa'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Apartarías '),
                  Monto(despues.aportacionNecesaria),
                  const Text(' por semana (ahora '),
                  Monto(e.aportacionNecesaria),
                  const Text(').'),
                ],
              ),
              if (despues.aviso != null) AvisoNoAlcanza(aviso: despues.aviso!),
            ],
          ),
        const Text(
          'Si esta semana ya está activada, el cambio rige desde la semana '
          'siguiente.',
          key: ValueKey('ajustar-nota-semana'),
        ),
      ],
      alGuardar: () async {
        final v = centavosDeTexto(_monto.text)!;
        await ref
            .read(servicioPrevisionProvider)
            .ajustar(
              sobreId: e.sobre.id,
              objetivo:
                  v != e.sobre.objetivo ||
                      _alcance == AlcanceDelAjuste.esteYSiguientes
                  ? v
                  : null,
              vencimiento: _vence != e.sobre.vencimiento ? _vence : null,
              alcance: _alcance,
            );
      },
    );
  }
}

/// El aviso en pantalla «el sobre no alcanza» (P6): la nueva aportación, lo
/// que sube y las salidas, en texto. Ninguna se aplica sola.
class AvisoNoAlcanza extends StatelessWidget {
  const AvisoNoAlcanza({super.key, required this.aviso});

  final AvisoSobreNoAlcanza aviso;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      key: const ValueKey('aviso-no-alcanza'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.warning_amber_rounded, size: 18),
            Text(' El sobre no alcanza.'),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Para llegar a tiempo necesitas apartar '),
            Monto(aviso.aportacionNecesaria),
            const Text(' por semana'),
            if (aviso.aportacionActual > 0) ...[
              const Text(' (+'),
              Monto(aviso.diferencia),
              const Text(' más que ahora)'),
            ],
            const Text('.'),
          ],
        ),
        const Text('Puedes:'),
        for (final o in aviso.opciones) Text('• ${o.texto}'),
        const Text('Nada de esto se aplica solo: tú decides.'),
      ],
    ),
  );
}

// ===================================================== pagar desde el sobre

class DialogoPagarSobre extends ConsumerStatefulWidget {
  const DialogoPagarSobre({
    super.key,
    required this.contexto,
    required this.evaluacion,
  });

  final ContextoFinanzas contexto;
  final EvaluacionDeSobre evaluacion;

  @override
  ConsumerState<DialogoPagarSobre> createState() => _DialogoPagarSobreState();
}

class _DialogoPagarSobreState extends ConsumerState<DialogoPagarSobre> {
  final _forma = GlobalKey<FormState>();
  String? _movimiento;

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final e = widget.evaluacion;
    final p = ref.watch(previsionDelLibroProvider(c.libroId));
    final candidatos = gastosParaVincular(c.datos, p, e.gasto);
    Movimiento? elegido;
    for (final m in candidatos) {
      if (m.id == _movimiento) elegido = m;
    }
    final ocultos = ref.watch(montosOcultosProvider);
    return FormaDialogo(
      titulo: 'Pagar ${e.gasto.nombre}',
      textoGuardar: 'Vincular pago',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        const Text(
          'Elige el gasto que ya registraste y que pagó este sobre. No se '
          'resta dos veces de tu presupuesto.',
        ),
        if (candidatos.isEmpty)
          Column(
            key: const ValueKey('pagar-sin-gastos'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Aún no hay un gasto registrado que pueda ser este pago. '
                'Regístralo primero en Movimientos y vuelve aquí.',
              ),
              TextButton(
                key: const ValueKey('pagar-ir-movimientos'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () {
                  Navigator.pop(context);
                  context.go(SeccionFinanzas.movimientos.ruta);
                },
                child: const Text('Ir a Movimientos'),
              ),
            ],
          )
        else
          RadioGroup<String>(
            groupValue: _movimiento,
            onChanged: (v) => setState(() => _movimiento = v),
            child: Column(
              key: const ValueKey('pagar-lista'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final m in candidatos)
                  RadioListTile<String>(
                    key: ValueKey('pagar-mov-${m.id}'),
                    contentPadding: EdgeInsets.zero,
                    value: m.id,
                    title: Text(
                      '${fechaLarga(aDateTime(m.fecha))} · '
                      '${m.categoriaId == null ? 'Gasto' : c.datos.arbol.ruta(m.categoriaId!)}',
                    ),
                    subtitle: Text(
                      ocultos ? 'Monto oculto' : formatearCentavos(m.monto),
                    ),
                  ),
              ],
            ),
          ),
        if (elegido != null) _EfectoDelPago(evaluacion: e, movimiento: elegido),
      ],
      alGuardar: () async {
        final id = _movimiento;
        if (id == null) {
          throw const ErrorFinanzas('Elige el gasto que pagó este sobre.');
        }
        await ref
            .read(servicioPrevisionProvider)
            .pagarDesdeSobre(sobreId: e.sobre.id, movimientoId: id);
      },
    );
  }
}

class _EfectoDelPago extends StatelessWidget {
  const _EfectoDelPago({required this.evaluacion, required this.movimiento});

  final EvaluacionDeSobre evaluacion;
  final Movimiento movimiento;

  @override
  Widget build(BuildContext context) {
    final ef = efectoDelPagoDeSobre(
      asignadoSemanal: 0,
      saldoAlInicioDeSemana: evaluacion.saldoApartado,
      montoPagado: movimiento.monto,
      sobranteA: evaluacion.gasto.sobranteA,
    );
    return Column(
      key: const ValueKey('pagar-efecto'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Tenías apartado '),
            Monto(ef.apartadoAlPagar),
            const Text(' y pagaste '),
            Monto(ef.pagado),
            const Text('.'),
          ],
        ),
        if (ef.sobregasto > 0)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Pagaste de más: '),
              Monto(ef.sobregasto),
              const Text(
                ' cae en el sobregasto de la semana (primero se absorbe con el '
                'remanente).',
              ),
            ],
          )
        else if (ef.sobrante > 0)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Sobran '),
              Monto(ef.sobrante),
              Text(
                evaluacion.gasto.sobranteA == DestinoDelSobrante.siguienteCiclo
                    ? ': pasan al ciclo siguiente.'
                    : ': vuelven al remanente.',
              ),
            ],
          )
        else
          const Text('Pagaste justo lo apartado.'),
      ],
    );
  }
}

// ======================================================= convertir reserva

class DialogoConvertirReserva extends ConsumerStatefulWidget {
  const DialogoConvertirReserva({
    super.key,
    required this.contexto,
    required this.propuesta,
  });

  final ContextoFinanzas contexto;
  final ConversionDeReserva propuesta;

  @override
  ConsumerState<DialogoConvertirReserva> createState() =>
      _DialogoConvertirReservaState();
}

class _DialogoConvertirReservaState
    extends ConsumerState<DialogoConvertirReserva> {
  final _forma = GlobalKey<FormState>();
  late final _monto = TextEditingController(
    text: widget.propuesta.montoEstimado == null
        ? ''
        : textoDeCentavos(widget.propuesta.montoEstimado!),
  );
  final _apartado = TextEditingController();
  late int? _ciclo = widget.propuesta.cicloMeses;
  late Fecha? _vence = widget.propuesta.primerVencimiento;
  bool _sinFecha = false;
  ReglaDiaInhabil _regla = ReglaDiaInhabil.siguienteDiaHabil;
  String? _cuentaDestino;

  @override
  void dispose() {
    _monto.dispose();
    _apartado.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final r = widget.propuesta;
    return FormaDialogo(
      titulo: 'Convertir ${r.reserva.nombre}',
      textoGuardar: 'Convertir en pago grande',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Esta reserva aparta '),
            Monto(r.aportacionSemanalActual),
            const Text(' por semana ('),
            Monto(r.apartadoAnual),
            const Text(' al año).'),
          ],
        ),
        if (r.faltan.isNotEmpty)
          const Text(
            'La reserva no dice todo: completa lo que falta. No se inventa '
            'nada.',
            key: ValueKey('convertir-faltan'),
          ),
        CampoMonto(
          key: const ValueKey('convertir-monto'),
          controlador: _monto,
          etiqueta: 'Cuánto cuesta cada pago',
          alCambiar: (_) => setState(() {}),
        ),
        _campoCiclo(_ciclo, (v) => setState(() => _ciclo = v)),
        _CampoFecha(
          key: const ValueKey('convertir-fecha'),
          inicial: c.hoy,
          etiqueta: 'Primer vencimiento',
          valor: _vence,
          error: _sinFecha && _vence == null
              ? 'Elige cuándo vence el primer pago'
              : null,
          alCambiar: (f) => setState(() {
            _vence = f;
            _sinFecha = false;
          }),
        ),
        _campoRegla(_regla, (x) => setState(() => _regla = x)),
        CampoMonto(
          key: const ValueKey('convertir-apartado'),
          controlador: _apartado,
          etiqueta: 'Lo que ya tienes guardado para este pago (opcional)',
          obligatorio: false,
          alCambiar: (_) => setState(() {}),
        ),
        _campoCuentaDestino(c, _cuentaDestino, (v) => _cuentaDestino = v),
        const Text(
          'Al convertir, la reserva se da de baja para no contar doble: deja '
          'de entrar al presupuesto desde esta semana si aún no la activas y, '
          'si ya está activa, desde la siguiente. Lo ya gastado no se toca.',
          key: ValueKey('convertir-aviso-doble'),
        ),
      ],
      alGuardar: () async {
        if (_vence == null) {
          setState(() => _sinFecha = true);
          throw const ErrorFinanzas('Elige cuándo vence el primer pago.');
        }
        await ref
            .read(servicioPrevisionProvider)
            .convertirReserva(
              r,
              monto: centavosDeTexto(_monto.text)!,
              cicloMeses: _ciclo,
              vencimiento: _vence!,
              regla: _regla,
              cuentaDestinoId: _cuentaDestino,
              apartadoInicial: centavosDeTexto(_apartado.text) ?? 0,
            );
      },
    );
  }
}
