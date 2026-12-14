/// La tarjeta de un traspaso por voz (spec fase-8 voz total, 7): depósito,
/// retiro, transferencia entre cuentas propias, pago de tarjeta o propuesta a
/// otra persona. El monto va en grande y en letra; origen y destino en renglones
/// separados con una flecha (la dirección en ámbar si el verbo fue ambiguo);
/// **se confirma con un toque** y la voz nunca lo hace (D8).
///
/// Con los montos ocultos, ni el monto ni su letra se dibujan (S8).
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

import '../../../../diseno/diseno.dart';
import '../../estado/proveedores_transferencias.dart'
    show subcuentasCasaProvider;
import '../../pantallas/registro/aviso_limite_tarjeta.dart';
import '../../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../monto_en_letra.dart';
import 'tarjeta_voz.dart' show NombresVoz;
import 'textos_voz.dart';

class TarjetaTraspasoVoz extends ConsumerWidget {
  const TarjetaTraspasoVoz({
    super.key,
    required this.borrador,
    required this.conv,
    required this.ocultos,
    required this.focoConfirmar,
    required this.alElegir,
    required this.alConfirmar,
    required this.alQuitar,
    required this.alReconocer,
  });

  final BorradorTraspaso borrador;
  final Conversacion conv;
  final bool ocultos;
  final FocusNode? focoConfirmar;
  final void Function(PreguntaDeTraspaso, String) alElegir;
  final VoidCallback alConfirmar;
  final VoidCallback alQuitar;
  final void Function(TipoAviso) alReconocer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final n = NombresVoz(conv.ctx);
    final b = borrador;
    final centavos = b.monto.valor;
    final avisos = [
      for (final a in conv.avisosTraspaso)
        if (a.borradorId == b.id) a,
    ];
    final pregunta = preguntaDeTraspaso(conv.ctx, b);
    final puede = conv.puedeConfirmarTraspaso(b.id);
    final ambar = b.direccionAmbar;
    final ruta = b.ruta;
    final textoMonto = centavos == null
        ? 'Sin monto'
        : ocultos
        ? montoOculto
        : formatearCentavos(centavos);
    Widget renglon(String rotulo, String valor, {bool resaltar = false}) =>
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: zonaTactilMinima),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  rotulo,
                  style: v.lectura(tamano: 13, color: v.textoTenue),
                ),
              ),
              if (resaltar) ...[
                Icon(Icons.warning_amber_rounded, color: v.alerta, size: 18),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  valor,
                  style: v.lectura(
                    tamano: 16,
                    peso: FontWeight.w600,
                    color: resaltar ? v.alerta : v.textoFuerte,
                  ),
                ),
              ),
            ],
          ),
        );
    final destinoTexto = b.esPropuesta
        ? (ruta == null ? '' : _rutaTexto(ruta))
        : n.cuenta(b.destino.valor);
    return Semantics(
      container: true,
      label:
          '${tituloDeTraspaso(b.tipo)}. ${centavos == null || ocultos ? 'Monto oculto' : montoEnLetra(centavos)}. '
          '${b.esPropuesta ? destinoTexto : 'De ${n.cuenta(b.origen.valor)} a $destinoTexto'}.',
      child: DecoratedBox(
        key: ValueKey('traspaso-${b.id}'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: ambar ? v.alerta : v.borde, width: 1.5),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    b.esPropuesta
                        ? Icons.send_outlined
                        : Icons.swap_horiz_rounded,
                    size: 20,
                    color: v.textoTenue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tituloDeTraspaso(b.tipo),
                      style: v.lectura(
                        tamano: 15,
                        peso: FontWeight.w700,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('traspaso-quitar-${b.id}'),
                    tooltip: 'Quitar',
                    constraints: const BoxConstraints(
                      minWidth: zonaTactilMinima,
                      minHeight: zonaTactilMinima,
                    ),
                    onPressed: alQuitar,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  textoMonto,
                  maxLines: 1,
                  style: v.numero(
                    tamano: 34,
                    peso: FontWeight.w700,
                    color: v.textoFuerte,
                  ),
                ),
              ),
              if (centavos != null)
                Text(
                  ocultos ? 'Monto oculto' : montoEnLetra(centavos),
                  key: ValueKey('traspaso-letra-${b.id}'),
                  style: v.lectura(tamano: 14, color: v.textoTenue),
                ),
              const SizedBox(height: 4),
              if (b.esPropuesta) ...[
                renglon(
                  'Sale de',
                  b.origen.valor == null ? 'Falta' : n.cuenta(b.origen.valor),
                  resaltar: b.origen.confianza == Confianza.probable,
                ),
                renglon('Ruta', destinoTexto),
                if (b.subcuentaId != null)
                  _NombreSubcuenta(id: b.subcuentaId!),
                Text(
                  textoPropuestaAviso,
                  style: v.lectura(tamano: 13, color: v.texto),
                ),
                if (!ref.watch(hayRedProvider))
                  Text(
                    textoPropuestaEnCola,
                    key: ValueKey('traspaso-sin-senal-${b.id}'),
                    style: v.lectura(tamano: 13, color: v.texto),
                  ),
              ] else ...[
                renglon(
                  'Sale de',
                  b.origen.valor == null ? 'Falta' : n.cuenta(b.origen.valor),
                  resaltar: ambar,
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 24),
                  child: Icon(Icons.arrow_downward, size: 18),
                ),
                renglon(
                  'Entra a',
                  b.destino.valor == null ? 'Falta' : n.cuenta(b.destino.valor),
                  resaltar: ambar,
                ),
              ],
              for (final a in avisos) _AvisoTraspaso(
                aviso: a,
                alReconocer: () => alReconocer(a.tipo),
                alQuitar: alQuitar,
              ),
              if (pregunta != null) ...[
                const SizedBox(height: 8),
                Text(
                  textoDePreguntaDeTraspaso(pregunta.tipo),
                  key: ValueKey('traspaso-pregunta-${b.id}'),
                  style: v.lectura(
                    tamano: 15,
                    peso: FontWeight.w600,
                    color: v.textoFuerte,
                  ),
                ),
                if (pregunta.tipo == PreguntaDeTraspaso.subcuenta)
                  _BotonesSubcuenta(
                    alElegir: (id) => alElegir(PreguntaDeTraspaso.subcuenta, id),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final o in pregunta.opciones)
                        OutlinedButton(
                          key: ValueKey('traspaso-op-${b.id}-${o.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(
                              zonaTactilMinima,
                              zonaTactilMinima,
                            ),
                          ),
                          onPressed: () => alElegir(pregunta.tipo, o.id),
                          child: Text(
                            ocultos && o.centavos != null
                                ? montoOculto
                                : o.etiqueta,
                          ),
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: 8),
              FilledButton(
                key: ValueKey('traspaso-confirmar-${b.id}'),
                focusNode: focoConfirmar,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(zonaTactilMinima),
                ),
                onPressed: puede ? alConfirmar : null,
                child: Text(b.esPropuesta ? 'Proponer' : 'Confirmar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _rutaTexto(RutaVoz r) => switch (r) {
  RutaVoz.parejaADueno => 'De ti al dueño',
  RutaVoz.duenoACasa => 'De ti a la casa',
  RutaVoz.parejaACasa => 'De ti a la casa',
};

