/// La tarjeta del **modo pareja o equipo** con su interruptor «Salgo con mi
/// pareja» y las seis fases de `FaseModoPareja`: no disponible (no dibuja
/// nada), sin conexión, apagado, esperando, con oferta y activo.
///
/// Dice con palabras qué se compartiría (día, hora y duración prevista) y qué
/// **nunca** (ruta, ubicación, distancia, bicicleta, contacto). Dejar de
/// compartir pide confirmación y explica que se cierra para las dos personas y
/// se borra lo compartido. Todo lleva icono y palabra, nunca solo color; los
/// controles miden 48 dp o más.
library;

import 'package:flutter/material.dart';

import '../componentes/tarjeta_modulo.dart';
import '../superficies.dart';
import '../valores_diseno.dart';
import 'piezas_pareja.dart';
import 'textos_pareja.dart';
import 'tipos_pareja.dart';

/// La tarjeta del modo pareja.
///
/// **Acciones** (todas opcionales; sin ellas el control se ve apagado):
/// - [alConceder] con el `id` de la persona: activar (fase apagado) o aceptar
///   una oferta (fase con oferta).
/// - [alRechazar] con el `id` de quien ofreció.
/// - [alRevocar]: dejar de compartir; **ya confirmado** por la persona en el
///   diálogo de esta tarjeta.
class TarjetaModoPareja extends StatefulWidget {
  const TarjetaModoPareja({
    super.key,
    required this.fase,
    this.nombreDeLaPareja,
    this.invitadaA,
    this.ofertas = const [],
    this.candidatas = const [],
    this.puedeActivar = true,
    this.puedeRevocar = true,
    this.estado = EstadoVistaPareja.listo,
    this.mensajes = const MensajesEstadoPareja(),
    this.alConceder,
    this.alRechazar,
    this.alRevocar,
    this.alReintentar,
  });

  /// La fase del modo pareja en este equipo.
  final FasePareja fase;

  /// El nombre de la pareja: **solo con el vínculo vigente** (fase activo).
  final String? nombreDeLaPareja;

  /// A quién le ofrecí y aún no acepta (fase esperando); opcional.
  final String? invitadaA;

  /// Quienes me ofrecieron y aún no acepto (fase con oferta).
  final List<OfertaParejaVista> ofertas;

  /// Personas del hogar a quienes puedo ofrecer (fase apagado). Con una sola,
  /// el interruptor la usa; con varias, se elige primero.
  final List<OfertaParejaVista> candidatas;

  /// Este equipo puede activar y aceptar (la laptop no: solo ve y revoca).
  final bool puedeActivar;

  /// Este equipo puede dejar de compartir.
  final bool puedeRevocar;

  /// `cargando` y `error` reemplazan el cuerpo; `listo` usa [fase].
  final EstadoVistaPareja estado;
  final MensajesEstadoPareja mensajes;

  /// Activar (apagado) o aceptar (con oferta), con el `id` de la persona.
  final ValueChanged<String>? alConceder;

  /// Rechazar la oferta de la persona con ese `id`.
  final ValueChanged<String>? alRechazar;

  /// Dejar de compartir (ya confirmado).
  final VoidCallback? alRevocar;

  /// Para *sin conexión* y *error*.
  final VoidCallback? alReintentar;

  @override
  State<TarjetaModoPareja> createState() => _EstadoTarjetaModoPareja();
}

class _EstadoTarjetaModoPareja extends State<TarjetaModoPareja> {
  String? _elegida;

  @override
  void initState() {
    super.initState();
    _ajustarElegida();
  }

  @override
  void didUpdateWidget(TarjetaModoPareja anterior) {
    super.didUpdateWidget(anterior);
    _ajustarElegida();
  }

  /// Con una sola candidata se usa sola; si la elegida ya no existe, se quita.
  void _ajustarElegida() {
    final c = widget.candidatas;
    if (c.length == 1) {
      _elegida = c.first.id;
    } else if (_elegida != null && !c.any((x) => x.id == _elegida)) {
      _elegida = null;
    }
  }

