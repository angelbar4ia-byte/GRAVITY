/// «No es de esta tarjeta» para el vínculo de conciliación de una compra a meses
/// (MSI): la persona marca que esa compra, o la línea del estado que se le
/// parece, **no corresponde a esta tarjeta**.
///
/// - **Nota opcional** de 1 a 120 caracteres (D36, `notaVinculoMaxima`). Vacía
///   o solo con espacios cuenta como «sin nota». Pasada de 120, se explica y no
///   se deja confirmar (no se recorta en silencio).
/// - La nota no se manda a ningún aviso ni a la bitácora; el diálogo pide no
///   escribir montos ni números de cuenta.
/// - No cambia ni borra la compra: si está ligada a la tarjeta equivocada, se
///   corrige en su ficha. Es una marca más reciente (solo agregar).
/// - Confirmación explícita, botones de 48 dp, errores en español sin códigos.
///
/// **No está conectado a ninguna pantalla todavía:** la especificación (13.7 y
/// CE39) no ofrece «no es de esta tarjeta» para un MSI en esta entrega, y el
/// servidor no tiene un valor de `como` que lo represente (la nota solo se
/// admite con `revisado_ok` o `error_anulado`). Ver el reporte del agente.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show notaVinculoMaxima;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;

import '../../../../diseno/diseno.dart';
import '../../datos/repositorio.dart' show ErrorFinanzas;

const String tituloNoEsDeEstaTarjeta = 'No es de esta tarjeta';

const String textoNoEsDeEstaTarjeta =
    'Marca que esta compra a meses no corresponde a esta tarjeta. Dejará de '
    'aparecer como algo por revisar en su estado de cuenta.';

const String textoNoEsDeEstaTarjetaNoCambia =
    'No se borra ni se cambia la compra. Si quedó ligada a la tarjeta '
    'equivocada, corrígelo en su ficha.';

const String etiquetaNotaNoEsDeEstaTarjeta =
    'Nota (opcional, de 1 a 120 letras)';

const String ayudaNotaNoEsDeEstaTarjeta =
    'Sin montos ni números de cuenta. La nota no se manda en avisos.';

const String errorNotaNoEsDeEstaTarjeta =
    'La nota admite hasta $notaVinculoMaxima letras. Acórtala o bórrala.';

const String mensajeNoEsDeEstaTarjetaGenerico =
    'No se pudo guardar. Inténtalo de nuevo.';

const String textoNoEsDeEstaTarjetaSinSenal =
    'Sin señal: puedes revisar, pero guardar necesita conexión.';

/// La nota lista para guardar: sin espacios en las puntas, o `null` si no
/// escribió nada.
String? notaDeVinculoLimpia(String texto) {
  final limpia = texto.trim();
  return limpia.isEmpty ? null : limpia;
}

/// `true` si [texto] sirve como nota opcional (vacía, o de 1 a
/// [notaVinculoMaxima] letras).
bool notaDeVinculoValida(String texto) =>
    texto.trim().runes.length <= notaVinculoMaxima;

class DialogoNoEsDeEstaTarjetaMsi extends StatefulWidget {
  const DialogoNoEsDeEstaTarjetaMsi({
    super.key,
    this.comercio,
    required this.alConfirmar,
    this.sinSenal = false,
  });

  /// Comercio de la compra a meses (para que se vea de cuál se trata).
  final String? comercio;

  /// Guarda la marca con la [nota] (o `null`). Lanza [ErrorFinanzas] con un
  /// mensaje en español si no se pudo. Al terminar bien, el diálogo se cierra
  /// con `true`.
  final Future<void> Function(String? nota) alConfirmar;

  /// Sin conexión: revisar sí, guardar no.
  final bool sinSenal;

  @override
  State<DialogoNoEsDeEstaTarjetaMsi> createState() => _NoEsDeEstaState();
}

class _NoEsDeEstaState extends State<DialogoNoEsDeEstaTarjetaMsi> {
  final _nota = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  bool get _puedeConfirmar =>
      !_guardando && !widget.sinSenal && notaDeVinculoValida(_nota.text);

  Future<void> _confirmar() async {
    final navegador = Navigator.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.alConfirmar(notaDeVinculoLimpia(_nota.text));
      navegador.pop(true);
      return;
    } on ErrorFinanzas catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    } catch (_) {
      // Nunca el texto crudo de un error.
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = mensajeNoEsDeEstaTarjetaGenerico;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final estilo = v.lectura(tamano: 14, color: v.texto);
    final demasiado = !notaDeVinculoValida(_nota.text);
    return AlertDialog(
      scrollable: true,
      title: Semantics(
        header: true,
        child: const Text(tituloNoEsDeEstaTarjeta),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.comercio != null && widget.comercio!.trim().isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: e),
                child: Text(
                  widget.comercio!,
                  key: const ValueKey('no-es-de-tarjeta-comercio'),
                  style: v.lectura(
                    tamano: 15,
                    peso: FontWeight.w600,
                    color: v.textoFuerte,
                  ),
                ),
              ),
            Text(textoNoEsDeEstaTarjeta, style: estilo),
            SizedBox(height: e * 0.5),
            Text(textoNoEsDeEstaTarjetaNoCambia, style: estilo),
            if (widget.sinSenal) ...[
              SizedBox(height: e),
              _Linea(
                key: const ValueKey('no-es-de-tarjeta-sin-senal'),
                icono: Icons.cloud_off_outlined,
                color: v.alerta,
                texto: textoNoEsDeEstaTarjetaSinSenal,
              ),
            ],
            SizedBox(height: e * 1.5),
            TextField(
              key: const ValueKey('no-es-de-tarjeta-nota'),
              controller: _nota,
              enabled: !_guardando,
              minLines: 1,
              maxLines: 3,
              maxLength: notaVinculoMaxima,
              // Sin recorte silencioso: si se pasa, se dice y no se confirma.
              maxLengthEnforcement: MaxLengthEnforcement.none,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: etiquetaNotaNoEsDeEstaTarjeta,
                helperText: ayudaNotaNoEsDeEstaTarjeta,
                helperMaxLines: 3,
                errorText: demasiado ? errorNotaNoEsDeEstaTarjeta : null,
                errorMaxLines: 3,
              ),
            ),
            if (_error != null) ...[
              SizedBox(height: e * 0.5),
              _Linea(
                key: const ValueKey('no-es-de-tarjeta-error'),
                icono: Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
                texto: _error!,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('no-es-de-tarjeta-cancelar'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('no-es-de-tarjeta-confirmar'),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _puedeConfirmar ? _confirmar : null,
          child: Text(
            _guardando ? 'Guardando…' : 'Sí, no es de esta tarjeta',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({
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

/// Abre el diálogo. Devuelve `true` si se confirmó y [alConfirmar] terminó bien.
Future<bool> mostrarNoEsDeEstaTarjetaMsi(
  BuildContext context, {
  String? comercio,
  required Future<void> Function(String? nota) alConfirmar,
  bool sinSenal = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => DialogoNoEsDeEstaTarjetaMsi(
        comercio: comercio,
        alConfirmar: alConfirmar,
        sinSenal: sinSenal,
      ),
    ) ??
    false;
