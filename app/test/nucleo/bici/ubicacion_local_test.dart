// CA-B-25 (decisión D-B): las rutas, los enlaces de ruta, los vínculos
// salida↔ruta y el contacto de emergencia son SOLO LOCALES. Se guardan
// únicamente en el almacén local cifrado con la llave local (cuarto tipo,
// `ubicacion_local`); ninguna cola, subida ni consulta a la red los contiene (se
// busca una cadena marcada en todo lo persistido —la base local, la cola, el
// almacén seguro— y en todo lo enviado con el servidor simulado); activar la
// nube de los otros dos tipos sensibles no los sube; la laptop y la tablet
// pública ni los muestran ni los guardan. El respaldo automático de Android no
// incluye nada.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:gravity/nucleo/sensibles/nube_cifrada.dart';
import 'package:gravity/nucleo/sensibles/nube_habitos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show DocumentoSensible, ElementoDoc, PerfilBici;

import 'ayuda_bici.dart' as ej;
import 'servidor_hab_simulado.dart';

const persona = ej.persona;

RutaLocal ruta({
  String id = 'r1',
  String nombre = 'Vuelta al cerro',
  String? enlace,
  String? nota,
  List<TramoRuta> tramos = const [],
}) => RutaLocal(
  id: id,
  nombre: nombre,
  superficie: 'mixta',
  distanciaM: 42000,
  desnivelM: 310,
  tiempoEstMin: 210,
  dificultad: 3,
  tramos: tramos,
  enlace: enlace,
  nota: nota,
);

ContactoLocal contacto({String nombre = 'Mi contacto'}) => ContactoLocal(
  nombre: nombre,
  telefono: ej.telefonoDeEjemplo,
  mensaje: 'Salgo en bici; si no sé de ti, llámame.',
);

class _Enviador implements Enviador {
  final List<PeticionEnvio> vistas = [];

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async {
    vistas.add(peticion);
    return ResultadoEnvio.enviado;
  }
}

class _Equipo {
  _Equipo({
    this.equipo = TipoEquipoAvisos.telefono,
    bool llavesPermitidas = true,
  }) {
    almacen = AlmacenSeguroEnMemoria();
    llaves = LlavesHabitos(almacen, permitido: () => llavesPermitidas);
    sobres = AlmacenDeSobres(almacen);
    modos = ModosLocales(almacen);
    ubicacion = UbicacionLocal(
      llaves: llaves,
      sobres: sobres,
      modos: modos,
      persona: persona,
      equipoLaAdmite: () => equipoAdmiteUbicacion(equipo),
      ahora: () => DateTime.utc(2026, 11, 28, 12),
    );
  }

  final TipoEquipoAvisos equipo;
  late final AlmacenSeguroEnMemoria almacen;
  late final LlavesHabitos llaves;
  late final AlmacenDeSobres sobres;
  late final ModosLocales modos;
  late final UbicacionLocal ubicacion;

  /// TODO lo que hay persistido en el almacén seguro (claves y valores).
  String get todoLoPersistido =>
      jsonEncode(almacen.datos) + almacen.datos.keys.join(' ');
}

/// Todo lo que hay en la base local (drift): cada fila de cada tabla.
Future<String> volcarBase(BaseLocal base) async {
  final nombres = await base
      .customSelect(
        "select name from sqlite_master where type = 'table' "
        "and name not like 'sqlite_%'",
      )
      .get();
  final todo = StringBuffer();
  for (final n in nombres) {
    final tabla = n.read<String>('name');
    todo.writeln(tabla);
    for (final f in await base.customSelect('select * from "$tabla"').get()) {
      todo.writeln(jsonEncode(f.data));
    }
  }
  return todo.toString();
}

