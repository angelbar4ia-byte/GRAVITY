/// La tarjeta de un movimiento de voz (spec fase-8 registro por voz, 3.3): el
/// monto en grande y **en letra**, los campos tocables de 48 dp, el ámbar
/// «Revisa» y el rojo «Falta» siempre con icono y palabra (nunca solo color), y
/// los avisos de calidad. Una tarjeta de **ticket** lleva varias líneas.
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

import '../../../../diseno/diseno.dart';
import '../../pantallas/comunes.dart' show textoFecha;
import '../../pantallas/registro/aviso_limite_tarjeta.dart';
import '../monto_en_letra.dart';
import 'textos_voz.dart';

enum CampoTarjeta {
  monto,
  categoria,
  cuenta,
  fecha,
  comercio,
  quienPago,
  paraQuien,
  libro,
}

/// Lo que dice cada campo, con sus nombres reales (solo para la pantalla).
class NombresVoz {
  const NombresVoz(this.ctx);
  final ContextoDeVoz ctx;

  String categoria(String? id) =>
      id == null ? 'Por clasificar' : ctx.categorias.ruta(id);
  String cuenta(String? id) => ctx.cuenta(id)?.nombre ?? 'Sin cuenta';
  String libro(String? id) => ctx.libro(id)?.nombre ?? 'Sin libro';
  String persona(String? id) => id == null
      ? 'Nadie'
      : id == ctx.personaId
      ? 'Tú'
      : (ctx.persona(id)?.nombre ?? 'Otra persona');
  String fecha(Fecha? f) {
    if (f == null) return 'Sin fecha';
    if (f == ctx.hoy) return 'Hoy';
    if (f == ctx.hoy.sumarDias(-1)) return 'Ayer';
    return textoFecha(f);
  }
}

/// Cómo se lee la tarjeta con el lector de pantalla (prueba 54): una frase.
String frasePara(
  List<BorradorMovimiento> lineas,
  NombresVoz n, {
  required bool ocultos,
}) {
  final b = lineas.first;
  final total = lineas.fold<int>(0, (s, l) => s + (l.monto.valor ?? 0));
  final tipo = b.tipo == TipoBorrador.ingresoExtra
      ? 'Ingreso extra'
      : lineas.length > 1
      ? 'Ticket de ${lineas.length} líneas'
      : 'Gasto';
  final monto = total == 0
      ? 'sin monto'
      : ocultos
      ? 'de monto oculto'
      : 'de ${montoEnLetra(total).toLowerCase()}';
  final partes = [
    '$tipo $monto',
    if (b.tipo == TipoBorrador.gasto && lineas.length == 1)
      n.categoria(b.categoria.valor).replaceAll('›', ','),
    'cuenta ${n.cuenta(b.cuenta.valor)}',
    n.fecha(b.fecha.valor).toLowerCase(),
  ];
  final falta = _marcasDe(b).entries.map((e) => e.value.frase).toList();
  return '${partes.join(', ')}.${falta.isEmpty ? '' : ' ${falta.join('. ')}'}';
}

enum _Marca {
  ninguna(''),
  revisa('Revisa'),
  falta('Falta');

  const _Marca(this.palabra);
  final String palabra;

  String get frase => palabra;
}

Map<CampoTarjeta, _Marca> _marcasDe(BorradorMovimiento b) {
  _Marca de<T>(CampoVoz<T> c, {bool obligatorio = false}) {
    if (c.valor == null && (obligatorio || c.confianza == Confianza.faltante)) {
      return obligatorio ? _Marca.falta : _Marca.ninguna;
    }
    if (c.pideRespuesta) return _Marca.revisa;
    if (c.esAmbar) return _Marca.revisa;
    return _Marca.ninguna;
  }

  final m = {
    CampoTarjeta.monto: de(b.monto, obligatorio: true),
    CampoTarjeta.categoria: de(b.categoria),
    CampoTarjeta.cuenta: de(b.cuenta, obligatorio: true),
    CampoTarjeta.fecha: de(b.fecha),
    CampoTarjeta.quienPago: de(b.realizadoPor),
    CampoTarjeta.libro: de(b.libro, obligatorio: true),
  };
  return {
    for (final e in m.entries)
      if (e.value != _Marca.ninguna) e.key: e.value,
  };
}

