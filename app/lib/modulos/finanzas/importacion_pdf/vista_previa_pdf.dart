/// Piezas de la vista previa del estado de cuenta leído de un PDF (Fase 8,
/// 6.2): encabezado, campos por bloque, cuadres con texto, avisos y cifras.
///
/// Todo es de solo mostrar: nada aquí lee ni escribe datos. Las cifras se
/// dibujan con [CifraPdf]: **ocultas** si la app tiene los montos ocultos, y
/// **sin recortarse** (el límite disponible puede ser negativo y la cifra
/// larga baja de renglón con letra grande; no se corta con puntos).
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

import '../../../diseno/diseno.dart';
import 'servicio_estado_cuenta_pdf.dart';

const List<String> _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// `20 de octubre de 2026`.
String fechaConAnio(Fecha f) => '${f.dia} de ${_meses[f.mes - 1]} de ${f.anio}';

/// El emisor del PDF como nombre: `banco_ejemplo` → `Banco Ejemplo`.
String nombreDelEmisor(String emisor) => emisor
    .split('_')
    .where((p) => p.isNotEmpty)
    .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
    .join(' ');

/// Texto que se pone cuando el PDF no trae un dato.
const String textoNoViene = 'No viene en este estado';

/// Una cifra en pesos: oculta si los montos están ocultos; si no, con su signo
/// (un negativo se ve `-$85.00`, nunca recortado a cero) y **sin recortarse**.
class CifraPdf extends ConsumerWidget {
  const CifraPdf(this.centavos, {super.key, this.fuerte = false});

  final int centavos;
  final bool fuerte;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oculto = ref.watch(montosOcultosProvider);
    final v = ValoresDiseno.de(context);
    final texto = oculto ? montoOculto : formatearCentavos(centavos);
    return Semantics(
      label: oculto ? 'Monto oculto' : texto,
      excludeSemantics: true,
      child: Text(
        texto,
        softWrap: true,
        style: v.numero(
          tamano: 15,
          peso: fuerte ? FontWeight.w700 : FontWeight.w600,
          color: v.textoFuerte,
        ),
      ),
    );
  }
}

/// Un renglón «etiqueta … valor»: en un ancho angosto el valor baja debajo de
/// la etiqueta (nada se recorta).
class FilaDePdf extends StatelessWidget {
  const FilaDePdf({
    super.key,
    required this.etiqueta,
    this.centavos,
    this.texto,
    this.nota,
  });

  final String etiqueta;

  /// Un importe en centavos (puede ser negativo).
  final int? centavos;

  /// Otro valor (fecha, porcentaje, conteo).
  final String? texto;

  /// Aclaración corta bajo el valor (por ejemplo «sobregiro»).
  final String? nota;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final falta = centavos == null && texto == null;
    final valor = falta
        ? Text(
            textoNoViene,
            style: v.lectura(tamano: 14, color: v.textoTenue),
          )
        : centavos != null
        ? CifraPdf(centavos!)
        : Text(
            texto!,
            style: v.numero(
              tamano: 15,
              peso: FontWeight.w600,
              color: v.textoFuerte,
            ),
          );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: v.espacio * 0.5),
      child: Wrap(
        spacing: v.espacio * 2,
        runSpacing: v.espacio * 0.5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220),
            child: Text(etiqueta, style: v.lectura(tamano: 14)),
          ),
          valor,
          if (nota != null)
            Text(
              nota!,
              style: v.lectura(
                tamano: 13,
                peso: FontWeight.w600,
                color: v.textoFuerte,
              ),
            ),
        ],
      ),
    );
  }
}

/// Encabezado: «Estado de cuenta de {emisor}, terminación {0000}, corte {fecha}».
class EncabezadoDeEstado extends StatelessWidget {
  const EncabezadoDeEstado({super.key, required this.estado});

  final EstadoCuentaLeido estado;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final terminacion = estado.terminacion;
    final corte = estado.fechaCorte;
    final titulo = StringBuffer(
      'Estado de cuenta de ${nombreDelEmisor(estado.emisor)}',
    );
    if (terminacion != null) titulo.write(', terminación $terminacion');
    if (corte != null) titulo.write(', corte ${fechaConAnio(corte)}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$titulo',
          key: const ValueKey('pdf-encabezado'),
          style: v.titulo(tamano: 18),
        ),
        SizedBox(height: v.espacio * 0.5),
        Text(
          'Plantilla: ${estado.plantilla}',
          style: v.lectura(tamano: 13, color: v.textoTenue),
        ),
      ],
    );
  }
}

