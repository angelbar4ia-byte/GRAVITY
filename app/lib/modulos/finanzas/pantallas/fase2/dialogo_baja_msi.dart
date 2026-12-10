/// «Dar de baja el MSI» (P-C12, aprobada el 10/dic/2026; migración 20261167).
///
/// Es para **errores de captura**: la compra a meses se registró por error o ya
/// no existe. **No es pagar antes de tiempo** (eso será otra operación: la
/// liquidación anticipada). El servidor agrega el contraasiento de la apertura
/// de la cuenta del MSI con el motivo y lo desactiva; no borra nada.
///
/// - Motivo **obligatorio** de 3 a 200 caracteres (`motivoValido`).
/// - **Confirmación explícita:** una casilla que dice que no se puede deshacer.
/// - Con **pagos vivos** el servidor rechaza la baja: el diálogo lo explica en
///   español (nunca el texto ni el código del servidor), lista cada pago y da
///   acceso directo a anularlo con su contraasiento. La baja nunca anula pagos
///   por su cuenta.
/// - Necesita señal (no va por la cola): sin señal el botón queda desactivado y
///   el diálogo dice por qué.
/// - Botones de 48 dp, textos sin culpa, nada depende solo del color.
/// - El monto de cada pago respeta el modo privado; nada se manda a voz ni IA.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien,
        BolsaAhorro,
        NivelFondo,
        NivelAlerta;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../casos_uso/pagos_de_msi.dart';
import '../../datos/baja_msi.dart';
import '../../datos/repositorio.dart' show ErrorFinanzas;
import '../../estado/proveedores.dart';
import '../../estado/proveedores_fase2.dart';
import '../comunes.dart';
import '../fila_movimiento.dart' show anularConMotivo;

/// Un pago o ajuste vivo de la compra, tal como lo ve la persona.
class PagoParaAnular {
  const PagoParaAnular({
    required this.id,
    required this.fechaTexto,
    required this.centavos,
    this.concepto,
  });

  final String id;
  final String fechaTexto;
  final int centavos;

  /// «Pago», «Ajuste»…
  final String? concepto;
}

// ----------------------------------------------------------------- textos

const String tituloBajaMsi = 'Dar de baja el MSI';

const String textoBajaMsiParaQue =
    'Úsalo solo si esta compra a meses se registró por error o ya no existe. '
    'No sirve para pagarla antes de tiempo: para eso se registra un pago.';

const String textoBajaMsiNoBorra =
    'No se borra nada: se agrega un contraasiento con tu motivo y la compra '
    'sale de tus deudas.';

const String etiquetaMotivoBajaMsi = 'Motivo (obligatorio, de 3 a 200 letras)';

const String textoBajaMsiConfirmar =
    'Entiendo que no se puede deshacer: si la necesito, la registro de nuevo.';

const String textoBajaMsiConPagosTitulo = 'Primero anula los pagos';

const String textoBajaMsiConPagos =
    'Esta compra a meses ya tiene pagos o ajustes registrados. Antes de darla '
    'de baja, anula cada uno con su contraasiento; después vuelve aquí. La baja '
    'no anula pagos por su cuenta.';

const String textoBajaMsiConPagosSinLista =
    'No veo aquí cuáles son. Abre Movimientos, busca los pagos de esta compra '
    'y anúlalos con su motivo.';

const String textoBajaMsiSinSenal =
    'Sin señal: puedes revisar, pero la baja necesita conexión.';

/// `true` si [mensaje] es el que la app da cuando el servidor rechaza la baja
/// por pagos vivos (`mensajeBajaMsiConPagos`).
bool esRechazoPorPagosVivos(String mensaje) =>
    mensaje == mensajeBajaMsiConPagos;

// ----------------------------------------------------------------- vista

/// El diálogo, sin depender del servicio: recibe lo que muestra y lo que
/// ejecuta. Lo usan [DialogoBajaMsi] (conectado) y las pruebas.
class DialogoBajaMsiVista extends StatefulWidget {
  const DialogoBajaMsiVista({
    super.key,
    required this.comercio,
    this.detalle,
    this.pagos = const [],
    required this.alDarDeBaja,
    this.alAnularPago,
    this.sinSenal = false,
  });

  /// Comercio de la compra a meses.
  final String comercio;

  /// Una línea de apoyo («12 meses · 1 de oct»).
  final String? detalle;

  /// Los pagos y ajustes vivos que hay que anular antes.
  final List<PagoParaAnular> pagos;

