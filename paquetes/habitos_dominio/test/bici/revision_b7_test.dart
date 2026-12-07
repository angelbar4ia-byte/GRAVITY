// B7 · Revisión de cierre de la bicicleta V1 (docs/revisiones/fase-8-bicicleta.md).
//
// Recálculo INDEPENDIENTE de la especificación: las cifras de este archivo
// salen de un script aparte (Python, `recalculo_bici.py`) que aplica solo las
// fórmulas de 4.1, 4.6, 4.7, 4.8, 4.9 y 4.11 sin leer el código del dominio, y
// se contrastan con él. Más: contenido por RAÍCES, enlaces de ruta que se
// cuelan como «lista de música» (B7-M5) y el aviso de piernas.
//
// Lo que demuestra un defecto lleva la etiqueta `hallazgo`.
import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:test/test.dart';

DateTime d(int y, int m, int dd, [int h = 0, int mi = 0]) =>
    DateTime.utc(y, m, dd, h, mi);

Salida s(
  int dia, {
  int mes = 11,
  int? dur,
  int? km,
  EstadoSalida estado = EstadoSalida.hecha,
  String? bici = 'b1',
  int? esfuerzo,
  int n = 1,
}) => Salida(
  id: 's-$mes-$dia-$n',
  fecha: d(2026, mes, dia),
  n: n,
  bicicletaId: bici,
  duracionMin: dur,
  distanciaM: km,
  estado: estado,
  motivo: estado == EstadoSalida.omitida ? MotivoOmision.clima : null,
  esfuerzo: esfuerzo,
);