class TarjetaVoz extends StatelessWidget {
  const TarjetaVoz({
    super.key,
    required this.lineas,
    required this.nombres,
    required this.avisos,
    required this.ocultos,
    required this.alEditar,
    required this.alQuitar,
    required this.alReconocer,
    this.mostrarLibro = false,
  });

  /// Una línea (movimiento) o varias (ticket).
  final List<BorradorMovimiento> lineas;
  final NombresVoz nombres;
  final List<AvisoDeLote> avisos;
  final bool ocultos;
  final void Function(CampoTarjeta campo, BorradorMovimiento borrador)
  alEditar;
  final VoidCallback alQuitar;
  final void Function(BorradorMovimiento borrador, TipoAviso tipo) alReconocer;

  /// Hay más de un libro donde escribir: se muestra el campo «Libro».
  final bool mostrarLibro;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final b = lineas.first;
    final esIngreso = b.tipo == TipoBorrador.ingresoExtra;
    final ticket = lineas.length > 1;
    final total = lineas.fold<int>(0, (s, l) => s + (l.monto.valor ?? 0));
    final hayRojo = lineas.any(
      (l) => _marcasDe(l).values.any((m) => m == _Marca.falta),
    );
    final bloqueada = avisos.any((a) => a.bloquea);
    final borde = hayRojo || bloqueada ? v.peligro : v.borde;
    return Semantics(
      container: true,
      label: frasePara(lineas, nombres, ocultos: ocultos),
      child: ExcludeSemantics(
        excluding: false,
        child: Material(
          color: v.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(v.radioMediano),
            side: BorderSide(color: borde, width: v.grosorBorde + 0.5),
          ),
          child: Padding(
            padding: EdgeInsets.all(e * 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      esIngreso ? Icons.savings_outlined : Icons.payments_outlined,
                      size: 20,
                      color: v.acento,
                    ),
                    SizedBox(width: e),
                    Expanded(
                      child: Text(
                        esIngreso
                            ? 'Ingreso extra'
                            : ticket
                            ? 'Ticket · ${lineas.length} líneas'
                            : 'Gasto',
                        style: v.lectura(
                          tamano: 14,
                          peso: FontWeight.w600,
                          color: v.textoTenue,
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('tarjeta-quitar-${b.id}'),
                      tooltip: 'Quitar esta tarjeta',
                      constraints: const BoxConstraints(
                        minWidth: zonaTactilMinima,
                        minHeight: zonaTactilMinima,
                      ),
                      icon: const Icon(Icons.close),
                      onPressed: alQuitar,
                    ),
                  ],
                ),
                if (ticket)
                  for (final l in lineas) _LineaDeTicket(
                    borrador: l,
                    nombres: nombres,
                    ocultos: ocultos,
                    alEditar: alEditar,
                  )
                else
                  _Monto(
                    borrador: b,
                    ocultos: ocultos,
                    alEditar: alEditar,
                  ),
                if (ticket) ...[
                  SizedBox(height: e),
                  Text(
                    ocultos ? 'Total $montoOculto' : 'Total ${formatearCentavos(total)}',
                    style: v.numero(
                      tamano: 16,
                      peso: FontWeight.w600,
                      color: v.textoFuerte,
                    ),
                  ),
                ],
                SizedBox(height: e),
                _Campos(
                  borrador: b,
                  nombres: nombres,
                  esIngreso: esIngreso,
                  ticket: ticket,
                  mostrarLibro: mostrarLibro,
                  alEditar: alEditar,
                ),
                for (final a in avisos) ...[
                  SizedBox(height: e),
                  _AvisoDeTarjeta(
                    aviso: a,
                    ocultos: ocultos,
                    alReconocer: () => alReconocer(b, a.tipo),
                    alQuitar: alQuitar,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Monto extends StatelessWidget {
  const _Monto({
    required this.borrador,
    required this.ocultos,
    required this.alEditar,
  });
  final BorradorMovimiento borrador;
  final bool ocultos;
  final void Function(CampoTarjeta, BorradorMovimiento) alEditar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final centavos = borrador.monto.valor;
    final marca = _marcasDe(borrador)[CampoTarjeta.monto];
    final texto = centavos == null
        ? 'Sin monto'
        : ocultos
        ? montoOculto
        : formatearCentavos(centavos);
    return InkWell(
      key: ValueKey('campo-monto-${borrador.id}'),
      onTap: () => alEditar(CampoTarjeta.monto, borrador),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: zonaTactilMinima),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // El monto se encoge antes de partirse (3.7, punto 2).
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                texto,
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
                key: ValueKey('monto-en-letra-${borrador.id}'),
                style: v.lectura(tamano: 14, color: v.textoTenue),
              ),
            if (marca != null) _MarcaDeCampo(marca: marca),
          ],
        ),
      ),
    );
  }
}

