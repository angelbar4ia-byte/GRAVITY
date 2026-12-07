// B7 · Revisión de cierre de la bicicleta V1: PRIVACIDAD de punta a punta
// (D3, D6, D13, D21 y decisión D-B; CA-B-18, CA-B-25, CA-B-27).
//
// 1) Una sola cadena marcada por dato sensible (nombre de la ruta, su enlace con
//    coordenadas, su nota, el contacto y su teléfono, los enlaces de mapa y de
//    clima, la plantilla del mensaje) entra por el servicio REAL de la bici y se
//    busca en TODO lo persistido (base local, cola, almacén seguro) y TODO lo
//    enviado (servidor simulado: filas, rutas y cuerpos), en los avisos y en los
//    registros (`debugPrint`). Lo único que sale son los enlaces `tel:` y `sms:`
//    que se abren con un toque de la persona (y NO el enlace de la ruta).
// 2) «Borrar mis datos» (bicicleta y todo) con la cola y el almacén reales.
// 3) FLAG_SECURE y modo privado en TODA pantalla que enseña ubicación (B7-M4).
//
// Las que demuestran un defecto llevan la etiqueta `hallazgo`.
import 'dart:convert';
import 'dart:io' show HttpOverrides;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/app/pantalla_segura.dart' show esPantallaSensible;
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/nucleo/avisos/aviso.dart' show PreferenciasAvisos;
import 'package:gravity/nucleo/avisos/recordatorios_habitos.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/enlaces_externos.dart';
import 'package:gravity/nucleo/bici/recordatorios_bici.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';
import '../nucleo/bici/servidor_hab_simulado.dart';