String _pb(int pb) => formatearPuntosBase(pb);

/// Los campos leídos, agrupados por bloque del PDF (B1, B2, B5). Lo que no
/// viene se dice con palabras; nada se inventa.
class CamposDelEstado extends StatelessWidget {
  const CamposDelEstado({super.key, required this.estado});

  final EstadoCuentaLeido estado;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final v = ValoresDiseno.de(context);
    Widget grupo(String titulo, List<Widget> filas) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: v.espacio, bottom: v.espacio * 0.5),
          child: Text(
            titulo,
            style: v.lectura(tamano: 14, peso: FontWeight.w700),
          ),
        ),
        ...filas,
      ],
    );
    return Column(
      key: const ValueKey('pdf-campos'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        grupo('Datos generales', [
          FilaDePdf(
            etiqueta: 'Terminación de la cuenta',
            texto: e.terminacion,
          ),
          FilaDePdf(
            etiqueta: 'Inicio del periodo',
            texto: e.periodoDesde == null ? null : fechaConAnio(e.periodoDesde!),
          ),
          FilaDePdf(
            etiqueta: 'Fecha de corte',
            texto: e.fechaCorte == null ? null : fechaConAnio(e.fechaCorte!),
          ),
          FilaDePdf(
            etiqueta: 'Fecha límite de pago',
            texto: e.fechaLimitePago == null
                ? null
                : fechaConAnio(e.fechaLimitePago!),
          ),
        ]),
        grupo('Resumen de pago y línea de crédito', [
          FilaDePdf(etiqueta: 'Total a pagar', centavos: e.totalAPagar),
          FilaDePdf(etiqueta: 'Pago mínimo', centavos: e.pagoMinimo),
          FilaDePdf(
            etiqueta: 'Pago mínimo con compras a meses',
            centavos: e.pagoMinimoConMsi,
          ),
          FilaDePdf(etiqueta: 'Límite de crédito', centavos: e.limiteCredito),
          FilaDePdf(
            etiqueta: 'Compras a meses (saldo)',
            centavos: e.comprasAMesesSaldo,
          ),
          FilaDePdf(etiqueta: 'Pagos diferidos', centavos: e.pagosDiferidos),
          FilaDePdf(
            etiqueta: 'Intereses, comisiones e IVA (resumen de pago)',
            centavos: e.interesesComisionesIvaB1,
          ),
          FilaDePdf(etiqueta: 'Saldo utilizado', centavos: e.saldoUtilizado),
          FilaDePdf(
            etiqueta: 'Límite disponible',
            centavos: e.limiteDisponible,
            nota: (e.limiteDisponible ?? 0) < 0
                ? 'Sobregiro: es negativo, se muestra tal cual'
                : null,
          ),
        ]),
        grupo('Resumen de movimientos', [
          FilaDePdf(etiqueta: 'Saldo anterior', centavos: e.saldoAnterior),
          FilaDePdf(etiqueta: 'Pagos', centavos: e.pagos),
          FilaDePdf(etiqueta: 'Ajustes', centavos: e.ajustes),
          FilaDePdf(etiqueta: 'Compras', centavos: e.compras),
          FilaDePdf(etiqueta: 'Retiros', centavos: e.retiros),
          FilaDePdf(etiqueta: 'Mensualidades', centavos: e.mensualidades),
          FilaDePdf(etiqueta: 'Subtotal', centavos: e.subtotal),
          FilaDePdf(etiqueta: 'Comisiones', centavos: e.comisiones),
          FilaDePdf(
            etiqueta: 'Intereses ordinarios',
            centavos: e.interesesOrdinarios,
          ),
          FilaDePdf(etiqueta: 'IVA', centavos: e.iva),
          FilaDePdf(etiqueta: 'Saldo total', centavos: e.saldoTotal),
        ]),
        grupo('Información general', [
          FilaDePdf(
            etiqueta: 'CAT',
            texto: e.catPb == null ? null : _pb(e.catPb!),
          ),
          FilaDePdf(
            etiqueta: 'Tasa ordinaria anual',
            texto: e.tasaOrdinariaPb == null ? null : _pb(e.tasaOrdinariaPb!),
          ),
          FilaDePdf(
            etiqueta: 'Tasa moratoria anual',
            texto: e.tasaMoratoriaPb == null ? null : _pb(e.tasaMoratoriaPb!),
          ),
          FilaDePdf(
            etiqueta: 'Saldo promedio diario',
            centavos: e.saldoPromedioDiario,
          ),
          FilaDePdf(
            etiqueta: 'Base de intereses',
            centavos: e.baseDeIntereses,
          ),
          FilaDePdf(
            etiqueta: 'Pago para saldar en 12 meses',
            centavos: e.pagoParaSaldarEn12Meses,
          ),
          FilaDePdf(
            etiqueta: 'Meses pagando solo el mínimo',
            texto: e.mesesPagandoSoloElMinimo?.toString(),
          ),
        ]),
      ],
    );
  }
}