  Future<void> _dejarDeCompartir({required bool esperando}) async {
    final ok = await confirmarDejarDeCompartir(
      context,
      nombre: widget.nombreDeLaPareja,
      esperando: esperando,
    );
    if (ok && mounted) widget.alRevocar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    if (w.fase == FasePareja.noDisponible) return const SizedBox.shrink();
    final efectivo =
        w.estado == EstadoVistaPareja.sinConexion ||
            w.fase == FasePareja.sinConexion
        ? EstadoVistaPareja.sinConexion
        : w.estado;
    if (efectivo == EstadoVistaPareja.cargando ||
        efectivo == EstadoVistaPareja.sinConexion ||
        efectivo == EstadoVistaPareja.error) {
      return TarjetaModulo(
        titulo: TextosPareja.tituloTarjeta,
        icono: Icons.group_outlined,
        child: CuerpoEstadoPareja(
          estado: efectivo,
          mensajes: w.mensajes,
          alReintentar: w.alReintentar,
        ),
      );
    }
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final cuerpo = switch (w.fase) {
      FasePareja.apagado => _apagado(context, v),
      FasePareja.esperando => _esperando(context, v),
      FasePareja.conOferta => _conOferta(context, v),
      FasePareja.activo => _activo(context, v),
      _ => const SizedBox.shrink(),
    };
    return TarjetaModulo(
      titulo: TextosPareja.tituloTarjeta,
      icono: Icons.group_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: e * 0.5),
          cuerpo,
        ],
      ),
    );
  }

  // --- Fases -----------------------------------------------------------------

  Widget _interruptor(
    ValoresDiseno v, {
    required bool encendido,
    required String estadoTexto,
    required ValueChanged<bool>? alCambiar,
  }) => SwitchListTile(
    key: const ValueKey('pareja-interruptor'),
    contentPadding: EdgeInsets.zero,
    value: encendido,
    onChanged: alCambiar,
    title: Text(
      TextosPareja.interruptor,
      style: v.lectura(tamano: 16, peso: FontWeight.w700, color: v.textoFuerte),
    ),
    subtitle: Text(estadoTexto, style: v.lectura(tamano: 14, color: v.texto)),
  );

  Widget _apagado(BuildContext context, ValoresDiseno v) {
    final w = widget;
    final e = v.espacio;
    final hayCandidatas = w.candidatas.isNotEmpty;
    final puede = w.puedeActivar && w.alConceder != null && hayCandidatas;
    final elegida = _elegida;
    final porElegir = w.candidatas.length > 1 && elegida == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _interruptor(
          v,
          encendido: false,
          estadoTexto: TextosPareja.estadoApagado,
          alCambiar: puede && elegida != null
              ? (_) => w.alConceder!(elegida)
              : null,
        ),
        SizedBox(height: e),
        Text(
          TextosPareja.apagadoIntro,
          style: v.lectura(tamano: 14, color: v.texto),
        ),
        SizedBox(height: e * 1.5),
        const _QueSeComparte(conjugacion: _Conjugacion.condicional),
        if (!w.puedeActivar) ...[
          SizedBox(height: e * 1.5),
          const LineaConIconoPareja(
            icono: Icons.laptop_outlined,
            texto: TextosPareja.soloVerDesdeLaptop,
            fuerte: true,
          ),
        ] else if (!hayCandidatas) ...[
          SizedBox(height: e * 1.5),
          const LineaConIconoPareja(
            icono: Icons.person_search_outlined,
            texto: TextosPareja.sinCandidatas,
            fuerte: true,
          ),
        ] else if (w.candidatas.length > 1) ...[
          SizedBox(height: e * 2),
          Text(TextosPareja.elegirParejaEtiqueta, style: v.etiquetaPanel()),
          SizedBox(height: e),
          Wrap(
            spacing: e,
            runSpacing: e,
            children: [
              for (final c in w.candidatas)
                _OpcionPersona(
                  texto: c.nombre,
                  etiquetaAccesible: FrasesPareja.elegirA(c.nombre),
                  seleccionada: c.id == elegida,
                  alTocar: () => setState(() => _elegida = c.id),
                ),
            ],
          ),
          if (porElegir) ...[
            SizedBox(height: e),
            Text(
              TextosPareja.elegirParejaAyuda,
              style: v.lectura(tamano: 13.5, color: v.textoTenue),
            ),
          ],
        ],
      ],
    );
  }

  Widget _esperando(BuildContext context, ValoresDiseno v) {
    final w = widget;
    final e = v.espacio;
    final invitada = w.invitadaA;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _interruptor(
          v,
          encendido: true,
          estadoTexto: TextosPareja.estadoEsperando,
          alCambiar: w.puedeRevocar && w.alRevocar != null
              ? (_) => _dejarDeCompartir(esperando: true)
              : null,
        ),
        SizedBox(height: e),
        if (invitada != null && invitada.isNotEmpty) ...[
          Text(
            FrasesPareja.seLoOfreciste(invitada),
            style: v.lectura(
              tamano: 14,
              peso: FontWeight.w600,
              color: v.textoFuerte,
            ),
          ),
          SizedBox(height: e * 0.5),
        ],
        Text(
          TextosPareja.esperandoDetalle,
          style: v.lectura(tamano: 14, color: v.texto),
        ),
        SizedBox(height: e * 1.5),
        const _QueSeComparte(conjugacion: _Conjugacion.condicional),
        if (w.puedeRevocar && w.alRevocar != null) ...[
          SizedBox(height: e * 2),
          OutlinedButton.icon(
            key: const ValueKey('pareja-retirar'),
            onPressed: () => _dejarDeCompartir(esperando: true),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionPareja),
            ),
            icon: const Icon(Icons.undo, size: 20),
            label: const Text(TextosPareja.retirarOferta),
          ),
        ],
      ],
    );
  }

  Widget _conOferta(BuildContext context, ValoresDiseno v) {
    final w = widget;
    final e = v.espacio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < w.ofertas.length; i++) ...[
          if (i > 0) SizedBox(height: e * 1.5),
          _OfertaVista(
            oferta: w.ofertas[i],
            puedeAceptar: w.puedeActivar && w.alConceder != null,
            alAceptar: () => w.alConceder?.call(w.ofertas[i].id),
            alRechazar: w.alRechazar == null
                ? null
                : () => w.alRechazar!(w.ofertas[i].id),
          ),
        ],
        SizedBox(height: e * 1.5),
        Text(
          TextosPareja.ofertaDetalle,
          style: v.lectura(tamano: 14, color: v.texto),
        ),
        SizedBox(height: e * 1.5),
        const _QueSeComparte(conjugacion: _Conjugacion.nunca),
        SizedBox(height: e * 1.5),
        const LineaConIconoPareja(
          icono: Icons.info_outline,
          texto: TextosPareja.aunNoSeComparteNada,
          fuerte: true,
        ),
        if (!w.puedeActivar) ...[
          SizedBox(height: e),
          const LineaConIconoPareja(
            icono: Icons.laptop_outlined,
            texto: TextosPareja.necesitasElTelefono,
            fuerte: true,
          ),
        ],
      ],
    );
  }

  Widget _activo(BuildContext context, ValoresDiseno v) {
    final w = widget;
    final e = v.espacio;
    final puede = w.puedeRevocar && w.alRevocar != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _interruptor(
          v,
          encendido: true,
          estadoTexto: FrasesPareja.compartiendoCon(w.nombreDeLaPareja),
          alCambiar: puede ? (_) => _dejarDeCompartir(esperando: false) : null,
        ),
        SizedBox(height: e),
        Text(
          TextosPareja.activoDetalle,
          style: v.lectura(tamano: 14, color: v.texto),
        ),
        SizedBox(height: e * 1.5),
        const _QueSeComparte(conjugacion: _Conjugacion.presente),
        if (puede) ...[
          SizedBox(height: e * 2),
          OutlinedButton.icon(
            key: const ValueKey('pareja-dejar'),
            onPressed: () => _dejarDeCompartir(esperando: false),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionPareja),
            ),
            icon: const Icon(Icons.link_off, size: 20),
            label: const Text(TextosPareja.dejarDeCompartir),
          ),
        ],
      ],
    );
  }
}