class _LineaDeTicket extends StatelessWidget {
  const _LineaDeTicket({
    required this.borrador,
    required this.nombres,
    required this.ocultos,
    required this.alEditar,
  });
  final BorradorMovimiento borrador;
  final NombresVoz nombres;
  final bool ocultos;
  final void Function(CampoTarjeta, BorradorMovimiento) alEditar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final c = borrador.monto.valor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            key: ValueKey('campo-monto-${borrador.id}'),
            style: TextButton.styleFrom(
              minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
            ),
            onPressed: () => alEditar(CampoTarjeta.monto, borrador),
            child: Text(
              c == null
                  ? 'Sin monto'
                  : ocultos
                  ? montoOculto
                  : formatearCentavos(c),
              style: v.numero(tamano: 18, color: v.textoFuerte),
            ),
          ),
          TextButton(
            key: ValueKey('campo-categoria-${borrador.id}'),
            style: TextButton.styleFrom(
              minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
            ),
            onPressed: () => alEditar(CampoTarjeta.categoria, borrador),
            child: Text(
              nombres.categoria(borrador.categoria.valor),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _Campos extends StatelessWidget {
  const _Campos({
    required this.borrador,
    required this.nombres,
    required this.esIngreso,
    required this.ticket,
    required this.mostrarLibro,
    required this.alEditar,
  });
  final BorradorMovimiento borrador;
  final NombresVoz nombres;
  final bool esIngreso;
  final bool ticket;
  final bool mostrarLibro;
  final void Function(CampoTarjeta, BorradorMovimiento) alEditar;

  @override
  Widget build(BuildContext context) {
    final b = borrador;
    final marcas = _marcasDe(b);
    final paraQuien = b.paraQuien.valor;
    final dicta = nombres.ctx.personaId;
    final campos = <(CampoTarjeta, String, String)>[
      if (!esIngreso && !ticket)
        (
          CampoTarjeta.categoria,
          'Categoría',
          nombres.categoria(b.categoria.valor),
        ),
      (
        CampoTarjeta.cuenta,
        esIngreso ? 'Entra a' : 'Cuenta',
        b.cuenta.valor == null ? 'Elige una cuenta' : nombres.cuenta(b.cuenta.valor),
      ),
      (CampoTarjeta.fecha, 'Fecha', nombres.fecha(b.fecha.valor)),
      if (!esIngreso)
        (
          CampoTarjeta.comercio,
          'Comercio',
          b.comercio.valor ?? 'Sin comercio',
        ),
      if (b.realizadoPor.valor != null && b.realizadoPor.valor != dicta)
        (
          CampoTarjeta.quienPago,
          'Quién pagó',
          nombres.persona(b.realizadoPor.valor),
        ),
      if (paraQuien != null)
        (CampoTarjeta.paraQuien, 'Para quién', nombres.persona(paraQuien)),
      if (mostrarLibro)
        (CampoTarjeta.libro, 'Libro', nombres.libro(b.libro.valor)),
    ];
    // A letra grande o en pantalla angosta, un campo por fila de ancho
    // completo (3.7, punto 1); si cabe, en pares.
    return LayoutBuilder(
      builder: (context, caja) {
        final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
        final apilado = escala > 1.3 || caja.maxWidth < 320;
        final ancho = apilado ? caja.maxWidth : (caja.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (campo, etiqueta, valor) in campos)
              SizedBox(
                width: ancho,
                child: _CampoToque(
                  llave: ValueKey('campo-${campo.name}-${b.id}'),
                  etiqueta: etiqueta,
                  valor: valor,
                  marca: marcas[campo] ?? _Marca.ninguna,
                  alTocar: () => alEditar(campo, b),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CampoToque extends StatelessWidget {
  const _CampoToque({
    required this.llave,
    required this.etiqueta,
    required this.valor,
    required this.marca,
    required this.alTocar,
  });
  final Key llave;
  final String etiqueta;
  final String valor;
  final _Marca marca;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final color = switch (marca) {
      _Marca.revisa => v.alerta,
      _Marca.falta => v.peligro,
      _Marca.ninguna => v.borde,
    };
    return Semantics(
      button: true,
      label:
          '$etiqueta: $valor${marca == _Marca.ninguna ? '' : '. ${marca.palabra}'}. Toca para cambiar',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(v.radioChico),
          side: BorderSide(color: color, width: marca == _Marca.ninguna ? 1 : 2),
        ),
        child: InkWell(
          key: llave,
          borderRadius: BorderRadius.circular(v.radioChico),
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: zonaTactilMinima),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    etiqueta,
                    style: v.lectura(tamano: 12, color: v.textoTenue),
                  ),
                  Text(
                    valor,
                    softWrap: true,
                    style: v.lectura(
                      tamano: 15,
                      peso: FontWeight.w600,
                      color: v.textoFuerte,
                    ),
                  ),
                  if (marca != _Marca.ninguna) _MarcaDeCampo(marca: marca),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «Revisa» (ámbar) o «Falta» (rojo): siempre icono y palabra.
class _MarcaDeCampo extends StatelessWidget {
  const _MarcaDeCampo({required this.marca});
  final _Marca marca;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final falta = marca == _Marca.falta;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          falta ? Icons.error_outline : Icons.warning_amber_rounded,
          size: 16,
          color: falta ? v.peligro : v.alerta,
        ),
        const SizedBox(width: 4),
        Text(
          marca.palabra,
          style: v.lectura(tamano: 13, peso: FontWeight.w700, color: v.texto),
        ),
      ],
    );
  }
}

class _AvisoDeTarjeta extends StatelessWidget {
  const _AvisoDeTarjeta({
    required this.aviso,
    required this.ocultos,
    required this.alReconocer,
    required this.alQuitar,
  });
  final AvisoDeLote aviso;
  final bool ocultos;
  final VoidCallback alReconocer;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final rojo = aviso.bloquea;
    final color = rojo ? v.peligro : v.alerta;
    return Semantics(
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
                crossAxisAlignment: CrossAxisAlignment.start,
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
              // La tarjeta al límite reutiliza el aviso de siempre (cifras
              // solo en pantalla; un solo botón útil: Registrar pago).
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
                        key: ValueKey('reconocer-${aviso.tipo.name}-${aviso.borradorId}'),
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
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              zonaTactilMinima,
                              zonaTactilMinima,
                            ),
                          ),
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
    );
  }
}