const marcaRuta = 'ZZ-B7-RUTA-5521';
const marcaNota = 'ZZ-B7-NOTA-5521';
const marcaEnlace = 'ZZ-B7-ENLACE-5521';
const marcaContacto = 'ZZ-B7-CONTACTO-5521';
const marcaMensaje = 'ZZ-B7-MENSAJE-5521';
const marcaMapa = 'ZZ-B7-MAPA-5521';
const marcaClima = 'ZZ-B7-CLIMA-5521';
const telefono = '+52 55 5555 0177';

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
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('B7 · una cadena marcada por TODO lo persistido y enviado', () {
    test('ruta, enlace, nota, contacto, mensaje y enlaces de mapa y clima', () async {
      HttpOverrides.global = null; // el servidor simulado es de verdad (loopback)
      final servidor = await ServidorHabSimulado.iniciar();
      addTearDown(servidor.cerrar);
      final cliente = await servidor.cliente(persona);
      addTearDown(cliente.dispose);

      final registrosLog = <String>[];
      final anterior = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => registrosLog.add('$m');
      addTearDown(() => debugPrint = anterior);

      // La base y la cola del mundo se cambian por las reales con el servidor
      // simulado (la agenda y los registros de Hábitos van sin señal para que
      // el registro del día y el objetivo también pasen por la cola).
      final m = MundoBici(
        ahora: sabado28,
        registrosPropios: RegistrosSinSenal(),
      );
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      final cola = ColaSinConexion(
        base: m.base,
        enviador: EnviadorSupabase(
          cliente,
          tablas: const {'habitos.objetivo': 'hab_objetivos'},
          upserts: destinosUpsertDeLaApp,
          borrados: borradosDeLaApp,
        ),
        reloj: () => m.ahoraActual,
      );
      addTearDown(cola.cerrar);

      await m.ubicacion.guardarRuta(
        const RutaLocal(
          id: 'r1',
          nombre: marcaRuta,
          superficie: 'mixta',
          distanciaM: 62000,
          tiempoEstMin: 230,
          enlace: 'https://mapas.ejemplo.test/$marcaEnlace?q=19.43261,-99.13321',
          nota: marcaNota,
          tramos: [TramoRuta(superficie: 'calle', metros: 12000)],
        ),
      );
      await m.ubicacion.guardarContacto(
        const ContactoLocal(
          nombre: marcaContacto,
          telefono: telefono,
          mensaje: marcaMensaje,
        ),
      );
      await m.ubicacion.guardarEnlaces(
        const EnlacesLocales(
          mapa: 'https://mapas.ejemplo.test/$marcaMapa',
          clima: 'https://clima.ejemplo.test/$marcaClima',
        ),
      );
      final s = m.servicio;
      await s.elegirRuta(DateTime(2026, 11, 28), 'r1');
      final plan = await s.planDe();
      expect(plan.duracionMin, 230, reason: 'control: la ruta fija la duración');
      await s.guardarClima(DateTime(2026, 11, 28), ClimaSalida.despejado);
      await s.pasarRevisionAMasTarde(plan);
      await s.guardarSalida(
        SalidaCaptura(
          fecha: DateTime(2026, 11, 28),
          inicioMin: 480,
          duracionMin: 230,
          distanciaM: 62400,
          rutaId: 'r1',
          superficie: SuperficieSalida.mixta,
          esfuerzo: 3,
        ),
      );
      await s.omitirSalida(MotivoOmision.seguridad, fecha: DateTime(2026, 12, 5));

      // Lo único que se abre afuera: llamar o escribir, con un toque.
      final abridor = AbridorEspia();
      final contacto = ContactoDeEmergencia(EnlacesExternos(abridor));
      final l = await m.ubicacion.leer();
      expect(l.contacto, isNotNull, reason: 'control: lo guardado se lee en el equipo');
      await contacto.llamar(l.contacto!);
      await contacto.avisarMiHoraDeRegreso(l.contacto!, salidaMin: 480, regresoMin: 720);

      // Los avisos de la semana (títulos del catálogo; sin cuerpo).
      final avisos = recordatoriosDeBici(
        desde: DateTime(2026, 11, 25),
        dias: 14,
      );
      expect(avisos, hasLength(4));
      final notificaciones = [
        for (final a in avisos)
          notificacionDeRecordatorio(a, const PreferenciasAvisos()),
      ];

      final r = await cola.procesar();
      final atencion = await cola.requierenAtencion();
      expect(
        [for (final x in atencion) '${x.tipo}: ${x.ultimoError}'],
        isEmpty,
        reason: 'control: todo lo encolado subió (${r.rechazados} rechazados)',
      );
      expect(servidor.de('hab_bici_salidas', persona), hasLength(2));

      final lugares = <String, String>{
        'base local': await volcarBase(m.base),
        'cola': jsonEncode([
          for (final x in await cola.registros()) [x.tipo, x.carga],
        ]),
        'servidor (filas)': jsonEncode(servidor.filas),
        'servidor (peticiones)': jsonEncode([
          for (final p in servidor.peticiones) ['${p.uri}', p.cuerpo],
        ]),
        'almacén seguro (claves y valores)':
            jsonEncode(m.almacen.datos) + m.almacen.datos.keys.join(' '),
        'avisos': jsonEncode([
          for (final n in notificaciones)
            [n.titulo, n.cuerpo, n.carga, n.canal.name],
        ]),
        'registros (debugPrint)': registrosLog.join('\n'),
      };
      final marcas = [
        marcaRuta,
        marcaNota,
        marcaEnlace,
        marcaContacto,
        marcaMensaje,
        marcaMapa,
        marcaClima,
        '55 5555 0177',
        '5555 0177',
        '555550177',
        '19.43261',
        '-99.13321',
        'mapas.ejemplo',
        'clima.ejemplo',
        'ubicacion_local',
        '"r1"',
      ];
      for (final e in lugares.entries) {
        for (final marca in marcas) {
          // En el almacén seguro solo está el TIPO del sobre, que no es un dato.
          if (e.key.startsWith('almacén') && marca == 'ubicacion_local') continue;
          expect(e.value, isNot(contains(marca)), reason: '${e.key} lleva «$marca»');
        }
      }
      expect(
        m.almacen.datos.keys.where((k) => k.contains('ruta')),
        isEmpty,
        reason: 'ninguna clave del almacén habla de rutas',
      );

      // Y lo que sí se abre afuera es solo tel: y sms:, nunca el enlace de la ruta.
      expect(abridor.abiertos.map((u) => u.scheme), ['tel', 'sms']);
      expect(
        abridor.abiertos.any((u) => '$u'.contains(marcaEnlace)),
        isFalse,
      );
    });

    test('«Borrar mis datos» (bicicleta y todo) con la cola y el almacén reales', () async {
      final m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      final s = m.servicio;
      await s.guardarLista(
        nombre: 'Lista',
        enlace: 'https://musica.ejemplo.test/abc123',
      );
      await m.ubicacion.guardarRuta(const RutaLocal(id: 'r1', nombre: marcaRuta));
      await m.ubicacion.guardarContacto(
        const ContactoLocal(nombre: marcaContacto, telefono: telefono),
      );
      await s.guardarSalida(
        SalidaCaptura(fecha: DateTime(2026, 11, 28), inicioMin: 480, duracionMin: 200),
      );
      await s.empezarCronometro();

      BorradoDeMisDatos borrado() => BorradoDeMisDatos(
        sobres: m.ubicacion.sobres,
        llaves: m.ubicacion.llaves,
        modos: m.ubicacion.modos,
        almacen: m.almacen,
        cola: m.cola,
        alBorrarBicicleta: (p, {required incluirMusica}) =>
            m.repo.borrarSegunAlcance(p, incluirMusica: incluirMusica),
      );

      await borrado().borrar(persona, AlcanceDeBorrado.bicicleta);
      expect((await m.ubicacion.leer()).rutas, isEmpty);
      expect((await m.ubicacion.leer()).contacto, isNull);
      expect(await m.repo.salidas(persona), isEmpty);
      expect(await m.repo.bicicletas(persona), isEmpty);
      expect(await m.repo.perfil(persona), isNull);
      expect(await m.repo.listasMusica(persona), hasLength(1), reason: 'la música se queda');
      final pend = [for (final x in await m.cola.registros()) x.tipo];
      expect(pend.where((t) => t.startsWith('habitos.bici_')), isEmpty,
          reason: 'lo pendiente de la bici se borra con ella');
      expect(pend.where((t) => t == 'habitos.musica_lista'), isNotEmpty);
      expect(pend, contains('habitos.borrar'));

      await borrado().borrar(persona, AlcanceDeBorrado.todo);
      expect(await m.repo.listasMusica(persona), isEmpty, reason: '«todo» sí borra la música');
    });

    test(
      'B7-B1 · «Borrar mis datos» deja el cronómetro, las marcas y el número de '
      'emergencias de la bici en la copia local',
      () async {
        final m = MundoBici(ahora: sabado28);
        addTearDown(m.cerrar);
        await m.listaParaSalir();
        final s = m.servicio;
        await s.empezarCronometro();
        await s.guardarNumeroEmergencias('112');
        await s.guardarClima(DateTime(2026, 11, 28), ClimaSalida.calor);
        expect(jsonEncode(m.almacen.datos), contains('bici_crono'));
        await BorradoDeMisDatos(
          sobres: m.ubicacion.sobres,
          llaves: m.ubicacion.llaves,
          modos: m.ubicacion.modos,
          almacen: m.almacen,
          cola: m.cola,
          alBorrarBicicleta: (p, {required incluirMusica}) =>
              m.repo.borrarSegunAlcance(p, incluirMusica: incluirMusica),
        ).borrar(persona, AlcanceDeBorrado.todo);
        final resto = jsonEncode(m.almacen.datos);
        for (final clave in ['bici_crono', 'bici_emergencias', 'bici_clima']) {
          expect(resto, isNot(contains(clave)), reason: 'quedó «$clave» tras borrar todo');
        }
      },
      tags: 'hallazgo',
    );
  });

  group('B7-M4 · toda pantalla que enseña ubicación va con FLAG_SECURE', () {
    testWidgets('Planear (B2) enseña el nombre de la ruta pero no es una pantalla segura',
        (t) async {
      final m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      await m.ubicacion.guardarRuta(const RutaLocal(id: 'r1', nombre: marcaRuta));
      await m.servicio.elegirRuta(DateTime(2026, 11, 28), 'r1');
      await montarBici(t, m, DestinoBici.planear, tamano: const Size(400, 1600));
      expect(
        find.textContaining(marcaRuta),
        findsWidgets,
        reason: 'control: Planear muestra el nombre de la ruta elegida',
      );
      expect(
        esPantallaSensible(DestinoBici.planear.ruta, Rol.dueno),
        isTrue,
        reason: 'FLAG_SECURE solo cubre bicicleta/rutas y bicicleta/seguridad',
      );
    }, tags: 'hallazgo');

    testWidgets('Ajustes (B9) enseña los enlaces de mapa y de clima y no es segura',
        (t) async {
      final m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      await m.ubicacion.guardarEnlaces(
        const EnlacesLocales(
          mapa: 'https://mapas.ejemplo.test/$marcaMapa',
          clima: 'https://clima.ejemplo.test/$marcaClima',
        ),
      );
      await montarBici(t, m, DestinoBici.ajustes, tamano: const Size(400, 4200));
      expect(
        find.textContaining(marcaMapa),
        findsWidgets,
        reason: 'control: Ajustes muestra el enlace de mapa guardado',
      );
      expect(
        esPantallaSensible(DestinoBici.ajustes.ruta, Rol.dueno),
        isTrue,
        reason: 'un enlace de mapa puede llevar coordenadas',
      );
    }, tags: 'hallazgo');

    test('control: Rutas (B6) y Seguridad (B8) sí son seguras y la cuenta maestra no las abre', () {
      for (final d in [DestinoBici.rutas, DestinoBici.seguridad]) {
        expect(esPantallaSensible(d.ruta, Rol.dueno), isTrue, reason: d.name);
        expect(esPantallaSensible(d.ruta, Rol.familiar), isTrue, reason: d.name);
        // Quien no abre Hábitos no la ve, así que no hay nada que proteger.
        expect(esPantallaSensible(d.ruta, Rol.cuidador), isFalse, reason: d.name);
        expect(esPantallaSensible(d.ruta, Rol.casa), isFalse, reason: d.name);
      }
    });
  });
}