// --- Piezas de la tarjeta ------------------------------------------------------

enum _Conjugacion { condicional, presente, nunca }

/// Qué se comparte (o compartiría) y qué **nunca**, con icono y palabras.
class _QueSeComparte extends StatelessWidget {
  const _QueSeComparte({required this.conjugacion});

  final _Conjugacion conjugacion;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return Semantics(
      container: true,
      explicitChildNodes: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (conjugacion != _Conjugacion.nunca) ...[
            LineaConIconoPareja(
              icono: Icons.check_circle_outline,
              color: v.exito,
              texto: conjugacion == _Conjugacion.presente
                  ? TextosPareja.seComparte
                  : TextosPareja.seCompartiria,
            ),
            SizedBox(height: e),
          ],
          LineaConIconoPareja(
            icono: Icons.block,
            color: v.alerta,
            texto: TextosPareja.nuncaSeComparte,
            fuerte: true,
          ),
          if (conjugacion == _Conjugacion.condicional) ...[
            SizedBox(height: e),
            const LineaConIconoPareja(
              icono: Icons.handshake_outlined,
              texto: TextosPareja.dosAceptan,
            ),
          ],
        ],
      ),
    );
  }
}

/// Una oferta de una persona: su frase y *Aceptar* y *Rechazar* (56 dp).
class _OfertaVista extends StatelessWidget {
  const _OfertaVista({
    required this.oferta,
    required this.puedeAceptar,
    required this.alAceptar,
    required this.alRechazar,
  });