void main() {
  final cat = catalogoGimnasio;

  group('B7 · 48 horas con la ruta del sábado 5/dic/2026 8:00 (4.6)', () {
    // Cifras del script: minutos de inicio a inicio.
    final esperado = <String, (DateTime, int, int)>{
      // (inicio de C, intervalo, faltan)
      'jueves 19:15': (DateTime.utc(2026, 12, 3, 19, 15), 2205, 615),
      'viernes 19:15': (DateTime.utc(2026, 12, 4, 19, 15), 765, 2055),
      'viernes 20:00': (DateTime.utc(2026, 12, 4, 20, 0), 720, 2100),
      'miércoles 19:15': (DateTime.utc(2026, 12, 2, 19, 15), 3645, 0),
      'martes 19:15': (DateTime.utc(2026, 12, 1, 19, 15), 5085, 0),
      'jueves 9:00': (DateTime.utc(2026, 12, 3, 9, 0), 2820, 0),
    };
    final ruta = SesionProgramada(TipoDia.bici, d(2026, 12, 5, 8));
    for (final e in esperado.entries) {
      test('C el ${e.key}', () {
        final (inicio, intervalo, faltan) = e.value;
        final r = revisarSemanaConBici(
          sesiones: [SesionProgramada(TipoDia.c, inicio), ruta],
          catalogo: cat,
        );
        if (faltan == 0) {
          expect(r.avisos, isEmpty);
        } else {
          expect(r.avisos, hasLength(1));
          expect(r.avisos.single.intervaloMin, intervalo);
          expect(r.avisos.single.faltanMin, faltan);
          expect(r.avisosBici, hasLength(1));
        }
      });
    }

    test('la versión corta no quita el aviso: la regla mide el inicio', () {
      final r = revisarSemanaConBici(
        sesiones: [
          SesionProgramada(TipoDia.c, d(2026, 12, 3, 19, 15)),
          ruta,
        ],
        catalogo: cat,
      );
      expect(r.avisosBici.single.opciones, contains(OpcionPiernas.moverCAlMartes));
      expect(
        r.avisos.single.propuestas,
        contains(AccionSemana.versionCorta),
        reason: 'el gimnasio la ofrece, pero cerrarla no cambia el intervalo',
      );
    });

    test('con C el martes ya no se ofrece «mover C al martes»', () {
      final r = revisarSemanaConBici(
        sesiones: [
          SesionProgramada(TipoDia.c, d(2026, 12, 1, 19, 15)),
          ruta,
        ],
        catalogo: cat,
      );
      expect(r.avisosBici, isEmpty);
    });

    test('carga_piernas: ligera nunca avisa; por_esfuerzo según las últimas 3', () {
      final c = SesionProgramada(TipoDia.c, d(2026, 12, 3, 19, 15));
      expect(
        revisarSemanaConBici(
          sesiones: [c, ruta],
          catalogo: cat,
          carga: CargaPiernas.ligera,
        ).avisos,
        isEmpty,
      );
      final suaves = [
        s(14, esfuerzo: 2),
        s(21, esfuerzo: 2),
        s(28, esfuerzo: 1),
      ];
      expect(
        revisarSemanaConBici(
          sesiones: [c, ruta],
          catalogo: cat,
          carga: CargaPiernas.porEsfuerzo,
          salidas: suaves,
        ).avisos,
        isEmpty,
      );
      expect(
        revisarSemanaConBici(
          sesiones: [c, ruta],
          catalogo: cat,
          carga: CargaPiernas.porEsfuerzo,
          salidas: [...suaves, s(5, mes: 12, esfuerzo: 4)],
        ).avisos,
        hasLength(1),
      );
      // Un esfuerzo 3 exacto sí cuenta (umbral «3 o más»).
      expect(
        biciCuentaComoPiernas(
          carga: CargaPiernas.porEsfuerzo,
          salidas: [s(28, esfuerzo: 3)],
        ),
        isTrue,
      );
      // Un esfuerzo viejo (la cuarta salida) ya no cuenta.
      expect(
        biciCuentaComoPiernas(
          carga: CargaPiernas.porEsfuerzo,
          salidas: [s(28, esfuerzo: 1), s(21, esfuerzo: 1), s(14, esfuerzo: 2), s(7, esfuerzo: 5)],
        ),
        isFalse,
      );
    });

    test('A lunes y B miércoles a 19:15: 48 h exactas, cumple (2880 min)', () {
      expect(
        revisarSemana(
          [
            SesionProgramada(TipoDia.a, d(2026, 11, 30, 19, 15)),
            SesionProgramada(TipoDia.b, d(2026, 12, 2, 19, 15)),
          ],
          cat,
        ),
        isEmpty,
      );
    });
  });

  group('B7 · encaje con la revisión de las 14:30 (4.7)', () {
    EncajeRevision e(int durMin, {int margen = 90, int rev = 870}) =>
        encajeConRevision(
          inicioMin: 480,
          duracionMin: durMin,
          revisionMin: rev,
          reglas: ReglasBicicleta(margenRevisionMin: margen),
        );

    test('4 h: regreso 12:00, listo 13:30, cabe y sobran 60', () {
      final x = e(240);
      expect((x.regresoMin, x.listoMin, x.cabe, x.sobranMin), (720, 810, true, 60));
    });
    test('5 h: regreso 13:00, listo 14:30, cabe justo (0 de sobra)', () {
      final x = e(300);
      expect((x.regresoMin, x.listoMin, x.cabe, x.sobranMin), (780, 870, true, 0));
      expect(x.propuestas, isEmpty);
    });
    test('5 h 30 min: regreso 13:30, listo 15:00, no cabe y faltan 30', () {
      final x = e(330);
      expect((x.regresoMin, x.listoMin, x.cabe, x.faltanMin), (810, 900, false, 30));
      expect(x.propuestas, [
        PropuestaRevision.acortarSalida,
        PropuestaRevision.revisionMasTarde,
        PropuestaRevision.revisionElDomingo,
      ]);
      expect(x.duracionMaximaQueCabeMin, 300);
      expect(x.revisionMasTardeMin, 900);
      expect(x.mueveLaRevision, isFalse);
    });
    test('cambiar el margen o la hora de la revisión cambia el resultado', () {
      expect(e(300, margen: 91).cabe, isFalse);
      expect(e(300, margen: 0).cabe, isTrue);
      expect(e(300, rev: 15 * 60).sobranMin, 30);
    });
    test('ofrecer pasar la revisión: solo con la salida en curso y después de las 13:15', () {
      bool o(int ahora, bool curso) => ofrecerPasarRevision(
        ahoraMin: ahora,
        revisionMin: 870,
        salidaEnCurso: curso,
      );
      expect(o(13 * 60 + 15, true), isFalse, reason: 'a las 13:15 en punto aún no');
      expect(o(13 * 60 + 16, true), isTrue);
      expect(o(14 * 60, false), isFalse);
    });
  });

  group('B7 · odómetro derivado (4.8, RB4)', () {
    final bici = Bicicleta(id: 'b1', nombre: 'Mi bici (ejemplo)', odometroInicialM: 350000);
    test('350 + 62 + 58 = 470 km; omitidas, sin bici y sin distancia no suman', () {
      final r = odometroM(
        bici: bici,
        salidas: [
          s(14, km: 62000),
          s(21, km: 58000),
          s(28, km: 99000, estado: EstadoSalida.omitida),
          s(5, mes: 12, km: 77000, bici: null),
          s(6, mes: 12, km: null),
          s(7, mes: 12, km: 40000, bici: 'otra-bici'),
        ],
      );
      expect(r, 470000);
    });
    test('una lectura de 480 km el 12/dic y una salida de 60 km después = 540 km', () {
      final lectura = RegistroMantenimiento(
        id: 'm1',
        bicicletaId: 'b1',
        tarea: TareaMantenimiento.lecturaOdometro,
        fecha: d(2026, 12, 12),
        odometroM: 480000,
      );
      final salidas = [
        s(5, mes: 12, km: 62000), // anterior: ya está en la lectura
        s(12, mes: 12, km: 11000), // el mismo día: ya está en la lectura
        s(19, mes: 12, km: 60000),
      ];
      expect(odometroM(bici: bici, mantenimientos: [lectura], salidas: salidas), 540000);
      // «Hasta el 15/dic» (odómetro de ese día): la salida del 19 aún no suma.
      expect(
        odometroM(bici: bici, mantenimientos: [lectura], salidas: salidas, hasta: d(2026, 12, 15)),
        480000,
      );
      // Una lectura de otra bici no mueve esta.
      final ajena = RegistroMantenimiento(
        id: 'm2',
        bicicletaId: 'otra',
        tarea: TareaMantenimiento.lecturaOdometro,
        fecha: d(2026, 12, 13),
        odometroM: 1,
      );
      expect(
        odometroM(bici: bici, mantenimientos: [lectura, ajena], salidas: salidas),
        540000,
      );
    });
    test('dos bicis llevan cada una el suyo', () {
      final b2 = Bicicleta(id: 'b2', nombre: 'Otra', odometroInicialM: 1000);
      final sal = [s(14, km: 10000, bici: 'b1'), s(21, km: 5000, bici: 'b2')];
      expect(odometroM(bici: bici, salidas: sal), 360000);
      expect(odometroM(bici: b2, salidas: sal), 6000);
    });
  });

  group('B7 · mantenimiento (4.8, CA-B-06)', () {
    final bici = Bicicleta(id: 'b1', nombre: 'Mi bici', odometroInicialM: 350000);
    EstadoTarea estadoDe(
      TareaMantenimiento t, {
      required int haceDias,
      required int km,
    }) {
      final hoy = d(2026, 12, 20);
      final hecha = RegistroMantenimiento(
        id: 'm-${t.id}',
        bicicletaId: 'b1',
        tarea: t,
        fecha: hoy.subtract(Duration(days: haceDias)),
        odometroM: 350000,
      );
      final e = estadoMantenimiento(
        bici: bici,
        mantenimientos: [hecha],
        // Un solo tramo registrado el mismo día de hoy para sumar [km] km.
        salidas: [s(20, mes: 12, km: km * 1000)],
        hoy: hoy,
      );
      return e.firstWhere((x) => x.tarea == t).estado;
    }

    // (tarea, km, semanas) del script: «toca» con el intervalo exacto.
    for (final (t, km, sem) in [
      (TareaMantenimiento.lubricarCadena, 150, 4),
      (TareaMantenimiento.limpiarTransmision, 400, 12),
      (TareaMantenimiento.revisarFrenosLlantas, 300, 8),
      (TareaMantenimiento.revisionGeneral, 2000, 26),
    ]) {
      test('${t.id}: cada $km km o $sem semanas, justo en el límite', () {
        expect(estadoDe(t, haceDias: 1, km: km - 1), EstadoTarea.alDia);
        expect(estadoDe(t, haceDias: 1, km: km), EstadoTarea.toca);
        expect(estadoDe(t, haceDias: sem * 7 - 1, km: 0), EstadoTarea.alDia);
        expect(estadoDe(t, haceDias: sem * 7, km: 0), EstadoTarea.toca);
      });
    }
    test('sin registro de la tarea: «sin registro», nunca vencida ni toca', () {
      final e = estadoMantenimiento(
        bici: bici,
        mantenimientos: const [],
        hoy: d(2026, 12, 20),
      );
      expect(e.map((x) => x.estado).toSet(), {EstadoTarea.sinRegistro});
      expect(e.any((x) => x.bloquea), isFalse);
    });
    test('un intervalo vacío desactiva la tarea; uno de 0 se rechaza', () {
      final sinCadena = Bicicleta(
        id: 'b1',
        nombre: 'Mi bici',
        intervalos: const {TareaMantenimiento.lubricarCadena: IntervaloMantenimiento()},
      );
      expect(
        estadoMantenimiento(bici: sinCadena, mantenimientos: const [], hoy: d(2026, 12, 20))
            .firstWhere((x) => x.tarea == TareaMantenimiento.lubricarCadena)
            .estado,
        EstadoTarea.desactivada,
      );
      expect(const IntervaloMantenimiento(km: 0).validar(), isNotEmpty);
      expect(const IntervaloMantenimiento(semanas: -1).validar(), isNotEmpty);
    });
  });

  group('B7 · duración prevista y progresión (4.1, 4.9)', () {
    for (final (dur, esperada) in [
      ([235, 250, 260, 245], 255), // 247.5 → mitad hacia arriba
      ([240, 240, 240, 240], 240),
      ([200, 210, 230, 240], 225),
      ([150, 150, 150, 151], 150),
    ]) {
      test('promedio de $dur → $esperada', () {
        final r = duracionPrevistaMin(
          salidas: [
            for (var i = 0; i < 4; i++) s(7 + 7 * i, dur: dur[i]),
          ],
        );
        expect(r, esperada);
      });
    }
    test('menos de cuatro salidas: la duración del perfil (240)', () {
      expect(duracionPrevistaMin(salidas: [s(14, dur: 100), s(21, dur: 100)]), 240);
    });
    test('la duración de la ruta elegida gana a todo', () {
      expect(
        duracionPrevistaMin(
          rutaDuracionMin: 90,
          salidas: [for (var i = 0; i < 4; i++) s(7 + 7 * i, dur: 300)],
        ),
        90,
      );
    });

    // Promedio de las cuatro anteriores = 240 min.
    final previas = [for (var i = 0; i < 4; i++) s(7 + 7 * i, dur: 240)];
    for (final (actual, nota) in [
      (288, false), // exactamente +20 %: no pasa (estricto)
      (289, true),
      (276, false), // +15 %
      (300, true), // +25 %
      (241, false),
    ]) {
      test('salida de $actual min contra 240: nota = $nota (estricto)', () {
        final p = evaluarProgresion(
          actual: s(5, mes: 12, dur: actual),
          historial: previas,
        );
        expect(p.mostrarNota, nota);
        expect(p.bloquea, isFalse);
      });
    }
    test('menos de cuatro con dato: sin nota; en foco: sin nota; una de 0 min no divide', () {
      expect(
        evaluarProgresion(actual: s(5, mes: 12, dur: 600), historial: previas.take(3).toList()).mostrarNota,
        isFalse,
      );
      expect(
        evaluarProgresion(actual: s(5, mes: 12, dur: 600), historial: previas, modoFoco: true).mostrarNota,
        isFalse,
      );
      expect(
        evaluarProgresion(
          actual: s(5, mes: 12, dur: 600),
          historial: [...previas.take(3), s(28, dur: 0)],
        ).mostrarNota,
        isFalse,
      );
    });
    test('el cambio % sale entero y mitad hacia arriba: 300 contra 240 es +25', () {
      final p = evaluarProgresion(actual: s(5, mes: 12, dur: 300), historial: previas);
      expect((p.promedioDuracionMin, p.cambioDuracionPct), (240, 25));
    });
  });

  group('B7 · meta mensual (4.11, CA-B-11)', () {
    test('cuenta hechas y parciales del mes, no las omitidas ni otros meses', () {
      final r = avanceMensual(
        salidas: [
          s(7),
          s(14),
          s(21, estado: EstadoSalida.parcial),
          s(28, estado: EstadoSalida.omitida),
          s(5, mes: 12),
          s(30, mes: 10),
        ],
        mes: d(2026, 11, 15),
      );
      expect((r.salidas, r.meta, r.cumplida, r.faltan), (3, 3, true, 0));
      expect(r.hayRachaSemanal, isFalse);
      expect(
        avanceMensual(salidas: [s(7)], mes: d(2026, 11, 1)).faltan,
        2,
      );
    });
    test('el mensaje al omitir nunca habla de ruptura', () {
      for (final m in MotivoOmision.values) {
        final t = mensajeAlOmitir(m).toLowerCase();
        for (final p in ['racha', 'rota', 'fallaste', 'perdiste']) {
          expect(t, isNot(contains(p)));
        }
      }
    });
  });

  group('B7 · bloques de agenda (4.1, CA-B-02)', () {
    test('sin otros bloques: sábado 8:00 con 240 min y aviso a los 45; preparación 19:30', () {
      final p = planearBloquesBici(dormirMin: 22 * 60);
      expect((p.salida.diaSemana, p.salida.inicioMin, p.salida.duracionMin, p.salida.recordarMin),
          (DateTime.saturday, 480, 240, 45));
      expect((p.preparacion.diaSemana, p.preparacion.inicioMin, p.preparacion.duracionMin),
          (DateTime.friday, 19 * 60 + 30, 15));
    });
    test('con C el viernes 19:15 a 20:00: la preparación pasa a las 20:00 y avisa', () {
      final p = planearBloquesBici(
        dormirMin: 22 * 60,
        ocupadosViernes: const [Intervalo(19 * 60 + 15, 20 * 60)],
      );
      expect(p.preparacion.inicioMin, 20 * 60);
      expect(p.avisos, contains(AvisoBloqueBici.preparacionChoca));
      expect(p.impideGuardar, isFalse);
    });
    test('sin hueco antes de dormir−60: el sábado 7:15 y avisa', () {
      final p = planearBloquesBici(
        dormirMin: 22 * 60,
        ocupadosViernes: const [Intervalo(19 * 60, 21 * 60 + 5)],
      );
      expect((p.preparacion.diaSemana, p.preparacion.inicioMin), (DateTime.saturday, 435));
      expect(p.avisos, contains(AvisoBloqueBici.sinHuecoViernes));
    });
    test('un hueco de 14 min no se ofrece; uno de 15 sí', () {
      expect(
        planearBloquesBici(
          dormirMin: 22 * 60,
          ocupadosViernes: const [Intervalo(19 * 60 + 30, 20 * 60 + 46), Intervalo(21 * 60, 22 * 60)],
        ).preparacion.diaSemana,
        DateTime.saturday,
        reason: 'entre 20:46 y 21:00 hay 14 min',
      );
      expect(
        planearBloquesBici(
          dormirMin: 22 * 60,
          ocupadosViernes: const [Intervalo(19 * 60 + 30, 20 * 60 + 45)],
        ).preparacion.inicioMin,
        20 * 60 + 45,
      );
    });
    test('con la hora de dormir pasada la medianoche (0:30) el límite no se rompe', () {
      // 0:30 = 30 min → 24:30 = 1470; dormir−60 = 23:30: sí hay hueco el viernes.
      final p = planearBloquesBici(dormirMin: dormirNormalizadoMin(30));
      expect(p.preparacion.diaSemana, DateTime.friday);
    });
  });

  group('B7 · enlaces de música (B7-M5)', () {
    ListaMusica con(String enlace) => ListaMusica(
      id: 'l1',
      nombre: 'Lista',
      actividad: ActividadMusica.bicicleta,
      app: AppMusica.otra,
      enlace: enlace,
    );

    test('control: la lista normal y el par «lat,lon» sí se detectan', () {
      expect(con('https://open.spotify.com/playlist/37i9dQZF1DX0XUsuxWHRQd').validar(), isEmpty);
      expect(
        con('https://www.google.com/maps/place/Casa/@19.4326,-99.1332,17z').validar(),
        isNotEmpty,
      );
    });

    // Enlaces que SON una ruta o un lugar y hoy pasan como «lista de música»
    // (suben a Supabase en claro). Cada uno es un formato real de mapas.
    final rutasQueSeCuelan = <String, String>{
      'Google Maps (data=!3d!4d)':
          'https://www.google.com/maps/place/Parque/data=!3m1!4b1!4m6!3d19.4326!4d-99.1332',
      'OpenStreetMap (#map=z/lat/lon)':
          'https://www.openstreetmap.org/#map=16/19.4326/-99.1332',
      'parámetros lat y lon': 'https://mapas.ejemplo.test/ver?lat=19.4326&lon=-99.1332',
      'Strava (ruta)': 'https://www.strava.com/routes/3456789012',
      'Komoot (tour)': 'https://www.komoot.com/tour/1234567890',
      'Wikiloc': 'https://www.wikiloc.com/cycling-trails/vuelta-123456',
      'RideWithGPS': 'https://ridewithgps.com/routes/12345678',
      'Garmin Connect': 'https://connect.garmin.com/modern/course/123456',
      'Google Maps (enlace corto)': 'https://maps.app.goo.gl/AbCdEf12345',
      'archivo GPX': 'https://ejemplo.test/mi-ruta.gpx',
    };
    for (final e in rutasQueSeCuelan.entries) {
      test('B7-M5 · ${e.key} se rechaza como lista de música', () {
        expect(
          con(e.value).validar(),
          isNotEmpty,
          reason: 'D-B: un enlace de ruta no sale del equipo; hoy sube a hab_musica_listas',
        );
      }, tags: 'hallazgo');
    }
  });

  group('B7 · contenido por raíces (CA-B-01)', () {
    // Raíces de palabras clínicas, de tratamiento, de garantía y de cifras de
    // líquidos o comida. Se buscan DENTRO de las palabras (no solo palabras
    // enteras), así que «lesionarte» o «tratamientos» también saltan.
    final raices = RegExp(
      r'lesion|diagnos|tratam|terap|medicament|medicina|medicac|dosis|inflam|tendin|fractur|esguinc|'
      r'garantiz|promet|asegur|infart|desmay|mareo|deshidrat|insolac|hipotermi|'
      r'litro|mililit|gramo|kcal|calori|proteina|carbohidrat|suplement|'
      r'sin riesgo|totalmente seguro|100 ?%',
      caseSensitive: false,
    );
    String sinAcentos(String t) => t
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ñ', 'n');

    test('ningún texto del módulo contiene una raíz clínica o de garantía', () {
      final malos = [
        for (final t in textosDeBici())
          if (raices.hasMatch(sinAcentos(t))) '"$t" → ${raices.firstMatch(sinAcentos(t))!.group(0)}',
      ];
      expect(malos, isEmpty);
    });
    test('ningún texto tiene signos de exclamación ni lenguaje de culpa', () {
      for (final t in textosDeBici()) {
        expect(t, isNot(contains('!')));
        expect(sinAcentos(t), isNot(matches(RegExp(r'fallaste|fracas|perdiste|culpa|castigo|verguenza'))));
      }
    });
    test('el 911 es un valor editable marcado para confirmar y ningún texto lo fija', () {
      expect(const ReglasBicicleta().numeroEmergencias, '911');
      for (final t in MensajesBici.todos) {
        expect(t, isNot(contains('911')), reason: 'el número va en Ajustes, no en el texto');
      }
    });
    test('todo el catálogo de seguridad y de mantenimiento sigue en borrador', () {
      expect(contenidoBiciEnRevision(), isTrue);
      for (final t in catalogoMantenimiento) {
        expect(t.revision, RevisionContenido.borrador);
        expect(t.origen, 'Propuesta sin fuente');
      }
      for (final p in catalogoPreparacion) {
        expect(p.revision, RevisionContenido.borrador, reason: p.id);
      }
    });
    test('lista de preparación: ninguna cifra de agua ni de comida', () {
      for (final p in catalogoPreparacion) {
        expect(RegExp(r'\d').hasMatch(p.texto), isFalse, reason: p.texto);
      }
    });
  });
}
