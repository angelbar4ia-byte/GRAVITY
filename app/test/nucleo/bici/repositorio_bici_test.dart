// El repositorio local de la bicicleta (B3): local primero, validación previa
// como la del servidor, último gana, ids v5 deterministas, borrado por alcance
// (la música fuera del borrado de la bicicleta) y bajada del servidor.
import 'dart:convert';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/bici/validacion_bici.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/gimnasio/uuid_v5.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import 'ayuda_bici.dart' as ej;

class _EnviadorMudo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;
  late RepositorioBici repo;

  setUp(() {
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 11, 28, 12, 30);
    cola = ColaSinConexion(
      base: base,
      enviador: _EnviadorMudo(),
      reloj: () => ahora,
    );
    repo = RepositorioBici(base, cola: cola, reloj: () => ahora);
  });

  tearDown(() async {
    await cola.cerrar();
    await base.close();
  });

  Future<List<RegistroPendiente>> enCola() => cola.registros();

  group('ids', () {
    test('la salida es v5 de persona, fecha y número; el mismo hecho, el mismo id',
        () {
      final a = IdsBici.salida(ej.persona, ej.sabado);
      expect(esUuidDeVersion(a, 5), isTrue);
      expect(a, IdsBici.salida(ej.persona, DateTime(2026, 11, 28, 9, 30)));
      expect(a, isNot(IdsBici.salida(ej.persona, ej.sabado, n: 2)));
      expect(a, isNot(IdsBici.salida(ej.persona, ej.sabado2)));
    });

    test('la persona entra en el id: dos personas, dos ids', () {
      expect(
        IdsBici.salida(ej.persona, ej.sabado),
        isNot(IdsBici.salida(ej.otraPersona, ej.sabado)),
      );
      expect(
        IdsBici.mantenimiento(ej.persona, 'b', 'lubricar_cadena', ej.sabado),
        isNot(
          IdsBici.mantenimiento(ej.otraPersona, 'b', 'lubricar_cadena', ej.sabado),
        ),
      );
    });

    test('el mantenimiento es v5 de persona, bicicleta, tarea y fecha', () {
      final a = IdsBici.mantenimiento(ej.persona, 'b1', 'lubricar_cadena', ej.sabado);
      expect(esUuidDeVersion(a, 5), isTrue);
      expect(
        a,
        isNot(IdsBici.mantenimiento(ej.persona, 'b2', 'lubricar_cadena', ej.sabado)),
      );
      expect(
        a,
        isNot(IdsBici.mantenimiento(ej.persona, 'b1', 'limpiar_transmision', ej.sabado)),
      );
      expect(a, isNot(IdsBici.mantenimiento(ej.persona, 'b1', 'lubricar_cadena', ej.sabado2)));
    });

    test('el espacio de nombres es de la versión 4 y no cambia', () {
      expect(esUuidDeVersion(espacioIdsBici, 4), isTrue);
      expect(espacioIdsBici, '7e2a4c18-5b9d-4f63-8a1c-d3f09b6e5a27');
      expect(
        IdsBici.salida('p', DateTime(2026, 1, 1)),
        uuidV5(espacioIdsBici, 'salida|p|2026-01-01|1'),
      );
    });

    test('bicicletas y listas son v4', () {
      expect(esUuidDeVersion(IdsBici.bicicleta(), 4), isTrue);
      expect(esUuidDeVersion(IdsBici.listaMusica(), 4), isTrue);
    });

    test('una salida con un id que no es el suyo se rechaza (daría 23505)',
        () async {
      final mala = Salida(id: IdsBici.bicicleta(), fecha: ej.sabado);
      await expectLater(
        repo.guardarSalida(ej.persona, mala),
        throwsA(isA<FilaBiciInvalida>().having((e) => e.campo, 'campo', 'id')),
      );
      // El id de OTRA persona tampoco.
      await expectLater(
        repo.guardarSalida(
          ej.persona,
          ej.salida(p: ej.otraPersona),
        ),
        throwsA(isA<FilaBiciInvalida>()),
      );
      expect(await repo.salidas(ej.persona), isEmpty);
      expect(await enCola(), isEmpty);
    });

    test('un mantenimiento con otro id se rechaza', () async {
      final b = ej.bicicleta();
      final m = RegistroMantenimiento(
        id: IdsBici.bicicleta(),
        bicicletaId: b.id,
        tarea: TareaMantenimiento.lubricarCadena,
        fecha: ej.sabado,
        odometroM: 1000,
      );
      await expectLater(
        repo.guardarMantenimiento(ej.persona, m),
        throwsA(isA<FilaBiciInvalida>()),
      );
    });
  });

  group('validación previa (las reglas del servidor)', () {
    Future<void> rechaza(
      Future<Object?> Function() accion,
      String campo,
    ) async {
      await expectLater(
        accion(),
        throwsA(isA<FilaBiciInvalida>().having((e) => e.campo, 'campo', campo)),
      );
      // Nada entró: ni a lo local ni a la cola.
      expect(await enCola(), isEmpty);
    }

    test('salida: esfuerzo, distancia, duración, n y motivo', () async {
      await rechaza(
        () => repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 6)),
        'esfuerzo',
      );
      await rechaza(
        () => repo.guardarSalida(ej.persona, ej.salida(distanciaM: 1000001)),
        'distancia_m',
      );
      await rechaza(
        () => repo.guardarSalida(ej.persona, ej.salida(duracionMin: 1441)),
        'duracion_min',
      );
      await rechaza(
        () => repo.guardarSalida(ej.persona, ej.salida(n: 4)),
        'n',
      );
      await rechaza(
        () => repo.guardarSalida(
          ej.persona,
          ej.salida(motivo: MotivoOmision.clima), // con estado «hecha»
        ),
        'motivo',
      );
      expect(await repo.salidas(ej.persona), isEmpty);
    });

    test('una omitida con motivo sí pasa', () async {
      await repo.guardarSalida(
        ej.persona,
        ej.salida(
          estado: EstadoSalida.omitida,
          motivo: MotivoOmision.clima,
          distanciaM: null,
          esfuerzo: null,
        ),
      );
      expect((await repo.salidas(ej.persona)).single.motivo, 'clima');
    });

    test('bicicleta: nombre, odómetro e intervalos', () async {
      await rechaza(
        () => repo.guardarBicicleta(ej.persona, ej.bicicleta(nombre: '   ')),
        'nombre',
      );
      await rechaza(
        () => repo.guardarBicicleta(
          ej.persona,
          ej.bicicleta(nombre: 'x' * 41),
        ),
        'nombre',
      );
      await rechaza(
        () => repo.guardarBicicleta(
          ej.persona,
          ej.bicicleta(odometroInicialM: 200000001),
        ),
        'odometro_inicial_m',
      );
      await rechaza(
        () => repo.guardarBicicleta(
          ej.persona,
          ej.bicicleta(
            intervalos: {
              TareaMantenimiento.lubricarCadena: const IntervaloMantenimiento(
                km: 0, // un intervalo de 0 km se rechaza (CA-B-06)
              ),
            },
          ),
        ),
        'intervalos',
      );
    });

    test('mantenimiento: una lectura sin km se rechaza; la nota, 120', () async {
      final b = ej.bicicleta();
      await rechaza(
        () => repo.guardarMantenimiento(
          ej.persona,
          ej.mantenimiento(
            bicicletaId: b.id,
            tarea: TareaMantenimiento.lecturaOdometro,
            odometroM: null,
          ),
        ),
        'odometro_m',
      );
      await rechaza(
        () => repo.guardarMantenimiento(
          ej.persona,
          ej.mantenimiento(bicicletaId: b.id, nota: 'n' * 121),
        ),
        'nota',
      );
    });

    test('música: solo https, 10 a 300 caracteres, sin coordenadas', () async {
      for (final malo in [
        'http://musica.ejemplo.test/lista',
        'javascript:alert(1)',
        'intent://x#Intent;end',
        'file:///sdcard/x',
        'https://a',
        'https://${'a' * 300}.test',
        'https://musica.ejemplo.test/a b',
        // https, pero no es un servicio de música de la lista cerrada: el
        // servidor lo rechazaría con 23514 (migración 20261156).
        'https://musica.ejemplo.test/lista',
        'https://spotify.com.malo.test/playlist/abc',
        'https://open.spotify.com.malo.test/playlist/abc',
        // Un enlace con coordenadas es una ruta: va solo al equipo.
        'https://mapas.ejemplo.test/?q=19.432608,-99.133208',
      ]) {
        await rechaza(
          () => repo.guardarListaMusica(ej.persona, ej.lista(enlace: malo)),
          'enlace',
        );
      }
      await rechaza(
        () => repo.guardarListaMusica(ej.persona, ej.lista(orden: 21)),
        'orden',
      );
    });

    test('perfil: la lista de preparación admite hasta 10 propios', () async {
      var prep = const PreparacionPersonal();
      for (var i = 0; i < 10; i++) {
        prep = prep.conPropio('Punto $i');
      }
      await repo.guardarPerfil(ej.persona, PerfilBici(preparacion: prep));
      final fila = (await repo.perfil(ej.persona))!;
      expect(
        fila.preparacionComoLista.whereType<Map>().where(
          (e) => e.containsKey('texto'),
        ),
        hasLength(10),
      );
      // El once lo rechaza el dominio y, si llegara, el repositorio.
      expect(() => prep.conPropio('uno más'), throwsArgumentError);
    });

    test('el servidor ve una lista; el dominio, el mapa de siempre', () async {
      final p = PerfilBici(
        preparacion: const PreparacionPersonal(
          apagados: {'protector_solar'},
        ).conPropio('Cargar la cámara'),
      );
      await repo.guardarPerfil(ej.persona, p);
      final fila = (await repo.perfil(ej.persona))!;
      final aServidor = fila.aMapaServidor()['preparacion']! as List;
      expect(
        aServidor.whereType<Map>().firstWhere(
          (e) => e['id'] == 'protector_solar',
        )['activo'],
        false,
      );
      // Vuelve al dominio igual.
      final de = fila.aPerfil();
      expect(de.preparacion.apagados, {'protector_solar'});
      expect(de.preparacion.propios, ['Cargar la cámara']);
    });

    test('las claves de ubicación nunca pasan', () {
      expect(
        () => validarFilaBici('hab_bici_salidas', {
          'id': IdsBici.salida('p', ej.sabado),
          'fecha': '2026-11-28',
          'n': 1,
          'estado': 'hecha',
          'acompanado': false,
          'ruta': 'Vuelta al cerro',
          'modificado_en': '2026-11-28T10:00:00Z',
        }),
        throwsA(isA<FilaBiciInvalida>().having((e) => e.campo, 'campo', 'ruta')),
      );
      for (final k in ['latitud', 'lon', 'traza', 'contacto', 'telefono']) {
        expect(
          () => validarFilaBici('hab_bici_salidas', {k: 'x'}),
          throwsA(isA<FilaBiciInvalida>()),
          reason: k,
        );
      }
    });

    test('un https que no es de un servicio de música no entra a la cola', () {
      Map<String, Object?> fila(String enlace) => {
        'id': IdsBici.bicicleta(),
        'nombre': 'Lista',
        'actividad': 'bicicleta',
        'app': 'spotify',
        'enlace': enlace,
        'orden': 1,
        'modificado_en': '2026-11-28T10:00:00Z',
      };
      expect(
        () => validarFilaBici(
          'hab_musica_listas',
          fila('https://cualquier-sitio.ejemplo.test/lista/abc'),
        ),
        throwsA(isA<FilaBiciInvalida>()),
      );
      // Los servicios de la lista sí pasan.
      validarFilaBici(
        'hab_musica_listas',
        fila('https://open.spotify.com/playlist/abc123'),
      );
      validarFilaBici(
        'hab_musica_listas',
        fila('https://music.apple.com/mx/playlist/abc'),
      );
    });

    test('el error nombra el campo y nunca el valor', () {
      try {
        validarFilaBici('hab_musica_listas', {
          'id': IdsBici.bicicleta(),
          'nombre': 'Lista secreta',
          'actividad': 'bicicleta',
          'app': 'spotify',
          'enlace': 'http://secreto.ejemplo.test/x',
          'orden': 1,
          'modificado_en': '2026-11-28T10:00:00Z',
        });
        fail('debió lanzar');
      } on FilaBiciInvalida catch (e) {
        expect(e.toString(), contains('enlace'));
        expect(e.toString(), isNot(contains('secreto')));
      }
    });
  });

  group('local primero', () {
    test('lo guardado se lee al instante y entra a la cola con el tipo y el '
        'mismo id', () async {
      final b = ej.bicicleta();
      await repo.guardarBicicleta(ej.persona, b);
      final s = ej.salida(bicicletaId: b.id);
      await repo.guardarSalida(ej.persona, s);
      await repo.guardarMantenimiento(
        ej.persona,
        ej.mantenimiento(bicicletaId: b.id),
      );
      await repo.guardarListaMusica(ej.persona, ej.lista());
      await repo.guardarPerfil(ej.persona, PerfilBici(bicicletaActivaId: b.id));

      expect((await repo.salidas(ej.persona)).single.id, s.id);
      expect((await repo.perfil(ej.persona))!.bicicletaActivaId, b.id);
      final tipos = {for (final r in await enCola()) r.tipo};
      expect(tipos, TipoColaBici.altas);
      final carga = (await enCola()).firstWhere(
        (r) => r.tipo == TipoColaBici.salida,
      );
      expect(carga.carga, contains(s.id));
      expect(carga.personaId, ej.persona);
    });

    test('la cola no lleva columnas del servidor y sí el modificado_en', () async {
      await repo.guardarSalida(ej.persona, ej.salida());
      final carga = (await enCola()).single.carga;
      for (final c in columnasQuePoneElServidorBici['hab_bici_salidas']!) {
        expect(carga, isNot(contains('"$c"')));
      }
      expect(carga, contains('modificado_en'));
    });

    test('el domicilio de nadie: no hay columna de ubicación en las filas',
        () async {
      await repo.guardarSalida(ej.persona, ej.salida());
      final fila = (await repo.salidas(ej.persona)).single;
      for (final k in fila.aMapaServidor().keys) {
        expect(claveHablaDeUbicacion(k), isFalse, reason: k);
      }
    });

    test('dos personas con el mismo id de bicicleta son dos filas', () async {
      final b = ej.bicicleta();
      await repo.guardarBicicleta(ej.persona, b);
      await repo.guardarBicicleta(ej.otraPersona, b);
      expect(await repo.bicicletas(ej.persona), hasLength(1));
      expect(await repo.bicicletas(ej.otraPersona), hasLength(1));
      await repo.borrarBicicleta(ej.persona, b.id);
      expect(await repo.bicicletas(ej.persona), isEmpty);
      expect(await repo.bicicletas(ej.otraPersona), hasLength(1));
    });

    test('último cambio gana y la hora nunca retrocede para esa fila', () async {
      final s = ej.salida(esfuerzo: 2);
      await repo.guardarSalida(ej.persona, s);
      final t1 = (await repo.salidaDelDia(ej.persona, ej.sabado))!.modificadoEn;
      // El reloj del equipo se atrasa una hora.
      ahora = ahora.subtract(const Duration(hours: 1));
      await repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 4));
      final fila = (await repo.salidaDelDia(ej.persona, ej.sabado))!;
      expect(fila.esfuerzo, 4);
      expect(fila.modificadoEn.isBefore(t1), isFalse);
    });

    test('las salidas se listan de la más nueva a la más vieja y se acotan',
        () async {
      await repo.guardarSalida(ej.persona, ej.salida(fecha: ej.sabado));
      await repo.guardarSalida(ej.persona, ej.salida(fecha: ej.sabado2));
      await repo.guardarSalida(ej.persona, ej.salida(n: 2));
      final todas = await repo.salidas(ej.persona);
      expect(todas.map((s) => s.fecha), ['2026-12-05', '2026-11-28', '2026-11-28']);
      expect(todas[1].n, 2);
      expect(
        await repo.salidas(ej.persona, desde: '2026-12-01'),
        hasLength(1),
      );
    });

    test('el odómetro del dominio sale de las filas locales (350 + 62 + 58)',
        () async {
      final b = ej.bicicleta(odometroInicialM: 350000);
      await repo.guardarBicicleta(ej.persona, b);
      await repo.guardarSalida(
        ej.persona,
        ej.salida(bicicletaId: b.id, distanciaM: 62000),
      );
      await repo.guardarSalida(
        ej.persona,
        ej.salida(fecha: ej.sabado2, bicicletaId: b.id, distanciaM: 58000),
      );
      final bici = (await repo.bicicleta(ej.persona, b.id))!.aBicicleta();
      final salidas = [
        for (final f in await repo.salidas(ej.persona)) f.aSalida(),
      ];
      expect(odometroM(bici: bici, salidas: salidas), 470000);
      // Una salida sin bicicleta no suma a ninguna.
      await repo.guardarSalida(
        ej.persona,
        ej.salida(n: 2, distanciaM: 99000),
      );
      final con = [
        for (final f in await repo.salidas(ej.persona)) f.aSalida(),
      ];
      expect(odometroM(bici: bici, salidas: con), 470000);
    });

    test('las filas vuelven al dominio con todo lo que guardaron', () async {
      final b = ej.bicicleta(
        intervalos: {
          TareaMantenimiento.lubricarCadena: const IntervaloMantenimiento(
            km: 200,
            semanas: 6,
          ),
          TareaMantenimiento.revisionGeneral: const IntervaloMantenimiento(),
        },
      );
      await repo.guardarBicicleta(ej.persona, b);
      final de = (await repo.bicicleta(ej.persona, b.id))!.aBicicleta();
      expect(de.nombre, b.nombre);
      expect(de.tipo, TipoBicicleta.montana);
      expect(
        de.intervaloDe(TareaMantenimiento.lubricarCadena)!.km,
        200,
      );
      expect(
        de.intervaloDe(TareaMantenimiento.revisionGeneral)!.desactivado,
        isTrue,
      );
      final s = ej.salida(bicicletaId: b.id);
      await repo.guardarSalida(ej.persona, s);
      final ds = (await repo.salidaDelDia(ej.persona, ej.sabado))!.aSalida();
      expect(ds.inicioMin, 480);
      expect(ds.distanciaM, 62000);
      expect(ds.superficie, SuperficieSalida.mixta);
      expect(ds.clima, ClimaSalida.despejado);
      expect(ds.estado, EstadoSalida.hecha);
    });

    test('marcar «Entendido» guarda la fecha y conserva lo demás', () async {
      await repo.guardarPerfil(
        ej.persona,
        PerfilBici(
          reglas: const ReglasBicicleta().copiaCon(margenRevisionMin: 60),
        ),
      );
      expect((await repo.perfilDominio(ej.persona)).debeMostrarAviso, isTrue);
      await repo.marcarAvisoVisto(ej.persona);
      final p = await repo.perfilDominio(ej.persona);
      expect(p.debeMostrarAviso, isFalse);
      expect(p.reglas.margenRevisionMin, 60);
    });
  });

  group('borrar mis datos: la música queda fuera del alcance «bicicleta»', () {
    Future<void> sembrar() async {
      final b = ej.bicicleta();
      await repo.guardarBicicleta(ej.persona, b);
      await repo.guardarSalida(ej.persona, ej.salida(bicicletaId: b.id));
      await repo.guardarMantenimiento(
        ej.persona,
        ej.mantenimiento(bicicletaId: b.id),
      );
      await repo.guardarPerfil(ej.persona, PerfilBici(bicicletaActivaId: b.id));
      await repo.guardarListaMusica(ej.persona, ej.lista());
      // Otra persona del mismo equipo: no se toca.
      await repo.guardarSalida(
        ej.otraPersona,
        ej.salida(p: ej.otraPersona),
      );
      await repo.guardarListaMusica(ej.otraPersona, ej.lista());
    }

    test('«bicicleta» borra las cuatro tablas y su cola, NO la música', () async {
      await sembrar();
      await repo.borrarBiciDe(ej.persona);
      expect(await repo.salidas(ej.persona), isEmpty);
      expect(await repo.bicicletas(ej.persona), isEmpty);
      expect(await repo.mantenimientos(ej.persona), isEmpty);
      expect(await repo.perfil(ej.persona), isNull);
      // La música se queda, y su entrada en la cola también.
      expect(await repo.listasMusica(ej.persona), hasLength(1));
      final tipos = [
        for (final r in await enCola())
          if (r.personaId == ej.persona) r.tipo,
      ];
      expect(tipos, [TipoColaBici.musica]);
      // La otra persona no se toca.
      expect(await repo.salidas(ej.otraPersona), hasLength(1));
      expect(await repo.listasMusica(ej.otraPersona), hasLength(1));
    });

    test('«todo» también borra la música y su cola', () async {
      await sembrar();
      await repo.borrarTodoDe(ej.persona);
      expect(await repo.listasMusica(ej.persona), isEmpty);
      expect(
        [for (final r in await enCola()) if (r.personaId == ej.persona) r],
        isEmpty,
      );
      expect(await repo.salidas(ej.otraPersona), hasLength(1));
    });

    test('borrarSegunAlcance(incluirMusica) lo une para «Borrar mis datos»',
        () async {
      await sembrar();
      await repo.borrarSegunAlcance(ej.persona, incluirMusica: false);
      expect(await repo.listasMusica(ej.persona), hasLength(1));
      await repo.borrarSegunAlcance(ej.persona, incluirMusica: true);
      expect(await repo.listasMusica(ej.persona), isEmpty);
    });

    test('salir de la tablet (sin cola) borra la copia y deja lo pendiente',
        () async {
      await sembrar();
      await repo.borrarTodoDe(ej.persona, incluirCola: false);
      expect(await repo.salidas(ej.persona), isEmpty);
      expect(
        [for (final r in await enCola()) if (r.personaId == ej.persona) r],
        isNotEmpty,
      );
    });
  });

  group('bajada desde el servidor', () {
    Map<String, Object?> remotaSalida({
      String modificado = '2026-11-28T15:00:00Z',
      int esfuerzo = 4,
    }) => {
      'id': IdsBici.salida(ej.persona, ej.sabado),
      'fecha': '2026-11-28',
      'n': 1,
      'bloque_id': null,
      'bicicleta_id': null,
      'inicio': '08:00:00',
      'duracion_min': 240,
      'distancia_m': 62000,
      'desnivel_m': 410,
      'superficie': 'mixta',
      'esfuerzo': esfuerzo,
      'clima': 'despejado',
      'acompanado': false,
      'estado': 'hecha',
      'motivo': null,
      'modificado_en': modificado,
      // Columnas que pone el servidor: se ignoran.
      'persona_id': ej.persona,
      'hogar_id': 'h',
      'actualizado_en': '2026-11-28T15:00:01Z',
    };

    test('trae lo del servidor, normaliza la hora y no encola nada', () async {
      final n = await repo.fusionarDelServidor(
        ej.persona,
        salidas: [remotaSalida()],
      );
      expect(n, 1);
      final fila = (await repo.salidaDelDia(ej.persona, ej.sabado))!;
      expect(fila.inicio, '08:00');
      expect(fila.esfuerzo, 4);
      expect(await enCola(), isEmpty);
    });

    test('lo local más nuevo o igual se queda (último gana)', () async {
      await repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 2));
      final n = await repo.fusionarDelServidor(
        ej.persona,
        salidas: [remotaSalida(modificado: '2026-11-28T10:00:00Z')],
      );
      expect(n, 0);
      expect((await repo.salidaDelDia(ej.persona, ej.sabado))!.esfuerzo, 2);
      // Una más nueva sí gana.
      final m = await repo.fusionarDelServidor(
        ej.persona,
        salidas: [remotaSalida(modificado: '2026-11-29T10:00:00Z', esfuerzo: 5)],
      );
      expect(m, 1);
      expect((await repo.salidaDelDia(ej.persona, ej.sabado))!.esfuerzo, 5);
    });

    test('una fila ajena que no cumple las reglas se omite', () async {
      final mala = remotaSalida()..['esfuerzo'] = 9;
      final n = await repo.fusionarDelServidor(ej.persona, salidas: [mala]);
      expect(n, 0);
      expect(await repo.salidas(ej.persona), isEmpty);
    });
 
    group('respeta los borrados que esperan en la cola (B7-M8)', () {
      Map<String, Object?> remotaMant(String bici) => {
        ...ej.mantenimiento(bicicletaId: bici).aJson(),
        'modificado_en': '2026-11-28T15:00:00Z',
      };

      test('una salida deshecha sin señal no resucita al bajar', () async {
        await repo.guardarSalida(ej.persona, ej.salida());
        final remota = (await repo.salidaDelDia(ej.persona, ej.sabado))!
            .aMapaServidor();
        await repo.borrarSalida(ej.persona, remota['id']! as String);
        expect(await repo.salidas(ej.persona), isEmpty);
        final n = await repo.fusionarDelServidor(ej.persona, salidas: [remota]);
        expect(n, 0);
        expect(await repo.salidas(ej.persona), isEmpty);
      });

      test('un mantenimiento deshecho tampoco', () async {
        final b = ej.bicicleta();
        await repo.guardarBicicleta(ej.persona, b);
        final r = ej.mantenimiento(bicicletaId: b.id);
        await repo.guardarMantenimiento(ej.persona, r);
        await repo.borrarMantenimiento(ej.persona, r.id);
        await repo.fusionarDelServidor(
          ej.persona,
          mantenimientos: [remotaMant(b.id)],
        );
        expect(await repo.mantenimientos(ej.persona), isEmpty);
      });

      test(
        'una bicicleta quitada: ni ella ni sus mantenimientos vuelven y las '
        'salidas y el perfil quedan sin bicicleta',
        () async {
          final b = ej.bicicleta();
          await repo.guardarBicicleta(ej.persona, b);
          await repo.guardarPerfil(
            ej.persona,
            PerfilBici(bicicletaActivaId: b.id),
          );
          await repo.borrarBicicleta(ej.persona, b.id);
          await repo.fusionarDelServidor(
            ej.persona,
            bicicletas: [
              {...b.aJson(), 'modificado_en': '2026-11-28T15:00:00Z'},
            ],
            mantenimientos: [remotaMant(b.id)],
            salidas: [remotaSalida()..['bicicleta_id'] = b.id],
            perfil: [
              {
                'bicicleta_activa_id': b.id,
                'duracion_prevista_min': 240,
                'margen_revision_min': 30,
                'carga_piernas': 'normal',
                'tope_aumento_pct': 20,
                'preparacion': <Object?>[],
                'modificado_en': '2026-11-28T15:00:00Z',
              },
            ],
          );
          expect(await repo.bicicletas(ej.persona), isEmpty);
          expect(await repo.mantenimientos(ej.persona), isEmpty);
          expect(
            (await repo.salidaDelDia(ej.persona, ej.sabado))!.bicicletaId,
            isNull,
          );
          expect((await repo.perfil(ej.persona))!.bicicletaActivaId, isNull);
        },
      );

      test('un enlace de música quitado no vuelve', () async {
        final l = ej.lista();
        await repo.guardarListaMusica(ej.persona, l);
        final remota = (await repo.listasMusica(ej.persona)).single
            .aMapaServidor();
        await repo.borrarListaMusica(ej.persona, l.id);
        await repo.fusionarDelServidor(ej.persona, listasMusica: [remota]);
        expect(await repo.listasMusica(ej.persona), isEmpty);
      });

      test('si la persona la volvió a crear, se compara como siempre', () async {
        await repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 2));
        final id = IdsBici.salida(ej.persona, ej.sabado);
        await repo.borrarSalida(ej.persona, id);
        await repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 4));
        await repo.fusionarDelServidor(
          ej.persona,
          salidas: [remotaSalida(modificado: '2026-11-28T10:00:00Z')],
        );
        expect((await repo.salidaDelDia(ej.persona, ej.sabado))!.esfuerzo, 4);
      });

      test('el borrado pendiente de otra persona no cuenta', () async {
        final id = IdsBici.salida(ej.persona, ej.sabado);
        // Beto quitó una fila con el mismo id; Ana no ha quitado nada.
        await repo.borrarSalida(ej.otraPersona, id);
        final n = await repo.fusionarDelServidor(
          ej.persona,
          salidas: [remotaSalida()],
        );
        expect(n, 1);
        expect(await repo.salidas(ej.persona), hasLength(1));
      });

      test('un borrado ya enviado no impide traerla', () async {
        await repo.guardarSalida(ej.persona, ej.salida());
        final remota = (await repo.salidaDelDia(ej.persona, ej.sabado))!
            .aMapaServidor();
        await repo.borrarSalida(ej.persona, remota['id']! as String);
        final pendiente = (await enCola()).singleWhere(
          (r) => r.tipo == TipoColaBici.salidaBorrar,
        );
        await (base.update(base.pendientes)
              ..where((t) => t.id.equals(pendiente.id)))
            .write(
              const PendientesCompanion(estado: Value(EstadoPendiente.enviado)),
            );
        await repo.fusionarDelServidor(ej.persona, salidas: [remota]);
        expect(await repo.salidas(ej.persona), hasLength(1));
      });
    });

    test('aMapaServidor() de perfil y de mantenimiento da enteros (B7-B2)',
        () async {
      final b = ej.bicicleta();
      await repo.guardarBicicleta(ej.persona, b);
      await repo.guardarMantenimiento(
        ej.persona,
        ej.mantenimiento(bicicletaId: b.id, odometroM: 351000),
      );
      await repo.guardarPerfil(
        ej.persona,
        PerfilBici(
          reglas: const ReglasBicicleta().copiaCon(duracionPrevistaMin: 210),
        ),
      );
      final m = (await repo.mantenimientos(ej.persona)).single.aMapaServidor();
      final p = (await repo.perfil(ej.persona))!.aMapaServidor();
      expect(m['odometro_m'], 351000);
      expect(p['duracion_prevista_min'], 210);
      // Todo lo que el mapa lleva se puede serializar (sin funciones).
      expect(() => jsonEncode(m), returnsNormally);
      expect(() => jsonEncode(p), returnsNormally);
    });
  });
}