/// Los cuadres: una fila por cuadre con **texto** («Cuadra», «No cuadra», «No
/// se pudo comprobar»), además del icono y el color.
class CuadresDelEstado extends StatelessWidget {
  const CuadresDelEstado({super.key, required this.cuadres});

  final List<CuadreEstadoCuenta> cuadres;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Column(
      key: const ValueKey('pdf-cuadres'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in cuadres)
          Padding(
            key: ValueKey('pdf-cuadre-${c.id.codigo}'),
            padding: EdgeInsets.symmetric(vertical: v.espacio * 0.75),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  switch (c.estado) {
                    EstadoDeCuadre.cumple => Icons.check_circle_outline,
                    EstadoDeCuadre.noCumple => Icons.error_outline,
                    EstadoDeCuadre.noEvaluable => Icons.help_outline,
                  },
                  color: switch (c.estado) {
                    EstadoDeCuadre.cumple => v.exito,
                    EstadoDeCuadre.noCumple => v.peligro,
                    EstadoDeCuadre.noEvaluable => v.alerta,
                  },
                  size: 22,
                ),
                SizedBox(width: v.espacio),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${c.id.codigo} · ${textoDeCuadre(c.estado)}',
                        style: v.lectura(
                          tamano: 14,
                          peso: FontWeight.w700,
                          color: v.textoFuerte,
                        ),
                      ),
                      Text(c.id.descripcion, style: v.lectura(tamano: 13)),
                      if (c.impreso != null || c.calculado != null)
                        Padding(
                          padding: EdgeInsets.only(top: v.espacio * 0.5),
                          child: Wrap(
                            spacing: v.espacio * 2,
                            runSpacing: v.espacio * 0.5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (c.impreso != null)
                                _Par('El PDF dice', c.impreso!),
                              if (c.calculado != null)
                                _Par('La suma da', c.calculado!),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// «Cuadra», «No cuadra» o «No se pudo comprobar».
String textoDeCuadre(EstadoDeCuadre e) => switch (e) {
  EstadoDeCuadre.cumple => 'Cuadra',
  EstadoDeCuadre.noCumple => 'No cuadra',
  EstadoDeCuadre.noEvaluable => 'No se pudo comprobar',
};

class _Par extends StatelessWidget {
  const _Par(this.etiqueta, this.centavos);

  final String etiqueta;
  final int centavos;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Wrap(
      spacing: v.espacio,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$etiqueta:', style: v.lectura(tamano: 13)),
        CifraPdf(centavos),
      ],
    );
  }
}

/// Un aviso de la vista previa (6.3): frase fija y, si trae, sus cifras.
class AvisoDePdf extends StatelessWidget {
  const AvisoDePdf({
    super.key,
    required this.texto,
    this.cifras = const [],
    this.icono = Icons.info_outline,
    this.accion,
  });

  final String texto;
  final List<({String etiqueta, int centavos})> cifras;
  final IconData icono;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: v.espacio * 0.75),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: v.alerta, size: 22),
          SizedBox(width: v.espacio),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(texto, style: v.lectura(tamano: 14)),
                if (cifras.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: v.espacio * 0.5),
                    child: Wrap(
                      spacing: v.espacio * 2,
                      runSpacing: v.espacio * 0.5,
                      children: [for (final c in cifras) _Par(c.etiqueta, c.centavos)],
                    ),
                  ),
                ?accion,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// El texto de un aviso del servicio con su icono según el caso.
IconData iconoDeAviso(IdAvisoPdf id) => switch (id) {
  IdAvisoPdf.sobregiro => Icons.warning_amber_outlined,
  IdAvisoPdf.posibleDuplicadoDeCargos => Icons.content_copy_outlined,
  _ => Icons.info_outline,
};
