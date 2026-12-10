/// Lo que la pantalla de «Bicicleta» sabe de la persona: el perfil, las
/// bicicletas, las salidas, los mantenimientos y los enlaces de música, ya con
/// los tipos del dominio. Todo viene de la copia local (`RepositorioBici`).
library;

import 'package:habitos_dominio/habitos_dominio.dart';

class DatosBici {
  const DatosBici({
    required this.persona,
    required this.tienePerfil,
    required this.perfil,
    required this.bicicletas,
    required this.salidas,
    required this.mantenimientos,
    required this.listas,
  });

  final String persona;

  /// ¿Ya hay una fila de perfil? (la persona ya entró a «Bicicleta»).
  final bool tienePerfil;
  final PerfilBici perfil;
  final List<Bicicleta> bicicletas;

  /// Todas, de la más reciente a la más antigua (con las omitidas).
  final List<Salida> salidas;
  final List<RegistroMantenimiento> mantenimientos;
  final List<ListaMusica> listas;

  /// La bicicleta activa: la del perfil o, si no hay, la primera activa.
  Bicicleta? get activa {
    final id = perfil.bicicletaActivaId;
    for (final b in bicicletas) {
      if (b.id == id) return b;
    }
    for (final b in bicicletas) {
      if (b.activa) return b;
    }
    return bicicletas.isEmpty ? null : bicicletas.first;
  }

  /// ¿La persona ya tocó «Entendido» en la guía?
  bool get avisoVisto => tienePerfil && !perfil.debeMostrarAviso;

  /// Las salidas que cuentan (hechas o parciales), de la más reciente a la más
  /// antigua.
  List<Salida> get salidasQueCuentan => salidasRecientes(salidas);

  Salida? salidaDelDia(DateTime fecha, {int n = 1}) {
    final f = soloDia(fecha);
    for (final s in salidas) {
      if (soloDia(s.fecha) == f && s.n == n) return s;
    }
    return null;
  }

  /// Los enlaces de música de la bicicleta.
  List<ListaMusica> get listasDeBici => [
    for (final l in listas)
      if (l.actividad == ActividadMusica.bicicleta) l,
  ];
}
