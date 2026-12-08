/// Un mundo de prueba del modo pareja o equipo: un PostgREST simulado con tres
/// personas del mismo hogar (Ana, Beto y Cris), y para Ana y Beto un equipo cada
/// uno (base local, cola, cliente de Supabase, repositorio y servicio). Cris sirve
/// de «ajena».
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/pareja/acceso_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/cliente_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/lector_salida_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/repositorio_salida_compartida.dart';
import 'package:gravity/nucleo/bici/pareja/servicio_pareja.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart'
    show funcionBorrarMisDatos, tipoColaBorrado;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'servidor_hab_simulado.dart';

const ana = 'uid-ana';
const beto = 'uid-beto';
const cris = 'uid-cris';

/// Sábado 12 de diciembre de 2026 (ejemplo).
final sabado12 = DateTime(2026, 12, 12);

/// Sábado 19 de diciembre de 2026 (ejemplo).
final sabado19 = DateTime(2026, 12, 19);

/// El equipo de una persona.
class EquipoPareja {
  EquipoPareja._(
    this.persona,
    this.cliente,
    this.base,
    this.cola,
    this.clientePareja,
    this.repo,
    this.servicio,
  );

  final String persona;
  final SupabaseClient cliente;
  final BaseLocal base;
  final ColaSinConexion cola;
  final ClientePareja clientePareja;
  final RepositorioSalidaCompartida repo;
  final ServicioPareja servicio;

  Future<List<RegistroPendiente>> pendientes([String? tipo]) async => [
    for (final r in await cola.registros())
      if (tipo == null || r.tipo == tipo) r,
  ];

  Future<void> cerrar() async {
    await cola.cerrar();
    await cliente.dispose();
    await base.close();
  }
}

class MundoPareja {
  MundoPareja._(this.servidor, this.reloj);

  final ServidorHabSimulado servidor;

  /// Reloj de todos los equipos (se puede adelantar).
  DateTime reloj;
  final Map<String, EquipoPareja> equipos = {};

  /// Cuántas veces se pidió una lista al servidor (para ver que no se lee de
  /// más).
  int lecturas = 0;

  static Future<MundoPareja> crear({DateTime? ahora}) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final s = await ServidorHabSimulado.iniciar();
    s.pareja
      ..persona(ana, 'Ana')
      ..persona(beto, 'Beto')
      ..persona(cris, 'Cris');
    return MundoPareja._(s, ahora ?? DateTime(2026, 12, 8, 10));
  }

  /// Abre el equipo de [persona] (teléfono por omisión).
  Future<EquipoPareja> equipo(
    String persona, {
    TipoEquipoAvisos tipo = TipoEquipoAvisos.telefono,
    Duration vigenciaDelEstado = const Duration(seconds: 60),
    bool conCola = true,
  }) async {
    final cliente = await servidor.cliente(persona);
    final base = BaseLocal.enMemoria();
    final cola = ColaSinConexion(
      base: base,
      enviador: EnviadorSupabase(
        cliente,
        tablas: const {},
        upserts: destinosUpsertDeLaApp,
        borrados: borradosDeLaApp,
        funciones: {...funcionesPareja, tipoColaBorrado: funcionBorrarMisDatos},
      ),
      reloj: () => reloj,
    );
    final clientePareja = ClienteParejaSupabase(() => cliente);
    final acceso = AccesoPareja.deEquipo(tipo);
    final lectorReal = LectorSalidaParejaSupabase(() => cliente);
    final repo = RepositorioSalidaCompartida(
      base,
      cliente: clientePareja,
      lector: LectorSalidaParejaDeFunciones((pareja, desde) {
        lecturas++;
        return lectorReal.leer(parejaId: pareja, desde: desde);
      }),
      acceso: acceso,
      cola: conCola ? cola : null,
      reloj: () => reloj,
      vigenciaDelEstado: vigenciaDelEstado,
    );
    final e = EquipoPareja._(
      persona,
      cliente,
      base,
      cola,
      clientePareja,
      repo,
      ServicioPareja(
        persona: persona,
        cliente: clientePareja,
        repo: repo,
        acceso: acceso,
      ),
    );
    equipos[persona + tipo.name] = e;
    return e;
  }

  /// Las dos personas se aceptan (consentimiento de los dos).
  void vincular(String a, String b) {
    servidor.pareja
      ..consentir(a, b)
      ..consentir(b, a);
  }

  Future<void> cerrar() async {
    for (final e in equipos.values) {
      await e.cerrar();
    }
    await servidor.cerrar();
  }
}
