/// Cuánto se debe en total y cuánto debe cada quien (decisión del dueño,
/// 10/dic/2026; `docs/specs/fase-8-finanzas-limite-y-totales.md`, parte B).
///
/// Respeta los permisos por rol y por libro (D19): solo suma los libros que la
/// persona puede leer; la cuenta maestra solo suma el que tiene abierto con
/// consulta registrada; y mientras el módulo de Papá esté desconectado (D32)
/// no aparece ni suma. Todo el texto sale del tema; los montos se ocultan con
/// el interruptor de siempre.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    as dom
    show
        TipoLibro,
        Libro,
        Deuda,
        GrupoDeDeudas,
        TipoGrupoDeuda,
        totalesDeDeudas;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../../../nucleo/papa/modo_papa.dart';
import '../../estado/proveedores.dart';
import '../comunes.dart';

/// Los libros que entran al total de [c]: los que puede leer. La cuenta maestra
/// solo cuenta el libro abierto (con consulta registrada); Papá, solo si el
/// módulo está conectado ([papaConectado]).
List<dom.Libro> librosParaTotales(
  ContextoFinanzas c, {
  required bool papaConectado,
}) => [
  for (final l in c.libros)
    if (c.permisoEn(l).leer &&
        (papaConectado || l.tipo != dom.TipoLibro.representado) &&
        (!c.permisoEn(l).comoMaestra || l.id == c.libro?.id))
      l,
];

/// Cuántos libros se leerían solo con consulta registrada y por eso no suman.
int librosSinConsulta(ContextoFinanzas c, {required bool papaConectado}) => [
  for (final l in c.libros)
    if (c.permisoEn(l).leer &&
        (papaConectado || l.tipo != dom.TipoLibro.representado) &&
        c.permisoEn(l).comoMaestra &&
        l.id != c.libro?.id)
      l,
].length;

/// Cómo se llama un grupo del desglose: «Tú», el nombre de la persona o el
/// libro compartido.
String etiquetaDeGrupo(ContextoFinanzas c, dom.GrupoDeDeudas g) {
  switch (g.tipo) {
    case dom.TipoGrupoDeuda.persona:
      if (g.personaId == c.personaId) return 'Tú';
      final nombre = c.carga.nombreDe(g.personaId);
      return nombre.isEmpty ? 'Otra persona' : nombre;
    case dom.TipoGrupoDeuda.libroCompartido:
      return 'Libro compartido: ${c.datos.libro(g.clave)?.nombre ?? ''}'.trim();
    case dom.TipoGrupoDeuda.libroRepresentado:
      final libro = c.datos.libro(g.clave);
      final quien = c.carga.nombreDe(libro?.titularId);
      return quien.isEmpty
          ? (libro?.nombre ?? 'Libro representado')
          : 'En nombre de $quien';
  }
}

/// De quién es la [deuda]: «Tú», la persona, o el libro compartido.
String deQuienEsLaDeuda(ContextoFinanzas c, dom.Deuda deuda) {
  final libro = c.datos.libro(deuda.libroId);
  if (libro == null) return 'Sin libro';
  switch (libro.tipo) {
    case dom.TipoLibro.personal:
      if (libro.titularId == c.personaId) return 'Tú';
      final n = c.carga.nombreDe(libro.titularId);
      return n.isEmpty ? 'Otra persona' : n;
    case dom.TipoLibro.compartido:
      return 'Libro compartido: ${libro.nombre}';
    case dom.TipoLibro.representado:
      final n = c.carga.nombreDe(libro.titularId);
      return n.isEmpty ? libro.nombre : 'En nombre de $n';
  }
}

/// A quién se le debe: el acreedor capturado; si no, lo dice sin inventarlo.
String aQuienSeLeDebe(dom.Deuda deuda) {
  final a = deuda.acreedor?.trim();
  return a == null || a.isEmpty ? 'Acreedor sin capturar' : a;
}

class TarjetaTotalesDeudas extends ConsumerWidget {
  const TarjetaTotalesDeudas({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final papa = ref.watch(modoPapaConectadoProvider);
    final libros = librosParaTotales(c, papaConectado: papa);
    final totales = dom.totalesDeDeudas(
      c.datos,
      libros,
      primeroPersonaId: c.personaId,
    );
    final ajenos = librosSinConsulta(c, papaConectado: papa);
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return TarjetaModulo(
      key: const ValueKey('deudas-totales'),
      titulo: 'Cuánto debes en total',
      icono: Icons.account_balance_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Monto(
            totales.total,
            key: const ValueKey('deudas-total'),
            estilo: v.numero(
              tamano: 28,
              peso: FontWeight.w600,
              color: v.textoFuerte,
            ),
          ),
          SizedBox(height: e * 0.5),
          Text(
            totales.deudasConSaldo == 0
                ? 'Sin deudas con saldo por pagar.'
                : totales.deudasConSaldo == 1
                ? 'Suma de 1 deuda con saldo.'
                : 'Suma de ${totales.deudasConSaldo} deudas con saldo.',
            style: v.lectura(tamano: 13, color: v.textoTenue),
          ),
          // Cuánto debe cada quien: tú, tu pareja (si su libro se puede ver) y
          // los libros compartidos. Siempre, aunque sea una sola fila.
          if (totales.grupos.isNotEmpty) ...[
            SizedBox(height: e * 1.5),
            for (final g in totales.grupos)
              Padding(
                padding: EdgeInsets.only(bottom: e * 0.5),
                child: Wrap(
                  key: ValueKey('deudas-grupo-${g.tipo.name}-${g.clave}'),
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: e,
                  children: [
                    Text(
                      etiquetaDeGrupo(c, g),
                      style: v.lectura(tamano: 14, color: v.texto),
                    ),
                    Monto(g.total),
                  ],
                ),
              ),
          ],
          if (totales.sinSaldoConocido > 0) ...[
            SizedBox(height: e * 0.5),
            Text(
              totales.sinSaldoConocido == 1
                  ? '1 deuda no tiene cuenta y no se suma: su saldo no se '
                        'conoce.'
                  : '${totales.sinSaldoConocido} deudas no tienen cuenta y no '
                        'se suman: su saldo no se conoce.',
              key: const ValueKey('deudas-sin-saldo'),
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ],
          if (ajenos > 0) ...[
            SizedBox(height: e * 0.5),
            Text(
              'Hay libros ajenos que no se suman: solo se leen con una '
              'consulta registrada.',
              key: const ValueKey('deudas-ajenos'),
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bajo cada deuda: su total, de quién es y a quién se le debe.
class DatosDeLaDeuda extends StatelessWidget {
  const DatosDeLaDeuda({
    super.key,
    required this.contexto,
    required this.deuda,
    required this.saldo,
  });

  final ContextoFinanzas contexto;
  final dom.Deuda deuda;
  final int? saldo;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final estilo = v.lectura(tamano: 13, color: v.texto);
    return Padding(
      padding: EdgeInsets.only(top: v.espacio * 0.5),
      child: Column(
        key: ValueKey('deuda-datos-${deuda.id}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (saldo != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Total de esta deuda: ', style: estilo),
                Monto(saldo!),
              ],
            )
          else
            Text('Total de esta deuda: sin saldo conocido', style: estilo),
          Text(
            'De: ${deQuienEsLaDeuda(contexto, deuda)}',
            key: ValueKey('deuda-de-${deuda.id}'),
            style: estilo,
          ),
          Text(
            'Se le debe a: ${aQuienSeLeDebe(deuda)}',
            key: ValueKey('deuda-acreedor-${deuda.id}'),
            style: estilo,
          ),
        ],
      ),
    );
  }
}