class _NombreSubcuenta extends ConsumerWidget {
  const _NombreSubcuenta({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final nombre = ref
        .watch(subcuentasCasaProvider)
        .value
        ?.where((s) => s.id == id)
        .firstOrNull
        ?.nombre;
    return Text(
      nombre == null ? 'Subcuenta elegida' : 'Subcuenta: $nombre',
      style: v.lectura(tamano: 14, color: v.texto),
    );
  }
}

class _BotonesSubcuenta extends ConsumerWidget {
  const _BotonesSubcuenta({required this.alElegir});
  final void Function(String) alElegir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subs = ref.watch(subcuentasCasaProvider);
    return subs.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(8),
        child: Text('Buscando subcuentas…'),
      ),
      error: (_, _) => const Text('No pude cargar las subcuentas.'),
      data: (lista) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final s in lista)
            OutlinedButton(
              key: ValueKey('traspaso-subcuenta-${s.id}'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
              ),
              onPressed: () => alElegir(s.id),
              child: Text(s.nombre),
            ),
        ],
      ),
    );
  }
}

class _AvisoTraspaso extends StatelessWidget {
  const _AvisoTraspaso({
    required this.aviso,
    required this.alReconocer,
    required this.alQuitar,
  });
  final AvisoDeLote aviso;
  final VoidCallback alReconocer;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final rojo = aviso.bloquea;
    final color = rojo ? v.peligro : v.alerta;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: DecoratedBox(
          key: ValueKey('aviso-${aviso.tipo.name}-${aviso.borradorId}'),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(v.radioChico),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      rojo ? Icons.error_outline : Icons.warning_amber_rounded,
                      color: color,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tituloDeAvisoDeLote(aviso.tipo),
                        style: v.lectura(
                          tamano: 15,
                          peso: FontWeight.w700,
                          color: v.textoFuerte,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  detalleDeAvisoDeLote(aviso.tipo),
                  style: v.lectura(tamano: 13, color: v.texto),
                ),
                if (aviso.tipo == TipoAviso.noCabeEnTarjeta &&
                    aviso.exceso != null) ...[
                  const SizedBox(height: 8),
                  AvisoLimiteTarjeta(exceso: aviso.exceso!),
                ],
                if (aviso.pideSegundoToque)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                          key: ValueKey(
                            'reconocer-${aviso.tipo.name}-${aviso.borradorId}',
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(
                              zonaTactilMinima,
                              zonaTactilMinima,
                            ),
                          ),
                          onPressed: alReconocer,
                          child: Text(botonDeAvisoDeLote(aviso.tipo)),
                        ),
                        if (aviso.tipo == TipoAviso.posibleDuplicado)
                          TextButton(
                            onPressed: alQuitar,
                            child: const Text('Quitar'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