void main() {
  late _Equipo telefono;

  setUp(() => telefono = _Equipo());

  group('guardar y leer, solo en el equipo', () {
    test('rutas, contacto, enlaces y vínculos se guardan, se leen y se quitan',
        () async {
      expect((await telefono.ubicacion.leer()).rutas, isEmpty);
      await telefono.ubicacion.guardarRuta(
        ruta(
          enlace: 'https://mapas.ejemplo.test/ruta/abc',
          tramos: const [
            TramoRuta(superficie: 'calle', metros: 6000),
            TramoRuta(superficie: 'terreno', metros: 12000),
          ],
        ),
      );
      await telefono.ubicacion.guardarRuta(
        ruta(id: 'r2', nombre: 'Ciclovía larga'),
      );
      await telefono.ubicacion.guardarContacto(contacto());
      await telefono.ubicacion.guardarEnlaces(
        const EnlacesLocales(
          clima: 'https://clima.ejemplo.test',
          mapa: 'https://mapas.ejemplo.test',
        ),
      );
      final salida = IdsBici.salida(persona, ej.sabado);
      await telefono.ubicacion.vincularSalida(salida, 'r1');

      var l = await telefono.ubicacion.leer();
      expect(l.enEsteEquipo, isTrue);
      expect(l.bloqueada, isFalse);
      expect(l.rutas.map((r) => r.id), unorderedEquals(['r1', 'r2']));
      final r1 = l.rutaPorId('r1')!;
      expect(r1.tramos.map((t) => t.metros), [6000, 12000]);
      expect(r1.enlace, 'https://mapas.ejemplo.test/ruta/abc');
      expect(l.contacto!.telefono, ej.telefonoDeEjemplo);
      expect(l.enlaces.clima, 'https://clima.ejemplo.test');
      expect(l.rutaDeLaSalida(salida)!.nombre, 'Vuelta al cerro');

      // Quitar una ruta quita también sus vínculos; sin tumba.
      await telefono.ubicacion.quitarRuta('r1');
      l = await telefono.ubicacion.leer();
      expect(l.rutas.map((r) => r.id), ['r2']);
      expect(l.rutaDeLaSalida(salida), isNull);
      await telefono.ubicacion.quitarContacto();
      expect((await telefono.ubicacion.leer()).contacto, isNull);
      await telefono.ubicacion.guardarEnlaces(const EnlacesLocales());
      expect((await telefono.ubicacion.leer()).enlaces.vacio, isTrue);
    });

    test('van como sobre del cuarto tipo ubicacion_local y cifradas con la '
        'llave local', () async {
      await telefono.ubicacion.guardarRuta(ruta());
      final sobres = await telefono.sobres.todos(persona);
      expect(sobres, isNotEmpty);
      for (final s in sobres) {
        expect(s.tipo, TipoSensible.ubicacionLocal);
        expect(s.tipo.valor, 'ubicacion_local');
      }
      final local = await telefono.llaves.llaveDeTipo(
        persona,
        TipoSensible.ubicacionLocal,
        ModoSensible.soloTelefono,
      );
      final pidiendoNube = await telefono.llaves.llaveDeTipo(
        persona,
        TipoSensible.ubicacionLocal,
        ModoSensible.nubeCifrada,
      );
      expect(pidiendoNube, local);
    });

    test(
      'nada en claro: ni el nombre, ni el enlace, ni el teléfono, ni la nota',
      () async {
        await telefono.ubicacion.guardarRuta(
          ruta(
            nombre: 'Ruta ${ej.marcaDeUbicacion}',
            enlace: 'https://mapas.ejemplo.test/?q=19.4326,-99.1332',
            nota: 'Nota ${ej.marcaDeUbicacion}',
          ),
        );
        await telefono.ubicacion.guardarContacto(
          contacto(nombre: ej.marcaDeContacto),
        );
        await telefono.ubicacion.guardarEnlaces(
          const EnlacesLocales(mapa: 'https://mapas.ejemplo.test/secreto'),
        );
        await telefono.ubicacion.vincularSalida('salida-1', 'r1');
        final todo = telefono.todoLoPersistido;
        expect(todo, isNot(contains(ej.marcaDeUbicacion)));
        expect(todo, isNot(contains(ej.marcaDeContacto)));
        expect(todo, isNot(contains('55 5555 0188')));
        expect(todo, isNot(contains('19.4326')));
        expect(todo, isNot(contains('mapas.ejemplo')));
        expect(todo, isNot(contains('Vuelta')));
        expect(todo, isNot(contains('salida-1')));
        // El tipo del sobre sí está (es lo que el servidor jamás debe ver).
        expect(todo, contains('ubicacion_local'));
        // Y se abre en el equipo, con la llave local.
        final l = await telefono.ubicacion.leer();
        expect(l.rutas.single.nombre, 'Ruta ${ej.marcaDeUbicacion}');
        expect(l.contacto!.nombre, ej.marcaDeContacto);
      },
    );

    test('caso malo: lo que no cumple las reglas se rechaza sin guardar nada',
        () async {
      for (final r in [
        ruta(nombre: ''),
        ruta(nombre: 'x' * 61),
        ruta(enlace: 'http://mapas.ejemplo.test/x'), // sin cifrar
        ruta(enlace: 'javascript:alert(1)'),
        ruta(enlace: 'intent://x#Intent;end'),
        ruta(nota: 'x' * 201),
        ruta(
          tramos: [
            for (var i = 0; i < 13; i++)
              const TramoRuta(superficie: 'calle', metros: 100),
          ],
        ),
        ruta(tramos: const [TramoRuta(superficie: 'aire', metros: 1)]),
        RutaLocal(id: 'r9', nombre: 'a', dificultad: 6),
        RutaLocal(id: 'r9', nombre: 'a', superficie: 'nieve'),
        RutaLocal(id: 'r9', nombre: 'a', distanciaM: -1),
      ]) {
        await expectLater(
          telefono.ubicacion.guardarRuta(r),
          throwsA(isA<UbicacionInvalida>()),
          reason: r.nombre,
        );
      }
      for (final c in [
        const ContactoLocal(nombre: '', telefono: '+52 55 5555 0188'),
        const ContactoLocal(nombre: 'a', telefono: 'no es un número'),
        const ContactoLocal(nombre: 'a', telefono: '12'),
        const ContactoLocal(nombre: 'a', telefono: '1234567890123456789012'),
        ContactoLocal(nombre: 'a', telefono: '5555', mensaje: 'x' * 201),
      ]) {
        await expectLater(
          telefono.ubicacion.guardarContacto(c),
          throwsA(isA<UbicacionInvalida>()),
        );
      }
      await expectLater(
        telefono.ubicacion.guardarEnlaces(
          const EnlacesLocales(clima: 'http://clima.ejemplo.test'),
        ),
        throwsA(isA<UbicacionInvalida>()),
      );
      expect((await telefono.ubicacion.leer()).rutas, isEmpty);
      expect(await telefono.sobres.todos(persona), isEmpty);
    });

    test('hasta 50 rutas; la 51 se rechaza, pero se puede reemplazar una',
        () async {
      for (var i = 0; i < maximoRutasLocales; i++) {
        await telefono.ubicacion.guardarRuta(ruta(id: 'r$i', nombre: 'R$i'));
      }
      await expectLater(
        telefono.ubicacion.guardarRuta(ruta(id: 'nueva')),
        throwsA(isA<UbicacionLlena>()),
      );
      await telefono.ubicacion.guardarRuta(ruta(id: 'r3', nombre: 'Cambiada'));
      final l = await telefono.ubicacion.leer();
      expect(l.rutas, hasLength(maximoRutasLocales));
      expect(l.rutaPorId('r3')!.nombre, 'Cambiada');
    });

    test('los vínculos viejos se olvidan al pasar de 200', () async {
      for (var i = 0; i < maximoVinculosLocales + 5; i++) {
        await telefono.ubicacion.vincularSalida('s$i', 'r1');
      }
      final l = await telefono.ubicacion.leer();
      expect(l.rutaDeSalida, hasLength(maximoVinculosLocales));
      expect(l.rutaDeSalida.containsKey('s${maximoVinculosLocales + 4}'), isTrue);
    });

    test('R6: ningún error lleva el contenido', () async {
      for (final e in <Object>[
        const UbicacionInvalida('nombre'),
        const UbicacionNoDisponible(),
        const UbicacionLlena(),
      ]) {
        expect('$e', isNot(contains(ej.marcaDeUbicacion)));
      }
      try {
        await telefono.ubicacion.guardarRuta(
          ruta(nombre: ej.marcaDeUbicacion, enlace: 'http://${ej.marcaDeUbicacion}'),
        );
      } on UbicacionInvalida catch (e) {
        expect('$e', isNot(contains(ej.marcaDeUbicacion)));
      }
    });

    test('guardar un contacto es escribirlo a mano: no lee la libreta', () {
      // La clase no tiene ninguna forma de importar de la libreta de contactos:
      // solo el nombre y el número que la persona escribió.
      expect(
        const ContactoLocal(nombre: 'a', telefono: '5555').aMapaLocal().keys,
        {'nombre', 'telefono', 'mensaje'},
      );
    });
  });

  group('no tiene modo ni nube', () {
    test(
      'siempre solo teléfono; no se puede pasar a la nube ni se guarda un modo',
      () async {
        expect(TipoSensible.ubicacionLocal.admiteNube, isFalse);
        expect(TipoSensible.ubicacionLocal.soloLocal, isTrue);
        expect(TipoSensible.enNube, [
          TipoSensible.habitosSensibles,
          TipoSensible.diarioOracion,
        ]);
        expect(TipoSensible.soloEnEquipo, [
          TipoSensible.saludLocal,
          TipoSensible.ubicacionLocal,
        ]);
        expect(
          await telefono.modos.modo(persona, TipoSensible.ubicacionLocal),
          ModoSensible.soloTelefono,
        );
        expect(
          () => telefono.modos.fijar(
            persona,
            TipoSensible.ubicacionLocal,
            ModoSensible.nubeCifrada,
          ),
          throwsArgumentError,
        );
        expect(
          telefono.almacen.datos.keys.where((k) => k.contains('ubicacion_local')),
          isEmpty,
        );
        // Un valor "nube" colado a mano en el almacén no lo cambia.
        await telefono.almacen.escribir(
          'hab.modo.$persona.ubicacion_local',
          'nube_cifrada',
        );
        expect(
          await telefono.modos.modo(persona, TipoSensible.ubicacionLocal),
          ModoSensible.soloTelefono,
        );
      },
    );

    test('el servidor de la nube ni lo conoce: pedirle algo lanza antes de la red',
        () async {
      final servidor = AdministracionNubeHabitosEnMemoria();
      expect(servidor.modos.keys, isNot(contains(TipoSensible.ubicacionLocal)));
      await expectLater(
        servidor.cambiarModo(
          TipoSensible.ubicacionLocal,
          ModoSensible.nubeCifrada,
        ),
        throwsArgumentError,
      );
      await expectLater(
        servidor.sobresDeLaNube(TipoSensible.ubicacionLocal),
        throwsArgumentError,
      );
      final nube = NubeCifradaHabitos(
        llaves: telefono.llaves,
        sobres: telefono.sobres,
        modos: telefono.modos,
        almacen: telefono.almacen,
        servidor: servidor,
      );
      await expectLater(
        nube.activar(
          persona,
          FraseDeRecuperacion.generar(),
          tipos: {TipoSensible.ubicacionLocal},
        ),
        throwsArgumentError,
      );
      await expectLater(
        nube.reiniciar(persona, tipo: TipoSensible.ubicacionLocal),
        throwsArgumentError,
      );
      expect(servidor.llamadas, 0);
    });
  });

  group(
    'caso malo: activar la nube de habitos_sensibles o diario_oracion no sube '
    'la ubicación',
    () {
      test(
        'subida diferida, nube y cola: nada de ubicacion_local, ni cifrado',
        () async {
          await telefono.ubicacion.guardarRuta(
            ruta(nombre: ej.marcaDeUbicacion),
          );
          await telefono.ubicacion.guardarContacto(
            contacto(nombre: ej.marcaDeContacto),
          );
          final servidor = AdministracionNubeHabitosEnMemoria();
          final nube = NubeCifradaHabitos(
            llaves: telefono.llaves,
            sobres: telefono.sobres,
            modos: telefono.modos,
            almacen: telefono.almacen,
            servidor: servidor,
          );
          final base = BaseLocal.enMemoria();
          addTearDown(base.close);
          final enviador = _Enviador();
          final cola = ColaSinConexion(base: base, enviador: enviador);
          addTearDown(cola.cerrar);

          // La persona activa la nube para sus DOS tipos (con una frase real).
          await nube.activar(persona, FraseDeRecuperacion.generar());
          expect(
            servidor.modos[TipoSensible.habitosSensibles],
            ModoSensible.nubeCifrada,
          );
          expect(
            servidor.modos[TipoSensible.diarioOracion],
            ModoSensible.nubeCifrada,
          );
          // Y escribe algo en un tipo que sí va a la nube.
          final llaveTipo = (await telefono.llaves.llaveDeTipo(
            persona,
            TipoSensible.diarioOracion,
            ModoSensible.nubeCifrada,
          ))!;
          final llaveIds = (await telefono.llaves.llaveDeIds(
            persona,
            ModoSensible.nubeCifrada,
          ))!;
          await telefono.sobres.guardar(
            persona,
            cifrarDocumento(
              llaveDeTipo: llaveTipo,
              llaveDeIds: llaveIds,
              persona: persona,
              tipo: TipoSensible.diarioOracion,
              claveDoc: 'dia:2026-11-23',
              documento: {
                'clave': 'dia:2026-11-23',
                'doc': DocumentoSensible({
                  'x': const ElementoDoc(
                    id: 'x',
                    clase: 'nota',
                    modificadoEn: 1,
                    datos: {'texto': 'oración'},
                  ),
                }).aJson(),
              },
            ),
          );

          final subida = SubidaDiferidaDeSobres(
            sobres: telefono.sobres,
            modos: telefono.modos,
            cola: cola,
            almacen: telefono.almacen,
          );
          expect(await subida.encolarPendientes(persona, forzar: true), 1);
          await cola.procesar();

          // Lo enviado: solo el diario; nada de ubicacion_local, ni el marcador.
          expect(enviador.vistas, hasLength(1));
          final enviado = jsonEncode(
            enviador.vistas.map((p) => p.carga).toList(),
          );
          expect(enviado, isNot(contains('ubicacion_local')));
          expect(enviado, isNot(contains(ej.marcaDeUbicacion)));
          expect(
            SubidaDiferidaDeSobres.sobresDeCarga(enviador.vistas.single.carga)
                .map((s) => s['tipo']),
            ['diario_oracion'],
          );
          // Lo que la cola persistió tampoco.
          final persistido = jsonEncode([
            for (final r in await cola.registros()) r.carga,
          ]);
          expect(persistido, isNot(contains('ubicacion_local')));
          // Lo que el "servidor" de la nube guardó.
          final enElServidor = jsonEncode([
            for (final lista in servidor.sobresPorTipo.values)
              for (final s in lista) s.aJson(),
          ]);
          expect(enElServidor, isNot(contains('ubicacion_local')));
          // Y la ubicación sigue abriéndose en el equipo, con la llave local.
          expect(
            (await telefono.ubicacion.leer()).contacto!.nombre,
            ej.marcaDeContacto,
          );
          // Nunca "por subir".
          expect(
            await telefono.sobres.porSubir(persona, TipoSensible.ubicacionLocal),
            isEmpty,
          );
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test(
        '«Reiniciar la nube» y volver a solo teléfono no tocan la ubicación',
        () async {
          await telefono.ubicacion.guardarRuta(ruta());
          final servidor = AdministracionNubeHabitosEnMemoria();
          final nube = NubeCifradaHabitos(
            llaves: telefono.llaves,
            sobres: telefono.sobres,
            modos: telefono.modos,
            almacen: telefono.almacen,
            servidor: servidor,
          );
          await nube.activar(persona, FraseDeRecuperacion.generar());
          await nube.reiniciar(persona);
          expect((await telefono.ubicacion.leer()).rutas, hasLength(1));
          expect(
            await telefono.sobres.todos(
              persona,
              tipo: TipoSensible.ubicacionLocal,
            ),
            isNotEmpty,
          );
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test(
        'el enviador rechaza un lote con un sobre ubicacion_local sin tocar la red',
        () async {
          final servidor = await ServidorHabSimulado.iniciar();
          addTearDown(servidor.cerrar);
          final cliente = await servidor.cliente(persona);
          addTearDown(cliente.dispose);
          final base = BaseLocal.enMemoria();
          addTearDown(base.close);
          final cola = ColaSinConexion(
            base: base,
            enviador: EnviadorSupabase(
              cliente,
              tablas: const {},
              funciones: const {tipoColaSobres: funcionSubirSobres},
            ),
          );
          addTearDown(cola.cerrar);
          // Un error de la app que intentara subirlo (cifrado o no).
          await cola.encolar(
            tipo: tipoColaSobres,
            personaId: persona,
            carga: {
              'p_sobres': [
                {
                  'id': 'x',
                  'tipo': 'ubicacion_local',
                  'revision': 1,
                  'cifrado': 'AAAA',
                  'llave_version': 1,
                  'eliminado': false,
                },
              ],
            },
          );
          final r = await cola.procesar();
          expect(r.rechazados, 1);
          expect(servidor.peticiones, isEmpty);
          expect(
            (await cola.requierenAtencion()).single.ultimoError,
            isNot(contains('ubicacion_local')),
          );
        },
      );
    },
  );

  group('CA-B-25: una cadena marcada no aparece en nada persistido ni enviado',
      () {
    test(
      'ni en la base local, ni en la cola, ni en el servidor simulado, ni en el '
      'almacén seguro; solo se abre con la llave local',
      () async {
        final servidor = await ServidorHabSimulado.iniciar();
        addTearDown(servidor.cerrar);
        final cliente = await servidor.cliente(persona);
        addTearDown(cliente.dispose);
        final base = BaseLocal.enMemoria();
        addTearDown(base.close);
        final cola = ColaSinConexion(
          base: base,
          enviador: EnviadorSupabase(
            cliente,
            tablas: const {},
            upserts: destinosUpsertDeLaApp,
            borrados: borradosDeLaApp,
          ),
        );
        addTearDown(cola.cerrar);
        final repo = RepositorioBici(base, cola: cola);

        // Lo de la bicicleta (sube) y lo de ubicación (no sube), con marcas.
        final b = ej.bicicleta(nombre: 'Mi bici (ejemplo)');
        await repo.guardarBicicleta(persona, b);
        final s = ej.salida(bicicletaId: b.id);
        await repo.guardarSalida(persona, s);
        await repo.guardarMantenimiento(
          persona,
          ej.mantenimiento(
            bicicletaId: b.id,
            nota: 'Cadena nueva', // sin lugares ni talleres
          ),
        );
        await repo.guardarPerfil(persona, PerfilBici(bicicletaActivaId: b.id));
        await repo.guardarListaMusica(persona, ej.lista());

        await telefono.ubicacion.guardarRuta(
          ruta(
            nombre: 'Ruta ${ej.marcaDeUbicacion}',
            enlace: 'https://mapas.ejemplo.test/?q=19.4326,-99.1332',
            nota: ej.marcaDeUbicacion,
          ),
        );
        await telefono.ubicacion.guardarContacto(
          contacto(nombre: ej.marcaDeContacto),
        );
        await telefono.ubicacion.guardarEnlaces(
          const EnlacesLocales(clima: 'https://clima.ejemplo.test/${ej.marcaDeUbicacion}'),
        );
        await telefono.ubicacion.vincularSalida(s.id, 'r1');

        // La cola sube lo de la bicicleta.
        final r = await cola.procesar();
        expect(r.rechazados, 0);
        expect(servidor.de('hab_bici_salidas', persona), hasLength(1));

        final marcas = [
          ej.marcaDeUbicacion,
          ej.marcaDeContacto,
          '55 5555 0188',
          '19.4326',
          'mapas.ejemplo',
          'Vuelta',
          'ubicacion_local',
        ];
        final lugares = <String, String>{
          'base local': await volcarBase(base),
          'cola': jsonEncode([
            for (final x in await cola.registros()) [x.tipo, x.carga],
          ]),
          'servidor (filas)': jsonEncode(servidor.filas),
          'servidor (peticiones)': jsonEncode([
            for (final p in servidor.peticiones) ['${p.uri}', p.cuerpo],
          ]),
          'almacén seguro': telefono.todoLoPersistido
              .replaceAll('ubicacion_local', ''),
        };
        for (final e in lugares.entries) {
          for (final m in marcas) {
            if (e.key == 'almacén seguro' && m == 'ubicacion_local') continue;
            expect(e.value, isNot(contains(m)), reason: '${e.key} lleva «$m»');
          }
        }
        // En el almacén solo está el TIPO del sobre (nunca llega al servidor).
        expect(telefono.todoLoPersistido, contains('ubicacion_local'));
        // Y la ubicación sí se abre en el equipo.
        final l = await telefono.ubicacion.leer();
        expect(l.contacto!.nombre, ej.marcaDeContacto);
        expect(l.rutas.single.nota, ej.marcaDeUbicacion);
      },
    );

    test('la tabla de la salida local no tiene columna de ruta ni de lugar',
        () async {
      final base = BaseLocal.enMemoria();
      addTearDown(base.close);
      for (final tabla in [
        'bici_perfil',
        'bici_bicicletas',
        'bici_mantenimientos',
        'bici_salidas',
        'musica_listas',
      ]) {
        final columnas = await base
            .customSelect('pragma table_info("$tabla")')
            .get();
        expect(columnas, isNotEmpty, reason: tabla);
        for (final c in columnas) {
          final nombre = c.read<String>('name').toLowerCase();
          for (final raiz in [
            'ruta',
            'lat',
            'lon',
            'traza',
            'contacto',
            'telefono',
            'domicilio',
            'direccion',
          ]) {
            expect(nombre, isNot(contains(raiz)), reason: '$tabla.$nombre');
          }
        }
      }
    });
  });

  group('solo donde hay una llave local de la persona', () {
    test('la tablet pública no muestra ni guarda ubicación', () async {
      final publica = _Equipo(
        equipo: TipoEquipoAvisos.tabletPublica,
        llavesPermitidas: false, // la tablet pública nunca tiene llaves
      );
      final l = await publica.ubicacion.leer();
      expect(l.enEsteEquipo, isFalse);
      expect(l.rutas, isEmpty);
      expect(l.contacto, isNull);
      await expectLater(
        publica.ubicacion.guardarRuta(ruta()),
        throwsA(isA<UbicacionNoDisponible>()),
      );
      await expectLater(
        publica.ubicacion.guardarContacto(contacto()),
        throwsA(isA<UbicacionNoDisponible>()),
      );
      await expectLater(
        publica.ubicacion.vincularSalida('s', 'r'),
        throwsA(isA<UbicacionNoDisponible>()),
      );
      expect(publica.almacen.datos, isEmpty);
    });

    test('la laptop («tus rutas y tu contacto están solo en tu teléfono») '
        'tampoco', () async {
      final laptop = _Equipo(equipo: TipoEquipoAvisos.laptop);
      expect((await laptop.ubicacion.leer()).enEsteEquipo, isFalse);
      await expectLater(
        laptop.ubicacion.guardarRuta(ruta()),
        throwsA(isA<UbicacionNoDisponible>()),
      );
      await expectLater(
        laptop.ubicacion.guardarContacto(contacto()),
        throwsA(isA<UbicacionNoDisponible>()),
      );
      expect(laptop.almacen.datos, isEmpty);
    });

    test('la tablet personal y el teléfono sí (lo dice visibilidadBici)', () {
      expect(equipoAdmiteUbicacion(TipoEquipoAvisos.telefono), isTrue);
      expect(equipoAdmiteUbicacion(TipoEquipoAvisos.tabletPersonal), isTrue);
      expect(equipoAdmiteUbicacion(TipoEquipoAvisos.tabletPublica), isFalse);
      expect(equipoAdmiteUbicacion(TipoEquipoAvisos.laptop), isFalse);
    });

    test('la tablet personal con su propio almacén: cada equipo, el suyo',
        () async {
      final tablet = _Equipo(equipo: TipoEquipoAvisos.tabletPersonal);
      await tablet.ubicacion.guardarRuta(ruta(nombre: 'Solo en la tablet'));
      expect((await tablet.ubicacion.leer()).rutas, hasLength(1));
      // El teléfono (otro almacén) no la conoce: no se copia de un equipo a otro.
      expect((await telefono.ubicacion.leer()).rutas, isEmpty);
    });

    test('tablet personal con la llave cerrada (sin PIN): bloqueada, no vacía '
        'en falso', () async {
      final almacen = AlmacenSeguroEnMemoria();
      final llaves = LlavesHabitos(almacen, protegidaConPin: true);
      final u = UbicacionLocal(
        llaves: llaves,
        sobres: AlmacenDeSobres(almacen),
        modos: ModosLocales(almacen),
        persona: persona,
        equipoLaAdmite: () => true,
      );
      final l = await u.leer();
      expect(l.bloqueada, isTrue);
      expect(l.rutas, isEmpty);
    });

    test('la tablet pública y la laptop: el mapa de equipos del dominio', () {
      for (final e in TipoEquipoAvisos.values) {
        expect(equipoBiciDe(e), isNotNull);
      }
    });
  });

  group('Mis datos: borrar', () {
    BorradoDeMisDatos borradoDe(
      _Equipo e, {
      List<(String, bool)>? llamadas,
    }) => BorradoDeMisDatos(
      sobres: e.sobres,
      llaves: e.llaves,
      modos: e.modos,
      almacen: e.almacen,
      alBorrarBicicleta: llamadas == null
          ? null
          : (p, {required incluirMusica}) async =>
                llamadas.add((p, incluirMusica)),
    );

    test('el alcance bicicleta borra rutas y contacto de este equipo; la '
        'música NO', () async {
      await telefono.ubicacion.guardarRuta(ruta());
      await telefono.ubicacion.guardarContacto(contacto());
      final llamadas = <(String, bool)>[];
      expect(AlcanceDeBorrado.bicicleta.tipos, {TipoSensible.ubicacionLocal});
      expect(AlcanceDeBorrado.bicicleta.valor, 'bicicleta');
      expect(AlcanceDeBorrado.bicicleta.incluyeBicicleta, isTrue);
      expect(AlcanceDeBorrado.bicicleta.incluyeMusica, isFalse);
      await borradoDe(telefono, llamadas: llamadas)
          .borrar(persona, AlcanceDeBorrado.bicicleta);
      expect((await telefono.ubicacion.leer()).rutas, isEmpty);
      expect((await telefono.ubicacion.leer()).contacto, isNull);
      expect(await telefono.sobres.todos(persona), isEmpty);
      expect(llamadas, [(persona, false)]);
    });

    test('«todo» también borra la música y las llaves', () async {
      await telefono.ubicacion.guardarRuta(ruta());
      final llamadas = <(String, bool)>[];
      expect(AlcanceDeBorrado.todo.incluyeBicicleta, isTrue);
      expect(AlcanceDeBorrado.todo.incluyeMusica, isTrue);
      expect(AlcanceDeBorrado.todo.tipos, contains(TipoSensible.ubicacionLocal));
      await borradoDe(telefono, llamadas: llamadas)
          .borrar(persona, AlcanceDeBorrado.todo);
      expect(await telefono.sobres.todos(persona), isEmpty);
      expect(llamadas, [(persona, true)]);
    });

    test('los otros alcances no tocan la ubicación ni llaman a la bicicleta',
        () async {
      await telefono.ubicacion.guardarRuta(ruta());
      final llamadas = <(String, bool)>[];
      final borrado = borradoDe(telefono, llamadas: llamadas);
      await borrado.borrar(persona, AlcanceDeBorrado.sensibles);
      await borrado.borrar(persona, AlcanceDeBorrado.diario);
      await borrado.borrar(persona, AlcanceDeBorrado.entrenamiento);
      expect((await telefono.ubicacion.leer()).rutas, hasLength(1));
      expect(llamadas, isEmpty);
    });

    test('el alcance bicicleta no toca las molestias (salud_local)', () async {
      await telefono.ubicacion.guardarRuta(ruta());
      expect(
        AlcanceDeBorrado.bicicleta.tipos,
        isNot(contains(TipoSensible.saludLocal)),
      );
    });

    test('con cola, el borrado en la nube se encola con el alcance bicicleta',
        () async {
      final base = BaseLocal.enMemoria();
      addTearDown(base.close);
      final cola = ColaSinConexion(base: base, enviador: _Enviador());
      addTearDown(cola.cerrar);
      await BorradoDeMisDatos(
        sobres: telefono.sobres,
        llaves: telefono.llaves,
        modos: telefono.modos,
        almacen: telefono.almacen,
        cola: cola,
      ).borrar(persona, AlcanceDeBorrado.bicicleta);
      final r = (await cola.registros()).single;
      expect(r.tipo, tipoColaBorrado);
      expect(jsonDecode(r.carga), {'p_alcance': 'bicicleta'});
    });

    test('borrarTodo funciona en cualquier equipo (no necesita llave)', () async {
      await telefono.ubicacion.guardarRuta(ruta());
      expect(await telefono.ubicacion.borrarTodo(), greaterThan(0));
      expect((await telefono.ubicacion.leer()).rutas, isEmpty);
    });
  });

  group('el respaldo automático de Android no incluye nada', () {
    String leer(String ruta) {
      final f = [
        File('android/$ruta'),
        File('../app/android/$ruta'),
      ].firstWhere((f) => f.existsSync());
      return f.readAsStringSync();
    }

    test('allowBackup="false" y las reglas excluyen todo (nube y entre equipos)',
        () {
      final manifiesto = leer('app/src/main/AndroidManifest.xml');
      expect(manifiesto, contains('android:allowBackup="false"'));
      expect(manifiesto, contains('android:dataExtractionRules='));
      final reglas = leer('app/src/main/res/xml/reglas_extraccion_datos.xml');
      for (final seccion in ['cloud-backup', 'device-transfer']) {
        final bloque = RegExp(
          '<$seccion>(.*?)</$seccion>',
          dotAll: true,
        ).firstMatch(reglas)!.group(1)!;
        for (final dominio in [
          'root',
          'file',
          'database',
          'sharedpref',
          'external',
        ]) {
          expect(
            bloque,
            contains('<exclude domain="$dominio" path="."/>'),
            reason: '$seccion/$dominio',
          );
        }
        expect(bloque, isNot(contains('<include')));
      }
    });
  });
}
