/// Importar un estado de cuenta desde un PDF (laptop; Fase 8, 6.2):
/// elegir el PDF → leer en este mismo equipo → **vista previa** → confirmar →
/// guardar. Nada se escribe antes de confirmar y el PDF no se guarda: solo los
/// bytes pasan por la memoria mientras se lee (R3, R4).
///
/// Estados: inicial, leyendo (con Cancelar), error (frase fija), «parece una
/// imagen», «no reconozco este formato» y vista previa. Si el PDF no cuadra o
/// no se reconoce, la captura a mano se abre **en blanco** (no se rellena con
/// lo que alcanzó a leerse: decisión del dueño).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../diseno/diseno.dart';
import '../estado/proveedores.dart';
import '../pantallas/comunes.dart';
import '../pantallas/fase2/dialogos_fase2.dart' show DialogoEstadoDeCuenta;
import '../pantallas/laptop/marco_laptop.dart';
import 'errores_pdf.dart';
import 'extractor_texto_pdf.dart';
import 'lector_de_pdf.dart';
import 'proveedores_importacion_pdf.dart';
import 'servicio_estado_cuenta_pdf.dart';
import 'vista_previa_pdf.dart';

/// La pantalla (dentro del marco de Finanzas de la laptop).
class PantallaImportarEstadoCuentaPdf extends StatelessWidget {
  const PantallaImportarEstadoCuentaPdf({super.key, this.tarjetaInicialId});

  /// La deuda (tarjeta) con la que se llegó desde su ficha: llega propuesta y,
  /// al leer el PDF, preseleccionada. Si no es una candidata, se ignora.
  final String? tarjetaInicialId;

  @override
  Widget build(BuildContext context) => MarcoFinanzasLaptop(
    seccion: SeccionFinanzas.importar,
    builder: (context, c) => c.permiso.comoMaestra || c.soloLecturaTotal
        ? const EstadoVacio(
            icono: Icons.lock_outline,
            mensaje:
                'La cuenta maestra solo consulta: no guarda estados de cuenta.',
          )
        : _Importador(contexto: c, tarjetaInicialId: tarjetaInicialId),
  );
}

class _Importador extends ConsumerStatefulWidget {
  const _Importador({required this.contexto, this.tarjetaInicialId});

  final ContextoFinanzas contexto;
  final String? tarjetaInicialId;

  @override
  ConsumerState<_Importador> createState() => _ImportadorState();
}

class _ImportadorState extends ConsumerState<_Importador> {
  final _motivo = TextEditingController();

  bool _leyendo = false;
  Cancelacion? _cancelacion;
  LecturaDePdf? _lectura;
  String? _errorAlElegir;

  String? _deudaId;
  bool _registrarCargos = false;
  bool _confirmoTasa = false;
  bool _guardando = false;
  ResultadoDeGuardado? _guardado;

  @override
  void dispose() {
    _cancelacion?.cancelar();
    _motivo.dispose();
    super.dispose();
  }

  void _reiniciar() {
    setState(() {
      _leyendo = false;
      _cancelacion = null;
      _lectura = null;
      _errorAlElegir = null;
      _deudaId = null;
      _registrarCargos = false;
      _confirmoTasa = false;
      _guardando = false;
      _guardado = null;
      _motivo.clear();
    });
  }

  Future<void> _elegir() async {
    final servicio = ref.read(servicioEstadoCuentaPdfProvider);
    final selector = ref.read(selectorDePdfProvider);
    final lector = ref.read(lectorDePdfProvider);
    final cancelacion = Cancelacion();
    setState(() {
      _errorAlElegir = null;
      _lectura = null;
      _guardado = null;
      _registrarCargos = false;
      _confirmoTasa = false;
      _motivo.clear();
      _leyendo = true;
      _cancelacion = cancelacion;
    });
    LecturaDePdf lectura;
    try {
      final bytes = await selector();
      if (!mounted || cancelacion.cancelada) return;
      if (bytes == null) {
        // La persona cerró el selector sin elegir nada.
        setState(() {
          _leyendo = false;
          _cancelacion = null;
        });
        return;
      }
      lectura = await lector.leer(bytes, cancelacion: cancelacion);
    } on ErrorLecturaPdf catch (e) {
      if (!mounted) return;
      setState(() {
        _leyendo = false;
        _cancelacion = null;
        _errorAlElegir = e.mensaje;
      });
      return;
    } catch (_) {
      // Nada de la excepción: podría traer una ruta.
      if (!mounted) return;
      setState(() {
        _leyendo = false;
        _cancelacion = null;
        _errorAlElegir = 'No pude abrir el selector de archivos.';
      });
      return;
    }
    if (!mounted || !identical(_cancelacion, cancelacion)) return;
    final candidatas = servicio.tarjetas(lectura.analisis?.estado);
    setState(() {
      _leyendo = false;
      _cancelacion = null;
      if (lectura.resultado == ResultadoDeLectura.cancelado) {
        _lectura = null;
        return;
      }
      _lectura = lectura;
      // La tarjeta desde la que se llegó gana; si no, la sugerida por el emisor.
      _deudaId =
          _candidataPorId(candidatas, widget.tarjetaInicialId)?.deuda.id ??
          servicio.preseleccion(candidatas)?.deuda.id;
    });
  }