  /// Da de baja con el [motivo] ya limpio. Lanza [ErrorFinanzas] con un mensaje
  /// en español si no se pudo. Al terminar bien, el diálogo se cierra con `true`.
  final Future<void> Function(String motivo) alDarDeBaja;

  /// Lleva a anular [pago] (la hoja de anulación de siempre). Nulo: sin acceso
  /// directo (por ejemplo, sin permiso de escribir).
  final Future<void> Function(PagoParaAnular pago)? alAnularPago;

  /// No hay conexión: revisar sí, dar de baja no.
  final bool sinSenal;

  @override
  State<DialogoBajaMsiVista> createState() => _BajaMsiState();
}

class _BajaMsiState extends State<DialogoBajaMsiVista> {
  final _motivo = TextEditingController();
  bool _entiende = false;
  bool _guardando = false;
  String? _error;

  /// El servidor dijo que hay pagos vivos (aunque aquí no se vean todavía).
  bool _rechazoPorPagos = false;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  bool get _motivoValido =>
      _motivo.text.trim().length >= motivoBajaMsiMinimo &&
      _motivo.text.trim().length <= motivoBajaMsiMaximo &&
      motivoValido(_motivo.text);

  bool get _hayPagos => widget.pagos.isNotEmpty || _rechazoPorPagos;

  bool get _puedeConfirmar =>
      !_guardando &&
      !widget.sinSenal &&
      !_hayPagos &&
      _motivoValido &&
      _entiende;

  Future<void> _confirmar() async {
    final navegador = Navigator.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.alDarDeBaja(_motivo.text.trim());
      navegador.pop(true);
      return;
    } on ErrorFinanzas catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        if (esRechazoPorPagosVivos(e.mensaje)) {
          _rechazoPorPagos = true;
        } else {
          _error = e.mensaje;
        }
      });
    } catch (_) {
      // Nunca el texto crudo de un error: un mensaje propio.
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = mensajeBajaMsiGenerico;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final tema = Theme.of(context);
    final estiloTexto = v.lectura(tamano: 14, color: v.texto);
    final errorMotivo = errorDeMotivo(_motivo.text);
    return AlertDialog(
      scrollable: true,
      title: Semantics(header: true, child: const Text(tituloBajaMsi)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.comercio,
              key: const ValueKey('baja-msi-comercio'),
              style: v.lectura(
                tamano: 15,
                peso: FontWeight.w600,
                color: v.textoFuerte,
              ),
            ),
            if (widget.detalle != null)
              Text(
                widget.detalle!,
                style: v.lectura(tamano: 13, color: v.textoTenue),
              ),
            SizedBox(height: e),
            Text(
              textoBajaMsiParaQue,
              key: const ValueKey('baja-msi-para-que'),
              style: estiloTexto,
            ),
            SizedBox(height: e * 0.5),
            Text(textoBajaMsiNoBorra, style: estiloTexto),
            if (widget.sinSenal) ...[
              SizedBox(height: e),
              _Nota(
                key: const ValueKey('baja-msi-sin-senal'),
                icono: Icons.cloud_off_outlined,
                color: v.alerta,
                texto: textoBajaMsiSinSenal,
              ),
            ],
            if (_hayPagos) ...[
              SizedBox(height: e),
              _PanelConPagos(
                pagos: widget.pagos,
                alAnularPago: widget.alAnularPago,
              ),
            ],
            SizedBox(height: e * 1.5),
            TextField(
              key: const ValueKey('baja-msi-motivo'),
              controller: _motivo,
              enabled: !_guardando,
              maxLength: motivoBajaMsiMaximo,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: etiquetaMotivoBajaMsi,
                errorText: errorMotivo,
                errorMaxLines: 4,
              ),
            ),
            CheckboxListTile(
              key: const ValueKey('baja-msi-entiendo'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _entiende,
              onChanged: _guardando
                  ? null
                  : (x) => setState(() => _entiende = x ?? false),
              title: Text(textoBajaMsiConfirmar, style: estiloTexto),
            ),
            if (_error != null) ...[
              SizedBox(height: e * 0.5),
              _Nota(
                key: const ValueKey('baja-msi-error'),
                icono: Icons.error_outline,
                color: tema.colorScheme.error,
                texto: _error!,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('baja-msi-cancelar'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('baja-msi-confirmar'),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _puedeConfirmar ? _confirmar : null,
          child: Text(_guardando ? 'Dando de baja…' : 'Dar de baja'),
        ),
      ],
    );
  }
}

/// Una nota corta con icono y texto (no depende solo del color).
class _Nota extends StatelessWidget {
  const _Nota({
    super.key,
    required this.icono,
    required this.color,
    required this.texto,
  });

