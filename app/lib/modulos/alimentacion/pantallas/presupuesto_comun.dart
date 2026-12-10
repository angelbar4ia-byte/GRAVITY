/// Piezas comunes del presupuesto de comida: el indicador «Cabe / Ya casi / Se
/// pasó», los montos con modo oculto y los textos de la semana. Voz amable, sin
/// culpa: hechos y opciones (especificación, sección 6).
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../diseno/diseno.dart';
import '../datos/presupuesto_simple.dart';

/// Palabra del indicador. El estado nunca depende solo del color.
String etiquetaEstado(dom.EstadoPresupuesto estado) => switch (estado) {
  dom.EstadoPresupuesto.sinMonto => 'Sin monto',
  dom.EstadoPresupuesto.dentro => 'Cabe',
  dom.EstadoPresupuesto.cerca => 'Ya casi',
  dom.EstadoPresupuesto.pasado => 'Se pasó',
};

/// Icono con forma distinta por estado (se distingue sin ver los colores).
IconData iconoEstado(dom.EstadoPresupuesto estado) => switch (estado) {
  dom.EstadoPresupuesto.sinMonto => Icons.savings_outlined,
  dom.EstadoPresupuesto.dentro => Icons.check_circle_outline,
  dom.EstadoPresupuesto.cerca => Icons.hourglass_bottom_rounded,
  dom.EstadoPresupuesto.pasado => Icons.info_outline,
};

/// Color del estado: verde del tema, ámbar del tema (nunca rojo de alarma, ni
/// siquiera al pasarse) y tenue sin monto.
Color colorEstado(ValoresDiseno v, dom.EstadoPresupuesto estado) =>
    switch (estado) {
      dom.EstadoPresupuesto.sinMonto => v.textoTenue,
      dom.EstadoPresupuesto.dentro => v.exito,
      dom.EstadoPresupuesto.cerca => v.alerta,
      dom.EstadoPresupuesto.pasado => v.alerta,
    };

/// Una frase para quien solo ve el indicador (el familiar): sin cifras.
String frasePorEstado(dom.EstadoPresupuesto estado) => switch (estado) {
  dom.EstadoPresupuesto.sinMonto =>
    'Todavía no hay un monto para esta semana.',
  dom.EstadoPresupuesto.dentro => 'Lo anotado cabe en el monto de la semana.',
  dom.EstadoPresupuesto.cerca => 'A la lista le queda poco del monto.',
  dom.EstadoPresupuesto.pasado =>
    'La lista pasa del monto de la semana. Puedes quitar algo o dejarlo así.',
};

/// Indicador con icono y texto, ya sin culpa: «Cabe», «Ya casi» o «Se pasó».
class IndicadorEstado extends StatelessWidget {
  const IndicadorEstado(this.estado, {super.key, this.tamano = 15});

  final dom.EstadoPresupuesto estado;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final color = colorEstado(v, estado);
    return Semantics(
      label: 'Presupuesto de comida: ${etiquetaEstado(estado)}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconoEstado(estado), size: tamano * 1.3, color: color),
          SizedBox(width: v.espacio),
          Flexible(
            child: Text(
              etiquetaEstado(estado),
              style: v.lectura(
                tamano: tamano,
                peso: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Monto como texto: oculto (`••••`) si la app tiene los montos ocultos.
String pesosTexto(bool ocultos, int centavos) =>
    ocultos ? montoOculto : formatearCentavos(centavos);

/// `true` si los montos de la app están ocultos (modo privado o sin mostrar).
bool montosOcultos(WidgetRef ref) => ref.watch(montosOcultosProvider);

/// Línea de texto con montos: con los montos ocultos el lector de pantalla dice
/// «monto oculto», nunca la cifra.
class LineaConMontos extends StatelessWidget {
  const LineaConMontos(
    this.texto, {
    super.key,
    this.estilo,
    this.maxLineas,
    this.alinear,
  });

  final String texto;
  final TextStyle? estilo;
  final int? maxLineas;
  final TextAlign? alinear;

  @override
  Widget build(BuildContext context) => Text(
    texto,
    style: estilo,
    maxLines: maxLineas,
    textAlign: alinear,
    overflow: maxLineas == null ? null : TextOverflow.ellipsis,
    semanticsLabel: texto.contains(montoOculto)
        ? texto.replaceAll(montoOculto, 'monto oculto')
        : null,
  );
}

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// «7 al 13 de dic» o «30 nov al 6 dic».
String rangoDeSemana(DateTime lunes) {
  final dom0 = dom.domingoDe(lunes);
  if (lunes.month == dom0.month) {
    return '${lunes.day} al ${dom0.day} de ${_meses[dom0.month - 1]}';
  }
  return '${lunes.day} ${_meses[lunes.month - 1]} al '
      '${dom0.day} ${_meses[dom0.month - 1]}';
}

/// El mensaje para mostrar de un error del presupuesto: las reglas del dominio
/// ya vienen en español; lo demás, una frase amable.
String mensajeDeError(Object e) {
  if (e is dom.ErrorPresupuestoSimple) return e.mensaje;
  final t = e.toString();
  if (t.contains('permiso')) return 'Tu cuenta no puede hacer esto aquí.';
  return 'No se pudo guardar. Revisa tu conexión e intenta de nuevo.';
}

/// La frase principal de una semana con cifras: «Quedan $1,219.12 de $1,500.00
/// esta semana», o, si la lista pasa, «La lista pasa $80.88 del monto de esta
/// semana.» (hechos, sin «te pasaste»). [pasada]: una semana que ya terminó.
String fraseDeRestante(
  ResumenPresupuesto r, {
  required bool ocultos,
  required bool pasada,
}) {
  final monto = r.montoCentavos;
  final restante = r.restanteCentavos;
  final cual = pasada ? 'esa semana' : 'esta semana';
  if (monto == null || restante == null) return 'Sin monto todavía';
  if (restante < 0) {
    return 'La lista pasa ${pesosTexto(ocultos, -restante)} del monto de '
        '$cual.';
  }
  return '${pasada ? 'Quedaron' : 'Quedan'} ${pesosTexto(ocultos, restante)} '
      'de ${pesosTexto(ocultos, monto)} $cual';
}

/// Avisos cortos de lo que falta para que las cifras sean completas.
List<String> notasDeResumen(ResumenPresupuesto r) => [
  if (r.sinPrecio > 0)
    'Faltan ${r.sinPrecio} ${r.sinPrecio == 1 ? 'precio' : 'precios'}; lo que '
        'queda puede ser menos.',
  if (r.menu.sinPrecio > 0)
    'Faltan precios de ${r.menu.sinPrecio} '
        '${r.menu.sinPrecio == 1 ? 'ingrediente' : 'ingredientes'} del menú.',
  if (r.menu.conPrecioSupuesto > 0)
    'Una parte del menú usa precios estimados.',
];