  void _cancelar() {
    _cancelacion?.cancelar();
    setState(() {
      _leyendo = false;
      _cancelacion = null;
      _lectura = null;
    });
  }

  TarjetaCandidata? _candidataPorId(
    List<TarjetaCandidata> candidatas,
    String? id,
  ) {
    if (id == null) return null;
    for (final t in candidatas) {
      if (t.deuda.id == id) return t;
    }
    return null;
  }

  TarjetaCandidata? _tarjetaElegida(List<TarjetaCandidata> candidatas) {
    for (final t in candidatas) {
      if (t.deuda.id == _deudaId) return t;
    }
    return null;
  }

  void _elegirTarjeta(String? id) => setState(() {
    _deudaId = id;
    _registrarCargos = false;
    _confirmoTasa = false;
  });

  Future<void> _capturarAMano(TarjetaCandidata tarjeta) async {
    // En blanco: el diálogo no recibe nada de lo que se leyó del PDF.
    await showDialog<void>(
      context: context,
      builder: (_) => DialogoEstadoDeCuenta(deuda: tarjeta.deuda),
    );
  }

  bool _motivoListo(TarjetaCandidata? t) =>
      t == null ||
      !t.esDeLibroRepresentado ||
      motivoValido(_motivo.text.trim());

  Future<void> _guardar(
    AnalisisDeEstadoCuenta analisis,
    TarjetaCandidata tarjeta,
    VistaPreviaDeCorte vista,
  ) async {
    if (_registrarCargos && vista.cargos.isNotEmpty) {
      final acepta = await _confirmarCargos(tarjeta, vista);
      if (!acepta || !mounted) return;
    }
    setState(() => _guardando = true);
    try {
      final r = await ref
          .read(servicioEstadoCuentaPdfProvider)
          .guardar(
            analisis: analisis,
            deudaId: tarjeta.deuda.id,
            registrarCargos: _registrarCargos,
            confirmoTasa: _confirmoTasa,
            motivo: tarjeta.esDeLibroRepresentado ? _motivo.text.trim() : null,
          );
      if (!mounted) return;
      setState(() {
        _guardado = r;
        _lectura = null; // ya no se necesita lo leído
      });
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<bool> _confirmarCargos(
    TarjetaCandidata tarjeta,
    VistaPreviaDeCorte vista,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          key: const ValueKey('pdf-confirmar-cargos'),
          title: const Text('Registrar los cargos del banco'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Se registrarán como gasto financiero de '
                  '${tarjeta.titulo}, con la fecha del corte:',
                ),
                const SizedBox(height: 8),
                for (final c in vista.cargos)
                  FilaDePdf(etiqueta: c.titulo, centavos: c.centavos),
                FilaDePdf(
                  etiqueta: 'Total',
                  centavos: vista.totalDeCargos,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('pdf-cargos-cancelar'),
              onPressed: () => Navigator.pop(contexto, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('pdf-cargos-aceptar'),
              onPressed: () => Navigator.pop(contexto, true),
              child: const Text('Guardar y registrar'),
            ),
          ],
        ),
      ) ??
      false;

  // ------------------------------------------------------------------ vistas

  @override
  Widget build(BuildContext context) {
    final servicio = ref.watch(servicioEstadoCuentaPdfProvider);
    final lectura = _lectura;

    if (_guardado != null) return _Guardado(resultado: _guardado!, alOtro: _reiniciar);
    if (_leyendo) return _Leyendo(alCancelar: _cancelar);

    final estado = lectura?.analisis?.estado;
    final candidatas = servicio.tarjetas(estado);
    if (candidatas.isEmpty) return const _SinTarjetas();

    if (lectura == null) {
      return _Inicial(
        error: _errorAlElegir,
        alElegir: _elegir,
        propuesta: _candidataPorId(candidatas, widget.tarjetaInicialId),
      );
    }

    final tarjeta = _tarjetaElegida(candidatas);
    final selector = _SelectorDeTarjeta(
      candidatas: candidatas,
      elegida: _deudaId,
      alElegir: _elegirTarjeta,
    );

    final cuerpo = <Widget>[];
    final Widget barra;

    switch (lectura.resultado) {
      case ResultadoDeLectura.leido:
        final analisis = lectura.analisis!;
        final e = analisis.estado!;
        cuerpo.addAll(_vistaPrevia(analisis, e, tarjeta, selector, servicio));
        barra = _barraDeVistaPrevia(analisis, tarjeta, servicio);
      case ResultadoDeLectura.noReconocido:
        cuerpo.addAll([
          _Aviso(
            clave: 'pdf-no-reconocido',
            icono: Icons.help_outline,
            titulo: 'No reconozco este formato',
            mensaje: mensajeDeFormatoNoReconocido,
          ),
          TarjetaModulo(
            titulo: 'Captura a mano',
            icono: Icons.edit_note_outlined,
            child: _AccionesSinLectura(
              selector: selector,
              tarjeta: tarjeta,
              alCapturar: _capturarAMano,
              reporte: lectura.reporte?.aTexto(),
            ),
          ),
        ]);
        barra = _barraSimple();
      case ResultadoDeLectura.imagen:
        cuerpo.addAll([
          _Aviso(
            clave: 'pdf-imagen',
            icono: Icons.image_not_supported_outlined,
            titulo: 'Este PDF parece una imagen',
            mensaje: mensajeDePdfImagen,
          ),
          TarjetaModulo(
            titulo: 'Captura a mano',
            icono: Icons.edit_note_outlined,
            child: _AccionesSinLectura(
              selector: selector,
              tarjeta: tarjeta,
              alCapturar: _capturarAMano,
            ),
          ),
        ]);
        barra = _barraSimple();
      case ResultadoDeLectura.fallido:
      case ResultadoDeLectura.cancelado:
        cuerpo.addAll([
          _Aviso(
            clave: 'pdf-error',
            icono: Icons.error_outline,
            titulo: 'No se pudo leer este PDF',
            mensaje: lectura.mensaje ?? 'No pude leer este PDF.',
          ),
          TarjetaModulo(
            titulo: 'Captura a mano',
            icono: Icons.edit_note_outlined,
            child: _AccionesSinLectura(
              selector: selector,
              tarjeta: tarjeta,
              alCapturar: _capturarAMano,
            ),
          ),
        ]);
        barra = _barraSimple();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: ContenidoLaptop(children: cuerpo)),
        barra,
      ],
    );
  }

  List<Widget> _vistaPrevia(
    AnalisisDeEstadoCuenta analisis,
    EstadoCuentaLeido e,
    TarjetaCandidata? tarjeta,
    Widget selector,
    ServicioEstadoCuentaPdf servicio,
  ) {
    final vista = tarjeta == null || e.fechaCorte == null
        ? null
        : servicio.vistaPrevia(e, tarjeta.deuda.id);
    final puede = analisis.puedeGuardar;
    final cuadres = analisis.cuadres?.cuadres ?? const <CuadreEstadoCuenta>[];
    final advertencias = [
      for (final a in analisis.advertencias)
        // El sobregiro se explica con su cifra en los avisos de la tarjeta y
        // en el propio campo.
        if (a != AdvertenciaEstadoCuenta.sobregiro) a,
    ];
    return [
      TarjetaModulo(
        titulo: 'Lo que leí del PDF',
        icono: Icons.picture_as_pdf_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EncabezadoDeEstado(estado: e),
            CamposDelEstado(estado: e),
          ],
        ),
      ),
      TarjetaModulo(
        titulo: 'Comprobación de cifras',
        icono: Icons.fact_check_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              puede
                  ? 'Todas las cifras cuadran entre sí.'
                  : 'Las cifras de este PDF no cuadran o no se pudieron '
                        'comprobar: no se puede guardar.',
              key: const ValueKey('pdf-resumen-cuadre'),
              style: ValoresDiseno.de(context).lectura(
                tamano: 15,
                peso: FontWeight.w700,
                color: ValoresDiseno.de(context).textoFuerte,
              ),
            ),
            if (cuadres.isNotEmpty) CuadresDelEstado(cuadres: cuadres),
            if (!puede) ..._bloqueos(analisis),
          ],
        ),
      ),
      if (advertencias.isNotEmpty)
        TarjetaModulo(
          titulo: 'Avisos',
          icono: Icons.warning_amber_outlined,
          child: Column(
            key: const ValueKey('pdf-advertencias'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in advertencias)
                AvisoDePdf(texto: a.mensaje),
            ],
          ),
        ),
      TarjetaModulo(
        titulo: 'Dónde guardarlo',
        icono: Icons.credit_card_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            selector,
            if (tarjeta != null && vista != null) ...[
              if (vista.yaGuardado)
                const AvisoDePdf(
                  texto:
                      'Este corte ya está guardado con los mismos valores: '
                      'guardar otra vez no agrega nada.',
                ),
              for (final a in vista.avisos)
                AvisoDePdf(
                  key: ValueKey('pdf-aviso-${a.id.name}'),
                  texto: a.texto,
                  cifras: a.cifras,
                  icono: iconoDeAviso(a.id),
                  accion: a.abrirFicha
                      ? TextButton(
                          key: const ValueKey('pdf-abrir-ficha'),
                          onPressed: () =>
                              context.push(SeccionFinanzas.cuentas.ruta),
                          child: const Text('Abrir la ficha'),
                        )
                      : null,
                ),
              if (puede) ..._opciones(tarjeta, vista),
            ],
            if (!puede)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _BotonCapturarAMano(
                  tarjeta: tarjeta,
                  alCapturar: _capturarAMano,
                ),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _bloqueos(AnalisisDeEstadoCuenta analisis) {
    final v = ValoresDiseno.de(context);
    final vistos = <String>{};
    return [
      Padding(
        padding: EdgeInsets.only(top: v.espacio),
        child: Text(
          'Qué falló',
          style: v.lectura(tamano: 14, peso: FontWeight.w700),
        ),
      ),
      for (final b in analisis.bloqueos)
        if (vistos.add(b.codigoCompleto))
          Padding(
            padding: EdgeInsets.only(top: v.espacio * 0.5),
            child: Text(
              '${b.mensaje} (${b.codigoCompleto})',
              style: v.lectura(tamano: 13),
            ),
          ),
    ];
  }

  List<Widget> _opciones(TarjetaCandidata tarjeta, VistaPreviaDeCorte vista) {
    return [
      if (vista.cargos.isNotEmpty) ...[
        CheckboxListTile(
          key: const ValueKey('pdf-casilla-cargos'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _registrarCargos,
          onChanged: _guardando
              ? null
              : (x) => setState(() => _registrarCargos = x ?? false),
          title: const Text(
            'También registrar los intereses, comisiones e IVA del banco '
            'como gasto',
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in vista.cargos)
                FilaDePdf(etiqueta: c.titulo, centavos: c.centavos),
              if (vista.cargosYaRegistrados)
                const Text('Estos cargos ya están registrados.'),
            ],
          ),
        ),
      ],
      if (vista.requiereConfirmarTasa)
        CheckboxListTile(
          key: const ValueKey('pdf-confirmar-tasa'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _confirmoTasa,
          onChanged: _guardando
              ? null
              : (x) => setState(() => _confirmoTasa = x ?? false),
          title: const Text(
            'Confirmo guardar el corte con la tasa que dice el PDF',
          ),
        ),
      if (tarjeta.esDeLibroRepresentado)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            key: const ValueKey('pdf-motivo'),
            controller: _motivo,
            enabled: !_guardando,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Motivo (libro de Papá)',
              errorText: errorDeMotivo(_motivo.text),
            ),
          ),
        ),
    ];
  }

  Widget _barraSimple() => _BarraDeAcciones(
    children: [
      OutlinedButton.icon(
        key: const ValueKey('pdf-otro'),
        onPressed: _reiniciar,
        icon: const Icon(Icons.folder_open_outlined),
        label: const Text('Elegir otro PDF'),
      ),
    ],
  );

  Widget _barraDeVistaPrevia(
    AnalisisDeEstadoCuenta analisis,
    TarjetaCandidata? tarjeta,
    ServicioEstadoCuentaPdf servicio,
  ) {
    final e = analisis.estado!;
    final vista = tarjeta == null || e.fechaCorte == null
        ? null
        : servicio.vistaPrevia(e, tarjeta.deuda.id);
    final listo =
        analisis.puedeGuardar &&
        tarjeta != null &&
        vista != null &&
        _motivoListo(tarjeta) &&
        (!vista.requiereConfirmarTasa || _confirmoTasa) &&
        !_guardando;
    return _BarraDeAcciones(
      children: [
        TextButton(
          key: const ValueKey('pdf-descartar'),
          onPressed: _guardando ? null : _reiniciar,
          child: const Text('Descartar'),
        ),
        FilledButton.icon(
          key: const ValueKey('pdf-guardar'),
          onPressed: listo ? () => _guardar(analisis, tarjeta, vista) : null,
          icon: const Icon(Icons.save_outlined),
          label: Text(
            _guardando
                ? 'Guardando…'
                : _registrarCargos
                ? 'Guardar y registrar cargos'
                : 'Guardar estado de cuenta',
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- piezas

class _Inicial extends StatelessWidget {
  const _Inicial({
    required this.error,
    required this.alElegir,
    this.propuesta,
  });

  final String? error;
  final VoidCallback alElegir;

  /// La tarjeta con la que se llegó desde su ficha, si la hay.
  final TarjetaCandidata? propuesta;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return ContenidoLaptop(
      children: [
        TarjetaModulo(
          titulo: 'Importar un estado de cuenta (PDF)',
          icono: Icons.picture_as_pdf_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Elige el PDF que descargaste de la banca en línea. Se lee en '
                'este equipo: el archivo no se guarda ni se envía a ningún '
                'lado. Antes de guardar vas a ver lo que leí y si las cifras '
                'cuadran.',
                style: v.lectura(tamano: 14),
              ),
              if (propuesta != null)
                Padding(
                  padding: EdgeInsets.only(top: v.espacio),
                  child: Text(
                    'Tarjeta propuesta: ${propuesta!.titulo} '
                    '(${propuesta!.libroNombre}). Podrás cambiarla antes de '
                    'guardar.',
                    key: const ValueKey('pdf-tarjeta-propuesta'),
                    style: v.lectura(tamano: 14),
                  ),
                ),
              SizedBox(height: v.espacio * 2),
              FilledButton.icon(
                key: const ValueKey('pdf-elegir'),
                onPressed: alElegir,
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('Elegir el PDF…'),
              ),
              if (error != null)
                Padding(
                  padding: EdgeInsets.only(top: v.espacio * 2),
                  child: _Aviso(
                    clave: 'pdf-error-elegir',
                    icono: Icons.error_outline,
                    titulo: 'No se pudo abrir el PDF',
                    mensaje: error!,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Leyendo extends StatelessWidget {
  const _Leyendo({required this.alCancelar});

  final VoidCallback alCancelar;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('pdf-leyendo'),
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const EstadoCargando(mensaje: 'Leyendo el PDF en este equipo…'),
      TextButton(
        key: const ValueKey('pdf-cancelar'),
        onPressed: alCancelar,
        child: const Text('Cancelar'),
      ),
    ],
  );
}

class _SinTarjetas extends StatelessWidget {
  const _SinTarjetas();

  @override
  Widget build(BuildContext context) => const EstadoVacio(
    key: ValueKey('pdf-sin-tarjetas'),
    icono: Icons.credit_card_off_outlined,
    mensaje: 'No hay una tarjeta de crédito donde guardar el estado.',
    detalle:
        'Registra primero la tarjeta en Compromisos y deudas. Solo quien '
        'lleva el libro de la tarjeta puede guardar su estado de cuenta.',
  );
}

class _Guardado extends StatelessWidget {
  const _Guardado({required this.resultado, required this.alOtro});

  final ResultadoDeGuardado resultado;
  final VoidCallback alOtro;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final r = resultado;
    return ContenidoLaptop(
      children: [
        TarjetaModulo(
          key: const ValueKey('pdf-guardado'),
          titulo: r.yaEstaba ? 'Ya estaba guardado' : 'Guardado',
          icono: Icons.task_alt,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.yaEstaba
                    ? 'Este corte ya estaba guardado con los mismos valores: '
                          'no se agregó nada.'
                    : 'Se guardó el estado de cuenta con corte al '
                          '${fechaConAnio(r.estado.fechaCorte)}.',
                style: v.lectura(tamano: 15),
              ),
              if (r.cargosCreados > 0)
                Padding(
                  padding: EdgeInsets.only(top: v.espacio),
                  child: Text(
                    r.cargosCreados == 1
                        ? 'Se registró 1 cargo del banco como gasto.'
                        : 'Se registraron ${r.cargosCreados} cargos del banco '
                              'como gasto.',
                    style: v.lectura(tamano: 15),
                  ),
                ),
              SizedBox(height: v.espacio * 2),
              Wrap(
                spacing: v.espacio * 2,
                runSpacing: v.espacio,
                children: [
                  FilledButton(
                    key: const ValueKey('pdf-otro'),
                    onPressed: alOtro,
                    child: const Text('Importar otro estado'),
                  ),
                  OutlinedButton(
                    key: const ValueKey('pdf-ver-deudas'),
                    onPressed: () => context.go(SeccionFinanzas.deudas.ruta),
                    child: const Text('Ir a Deudas'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.clave,
    required this.icono,
    required this.titulo,
    required this.mensaje,
  });

  final String clave;
  final IconData icono;
  final String titulo;
  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: ValueKey(clave),
        padding: EdgeInsets.all(v.espacio * 2),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.borde),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: v.alerta),
            SizedBox(width: v.espacio * 1.5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: v.titulo(tamano: 16)),
                  SizedBox(height: v.espacio * 0.5),
                  Text(mensaje, style: v.lectura(tamano: 14)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El selector de tarjeta (con el libro, para distinguir las del mismo nombre).
class _SelectorDeTarjeta extends StatelessWidget {
  const _SelectorDeTarjeta({
    required this.candidatas,
    required this.elegida,
    required this.alElegir,
  });

  final List<TarjetaCandidata> candidatas;
  final String? elegida;
  final ValueChanged<String?> alElegir;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: const InputDecoration(labelText: 'Tarjeta donde se guarda'),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: const ValueKey('pdf-tarjeta'),
        isExpanded: true,
        value: elegida,
        hint: const Text('Elige la tarjeta'),
        items: [
          for (final t in candidatas)
            DropdownMenuItem(
              value: t.deuda.id,
              child: Text(
                '${t.titulo} · ${t.libroNombre}'
                '${t.sugerida ? ' (coincide con el PDF)' : ''}',
                softWrap: true,
              ),
            ),
        ],
        onChanged: alElegir,
      ),
    ),
  );
}

class _BotonCapturarAMano extends StatelessWidget {
  const _BotonCapturarAMano({required this.tarjeta, required this.alCapturar});

  final TarjetaCandidata? tarjeta;
  final Future<void> Function(TarjetaCandidata) alCapturar;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: OutlinedButton.icon(
      key: const ValueKey('pdf-capturar-a-mano'),
      onPressed: tarjeta == null ? null : () => alCapturar(tarjeta!),
      icon: const Icon(Icons.edit_note_outlined),
      label: const Text('Capturar a mano (en blanco)'),
    ),
  );
}

/// Lo que se ofrece cuando el PDF no se pudo leer: tarjeta, captura en blanco
/// y, si hay, el reporte de forma para leerlo en pantalla.
class _AccionesSinLectura extends StatelessWidget {
  const _AccionesSinLectura({
    required this.selector,
    required this.tarjeta,
    required this.alCapturar,
    this.reporte,
  });

  final Widget selector;
  final TarjetaCandidata? tarjeta;
  final Future<void> Function(TarjetaCandidata) alCapturar;
  final String? reporte;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'La captura a mano se abre en blanco: no se rellena con lo que se '
          'alcanzó a leer.',
          style: v.lectura(tamano: 14),
        ),
        SizedBox(height: v.espacio * 1.5),
        selector,
        SizedBox(height: v.espacio * 1.5),
        Wrap(
          spacing: v.espacio * 2,
          runSpacing: v.espacio,
          children: [
            _BotonCapturarAMano(tarjeta: tarjeta, alCapturar: alCapturar),
          ],
        ),
        if (reporte != null) ...[
          SizedBox(height: v.espacio * 1.5),
          // Finanzas no usa el portapapeles (D3): el reporte se lee en pantalla.
          Text(
            'Reporte de forma (solo tokens y conteos, sin datos tuyos):',
            style: v.lectura(tamano: 14),
          ),
          SizedBox(height: v.espacio / 2),
          Text(
            reporte!,
            key: const ValueKey('pdf-reporte-forma'),
            style: v.lectura(tamano: 13),
          ),
        ],
      ],
    );
  }
}

/// Barra fija abajo: Guardar siempre a la vista, aunque la letra sea grande.
class _BarraDeAcciones extends StatelessWidget {
  const _BarraDeAcciones({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Material(
      color: v.panel,
      elevation: 2,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: v.espacio * 3,
            vertical: v.espacio,
          ),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: v.espacio * 2,
            runSpacing: v.espacio,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}