  final OfertaParejaVista oferta;
  final bool puedeAceptar;
  final VoidCallback alAceptar;
  final VoidCallback? alRechazar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(v.acento.withValues(alpha: 0.08), v.panel),
        border: Border.all(color: v.acento, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioMediano),
      ),
      child: Padding(
        padding: EdgeInsets.all(e * 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            LineaConIconoPareja(
              icono: Icons.mail_outline,
              color: v.acento,
              fuerte: true,
              texto: FrasesPareja.ofertaDe(oferta.nombre),
            ),
            SizedBox(height: e * 1.5),
            Wrap(
              spacing: e,
              runSpacing: e,
              children: [
                Semantics(
                  button: true,
                  enabled: puedeAceptar,
                  onTap: puedeAceptar ? alAceptar : null,
                  label: FrasesPareja.aceptarOfertaDe(oferta.nombre),
                  excludeSemantics: true,
                  child: FilledButton.icon(
                    key: ValueKey('pareja-aceptar-${oferta.id}'),
                    onPressed: puedeAceptar ? alAceptar : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(
                        zonaTactilPareja,
                        altoAccionPareja,
                      ),
                    ),
                    icon: const Icon(Icons.check, size: 20),
                    label: const Text(TextosPareja.aceptar),
                  ),
                ),
                Semantics(
                  button: true,
                  enabled: alRechazar != null,
                  onTap: alRechazar,
                  label: FrasesPareja.rechazarOfertaDe(oferta.nombre),
                  excludeSemantics: true,
                  child: OutlinedButton.icon(
                    key: ValueKey('pareja-rechazar-${oferta.id}'),
                    onPressed: alRechazar,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(
                        zonaTactilPareja,
                        altoAccionPareja,
                      ),
                    ),
                    icon: const Icon(Icons.close, size: 20),
                    label: const Text(TextosPareja.rechazar),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Una persona que se puede elegir como pareja: 48 dp o más. La elegida lleva
/// marca de verificación, borde grueso y la palabra «seleccionado» para el
/// lector de pantalla, no solo color.
class _OpcionPersona extends StatelessWidget {
  const _OpcionPersona({
    required this.texto,
    required this.etiquetaAccesible,
    required this.seleccionada,
    required this.alTocar,
  });

  final String texto;
  final String etiquetaAccesible;
  final bool seleccionada;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(v.radioMediano),
      side: BorderSide(
        color: seleccionada ? v.acento : v.borde,
        width: v.grosorBorde + (seleccionada ? 1 : 0),
      ),
    );
    return Semantics(
      button: true,
      selected: seleccionada,
      inMutuallyExclusiveGroup: true,
      onTap: alTocar,
      label: etiquetaAccesible,
      excludeSemantics: true,
      child: Material(
        color: seleccionada ? v.chipSeleccionado : v.panel,
        shape: forma,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: zonaTactilPareja,
              minWidth: zonaTactilPareja,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: e * 1.5,
                vertical: e * 0.75,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    seleccionada ? Icons.check : Icons.person_outline,
                    size: 18,
                    color: seleccionada ? v.acento : v.textoTenue,
                  ),
                  SizedBox(width: e * 0.5),
                  Flexible(
                    child: Text(
                      texto,
                      style: v.lectura(
                        tamano: 14.5,
                        peso: seleccionada ? FontWeight.w700 : FontWeight.w500,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- Confirmación de dejar de compartir -------------------------------------------

/// El contenido de la confirmación de **dejar de compartir**: explica que se
/// cierra para las dos personas y que se borra lo compartido (o, si todavía
/// se espera a que acepte, que solo se retira la oferta). Dos botones de 56 dp.
class ConfirmacionDejarDeCompartir extends StatelessWidget {
  const ConfirmacionDejarDeCompartir({
    super.key,
    this.nombre,
    this.esperando = false,
    this.alConfirmar,
    this.alCancelar,
  });

  /// El nombre de la pareja vigente; `null` si se espera a que acepte.
  final String? nombre;

  /// Todavía no aceptó: solo se retira la oferta, sin nada que borrar.
  final bool esperando;
  final VoidCallback? alConfirmar;
  final VoidCallback? alCancelar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final titulo = esperando
        ? TextosPareja.retirarOferta
        : FrasesPareja.confirmaTituloCon(nombre);
    final cuerpo = esperando
        ? TextosPareja.confirmaCuerpoEsperando
        : TextosPareja.confirmaCuerpoActivo;
    return Padding(
      padding: EdgeInsets.all(e * 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(titulo, style: v.titulo(tamano: 19)),
          ),
          SizedBox(height: e * 1.5),
          Text(cuerpo, style: v.lectura(tamano: 15, color: v.texto)),
          SizedBox(height: e * 2),
          FilledButton(
            key: const ValueKey('pareja-confirmar-dejar'),
            onPressed: alConfirmar,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionPareja),
            ),
            child: Text(
              esperando
                  ? TextosPareja.retirarOferta
                  : TextosPareja.dejarDeCompartir,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(height: e),
          OutlinedButton(
            key: const ValueKey('pareja-confirmar-seguir'),
            onPressed: alCancelar,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionPareja),
            ),
            child: Text(
              esperando
                  ? TextosPareja.confirmaMantener
                  : TextosPareja.confirmaSeguir,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// Abre la confirmación de dejar de compartir y devuelve `true` si la persona
/// confirmó. Sin respuesta (tocar fuera) es `false`: nada se borra.
Future<bool> confirmarDejarDeCompartir(
  BuildContext context, {
  String? nombre,
  bool esperando = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (contexto) => Dialog(
      child: SingleChildScrollView(
        child: ConfirmacionDejarDeCompartir(
          nombre: nombre,
          esperando: esperando,
          alConfirmar: () => Navigator.of(contexto).pop(true),
          alCancelar: () => Navigator.of(contexto).pop(false),
        ),
      ),
    ),
  );
  return r ?? false;
}
