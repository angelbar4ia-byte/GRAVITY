/// El contexto que el intérprete de voz sabe del hogar, armado desde lo que la
/// persona **puede escribir** (spec fase-8 registro por voz, 6.3 y 7.2).
///
/// Lo que no puede escribir no se ofrece ni se nombra (D5, D19): los libros
/// salen de [librosParaRegistrar] (permiso del libro **y** matriz por rol).
/// Papá no existe para la voz (D32; respuesta del dueño, 11/dic/2026): ni su
/// libro, ni sus cuentas, ni su nombre como persona.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien;
import 'package:finanzas_dominio/finanzas_dominio.dart' as dom show TipoLibro;

import '../../../../nucleo/contratos/roles.dart';
import '../../casos_uso/sugerencias.dart';
import '../../estado/proveedores.dart';
import '../../pantallas/registro/hoja_gasto.dart' show librosParaRegistrar;

/// Los titulares de los libros representados de [datos] (Papá). Nunca se
/// ofrecen como persona.
Set<String> titularesRepresentados(DatosFinanzas datos) => {
  for (final l in datos.libros)
    if (l.tipo == dom.TipoLibro.representado && l.titularId != null)
      l.titularId!,
};

/// Arma el [ContextoDeVoz] de [c]. [personasDePapa] son los titulares de libros
/// representados que se conozcan aunque ya no estén en [c] (el repositorio sin
/// filtrar).
ContextoDeVoz contextoDeVozDesde(
  ContextoFinanzas c, {
  Set<String> personasDePapa = const {},
  String Function()? generadorDeIds,
  DiccionarioDelHogar diccionario = const DiccionarioDelHogar.vacio(),
}) {
  final libros = librosParaRegistrar(
    c,
  ).where((l) => l.tipo != dom.TipoLibro.representado).toList();
  final papa = {...personasDePapa, ...titularesRepresentados(c.datos)};
  final idsLibros = {for (final l in libros) l.id};
  final cuentasPropias = {
    for (final cu in c.datos.cuentas)
      if (cu.libroId != null && idsLibros.contains(cu.libroId)) cu.id,
  };
  // La última cuenta con la que esta persona pagó (de los libros que escribe).
  final misGastos =
      c.datos.movimientos
          .where(
            (m) =>
                m.tipo == TipoMovimiento.gasto &&
                m.registradoPor == c.personaId &&
                cuentasPropias.contains(m.cuentaOrigenId),
          )
          .toList()
        ..sort((a, b) => b.registradoEn.compareTo(a.registradoEn));
  final sugeridas = libros.isEmpty
      ? const <String>[]
      : [
          for (final cat in sugerenciasDeGasto(
            c.datos,
            libroId: libros.first.id,
            personaId: c.personaId,
            hoy: c.hoy,
          ).categorias.take(5))
            cat.id,
        ];
  return ContextoDeVoz(
    hoy: c.hoy,
    personaId: c.personaId,
    libros: libros,
    cuentas: c.datos.cuentas,
    categorias: c.datos.arbol,
    personas: [
      for (final e in c.carga.personas.entries)
        if (!papa.contains(e.key))
          PersonaDelHogar(id: e.key, nombre: e.value),
    ],
    ultimaCuentaId: misGastos.firstOrNull?.cuentaOrigenId,
    categoriasSugeridas: sugeridas,
    comerciosVistos: comerciosVistosDeMovimientos(c.datos.movimientos),
    diccionario: diccionario,
    generadorDeIds: generadorDeIds,
    parteEnTransferencias: switch (c.rol) {
      Rol.dueno => ParteEnTransferencias.dueno,
      Rol.coadministrador => ParteEnTransferencias.pareja,
      _ => ParteEnTransferencias.otra,
    },
    duenoId: switch (c.rol) {
      Rol.dueno => c.personaId,
      // Para la pareja, el único otro adulto con Finanzas es el dueño.
      Rol.coadministrador => () {
        final otros = {
          ...c.carga.adultosConFinanzas,
        }..remove(c.personaId);
        return otros.length == 1 ? otros.first : null;
      }(),
      _ => null,
    },
  );
}

/// Montos de las transferencias de los últimos 90 días por par de cuentas
/// (monto atípico de un traspaso).
Map<String, List<int>> historialDeTraspasos(DatosFinanzas datos, Fecha hoy) {
  final desde = hoy.sumarDias(-90);
  final salida = <String, List<int>>{};
  for (final m in datos.movimientos) {
    if (m.tipo != TipoMovimiento.transferencia &&
        m.tipo != TipoMovimiento.pagoDeuda) {
      continue;
    }
    if (m.fecha.antesDe(desde)) continue;
    salida
        .putIfAbsent(parDeCuentas(m.cuentaOrigenId, m.cuentaDestinoId), () => [])
        .add(m.monto);
  }
  return salida;
}

/// Los traspasos que esta persona guardó hace poco (posible duplicado).
List<TraspasoReciente> traspasosRecientesDe(
  DatosFinanzas datos,
  String personaId,
  DateTime ahora,
) => [
  for (final m in datos.movimientos)
    if ((m.tipo == TipoMovimiento.transferencia ||
            m.tipo == TipoMovimiento.pagoDeuda) &&
        m.registradoPor == personaId &&
        ahora.difference(m.registradoEn).abs() <= ventanaDeDuplicado * 3)
      TraspasoReciente(
        origenId: m.cuentaOrigenId,
        destinoId: m.cuentaDestinoId,
        monto: m.monto,
        registradoEn: m.registradoEn,
      ),
];

/// Montos de gasto de los últimos 90 días por categoría (monto atípico, 3.4).
Map<String, List<int>> historialPorCategoria(DatosFinanzas datos, Fecha hoy) {
  final desde = hoy.sumarDias(-90);
  final salida = <String, List<int>>{};
  for (final m in datos.movimientos) {
    final cat = m.categoriaId;
    if (m.tipo != TipoMovimiento.gasto || cat == null) continue;
    if (m.fecha.antesDe(desde)) continue;
    salida.putIfAbsent(cat, () => []).add(m.monto);
  }
  return salida;
}

/// Lo que esta persona guardó hace poco (duplicados, 3.4).
List<MovimientoReciente> recientesDe(
  DatosFinanzas datos,
  String personaId,
  DateTime ahora,
) => [
  for (final m in datos.movimientos)
    if (m.tipo == TipoMovimiento.gasto &&
        m.registradoPor == personaId &&
        ahora.difference(m.registradoEn).abs() <= ventanaDeDuplicado * 3)
      if (datos.cuenta(m.cuentaOrigenId)?.libroId case final libro?)
        MovimientoReciente(
          libroId: libro,
          cuentaId: m.cuentaOrigenId,
          categoriaId: m.categoriaId,
          monto: m.monto,
          registradoEn: m.registradoEn,
        ),
];