  final IconData icono;
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 20, color: color),
          SizedBox(width: v.espacio),
          Expanded(
            child: Text(texto, style: v.lectura(tamano: 14, color: v.texto)),
          ),
        ],
      ),
    );
  }
}

/// Lo que dice el diálogo cuando hay pagos vivos: por qué no se puede todavía y
/// cuáles pagos anular, cada uno con su acceso directo.
class _PanelConPagos extends StatelessWidget {
  const _PanelConPagos({required this.pagos, required this.alAnularPago});

  final List<PagoParaAnular> pagos;
  final Future<void> Function(PagoParaAnular pago)? alAnularPago;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: const ValueKey('baja-msi-con-pagos'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.alerta, width: v.grosorBorde + 1),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: EdgeInsets.all(e * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: v.alerta, size: 20),
                  SizedBox(width: e),
                  Expanded(
                    child: Text(
                      textoBajaMsiConPagosTitulo,
                      style: v.lectura(
                        tamano: 14,
                        peso: FontWeight.w600,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: e * 0.5),
              Text(
                textoBajaMsiConPagos,
                style: v.lectura(tamano: 14, color: v.texto),
              ),
              if (pagos.isEmpty) ...[
                SizedBox(height: e * 0.5),
                Text(
                  textoBajaMsiConPagosSinLista,
                  key: const ValueKey('baja-msi-sin-lista'),
                  style: v.lectura(tamano: 13, color: v.textoTenue),
                ),
              ],
              for (final p in pagos)
                Padding(
                  key: ValueKey('baja-msi-pago-${p.id}'),
                  padding: EdgeInsets.only(top: e),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: e,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${p.concepto ?? 'Pago'} del ${p.fechaTexto}',
                            style: v.lectura(tamano: 14, color: v.texto),
                          ),
                          Monto(
                            p.centavos,
                            estilo: v.numero(
                              tamano: 14,
                              peso: FontWeight.w600,
                              color: v.textoFuerte,
                            ),
                          ),
                        ],
                      ),
                      if (alAnularPago != null)
                        TextButton(
                          key: ValueKey('baja-msi-anular-${p.id}'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () => alAnularPago!(p),
                          child: const Text('Anular este pago'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- conectado

/// El diálogo conectado al servicio y a los datos del libro: la lista de pagos
/// vivos se recalcula sola cuando se anula uno.
class DialogoBajaMsi extends ConsumerWidget {
  const DialogoBajaMsi({super.key, required this.msiId});

  final String msiId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(contextoFinanzasProvider).value;
    final msi = c?.datos.msi.where((m) => m.id == msiId).firstOrNull;
    final hayRed = ref.watch(hayRedProvider);
    if (c == null || msi == null) {
      // La compra ya no está (otra persona la dio de baja): se avisa y se cierra.
      return AlertDialog(
        title: const Text(tituloBajaMsi),
        content: const Text('Esta compra a meses ya no está en la lista.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cerrar'),
          ),
        ],
      );
    }
    final vivos = pagosVivosDeMsi(c.datos, msi);
    final porId = {for (final m in vivos) m.id: m};
    final puedeAnular = c.puedeEscribir;
    return DialogoBajaMsiVista(
      comercio: msi.comercio ?? 'Compra a meses',
      detalle: '${msi.mensualidades} meses · ${textoFecha(msi.fechaCompra)}',
      sinSenal: !hayRed,
      pagos: [
        for (final m in vivos)
          PagoParaAnular(
            id: m.id,
            fechaTexto: textoFecha(m.fecha),
            centavos: m.monto,
            concepto: m.tipo == TipoMovimiento.pagoDeuda ? 'Pago' : 'Ajuste',
          ),
      ],
      alAnularPago: puedeAnular
          ? (pago) async {
              final m = porId[pago.id];
              if (m != null) await anularConMotivo(context, ref, m);
            }
          : null,
      alDarDeBaja: (motivo) async {
        await ref
            .read(servicioFase2Provider)
            .darDeBajaMsi(msiId: msiId, motivo: motivo);
      },
    );
  }
}

/// Abre «Dar de baja el MSI» para la compra [msiId]. Devuelve `true` si se dio
/// de baja.
Future<bool> mostrarBajaDeMsi(BuildContext context, String msiId) async {
  final dada =
      await showDialog<bool>(
        context: context,
        builder: (_) => DialogoBajaMsi(msiId: msiId),
      ) ??
      false;
  if (dada && context.mounted) {
    avisar(context, 'La compra a meses se dio de baja. No se borró nada.');
  }
  return dada;
}
