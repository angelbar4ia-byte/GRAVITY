/// Filas de ejemplo de la bicicleta (inventadas), con los tipos del dominio y
/// los ids que calcula `IdsBici`.
library;

import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

const persona = 'uid-ana';
const otraPersona = 'uid-beto';

/// Sábado 28 de noviembre de 2026 (ejemplo).
final sabado = DateTime(2026, 11, 28);

/// Sábado 5 de diciembre de 2026 (ejemplo).
final sabado2 = DateTime(2026, 12, 5);

/// Una cadena que **no debe aparecer jamás** en lo persistido ni en lo enviado:
/// la usan las pruebas de ubicación (CA-B-25) para buscarla en todas partes.
const marcaDeUbicacion = 'ZZ-UBICACION-SECRETA-4417';
const marcaDeContacto = 'ZZ-CONTACTO-SECRETO-9082';
const telefonoDeEjemplo = '+52 55 5555 0188';

Bicicleta bicicleta({
  String? id,
  String nombre = 'Mi bici (ejemplo)',
  int odometroInicialM = 350000,
  TipoBicicleta? tipo = TipoBicicleta.montana,
  bool activa = true,
  Map<TareaMantenimiento, IntervaloMantenimiento> intervalos = const {},
}) => Bicicleta(
  id: id ?? IdsBici.bicicleta(),
  nombre: nombre,
  tipo: tipo,
  odometroInicialM: odometroInicialM,
  intervalos: intervalos,
  activa: activa,
);

Salida salida({
  String p = persona,
  DateTime? fecha,
  int n = 1,
  String? bicicletaId,
  String? bloqueId,
  int duracionMin = 240,
  int? distanciaM = 62000,
  EstadoSalida estado = EstadoSalida.hecha,
  MotivoOmision? motivo,
  int? esfuerzo = 3,
}) {
  final f = fecha ?? sabado;
  return Salida(
    id: IdsBici.salida(p, f, n: n),
    fecha: f,
    n: n,
    bloqueId: bloqueId,
    bicicletaId: bicicletaId,
    inicioMin: 8 * 60,
    duracionMin: duracionMin,
    distanciaM: distanciaM,
    desnivelM: 410,
    superficie: SuperficieSalida.mixta,
    esfuerzo: esfuerzo,
    clima: ClimaSalida.despejado,
    estado: estado,
    motivo: motivo,
  );
}

RegistroMantenimiento mantenimiento({
  String p = persona,
  required String bicicletaId,
  TareaMantenimiento tarea = TareaMantenimiento.lubricarCadena,
  DateTime? fecha,
  int? odometroM = 350000,
  String? nota,
}) {
  final f = fecha ?? sabado;
  return RegistroMantenimiento(
    id: IdsBici.mantenimiento(p, bicicletaId, tarea.id, f),
    bicicletaId: bicicletaId,
    tarea: tarea,
    fecha: f,
    odometroM: odometroM,
    nota: nota,
  );
}

ListaMusica lista({
  String? id,
  String nombre = 'Para pedalear (ejemplo)',
  ActividadMusica actividad = ActividadMusica.bicicleta,
  AppMusica app = AppMusica.spotify,
  String enlace = 'https://musica.ejemplo.test/lista/abc123',
  int orden = 1,
}) => ListaMusica(
  id: id ?? IdsBici.listaMusica(),
  nombre: nombre,
  actividad: actividad,
  app: app,
  enlace: enlace,
  orden: orden,
);
