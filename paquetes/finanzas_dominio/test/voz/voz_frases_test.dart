// Frases F1 a F24 de 4.5 y pruebas 7 a 17 de la sección 9 (segmentación,
// ticket, resolución y ambigüedad). Hoy = vie 11/dic/2026; hogar inventado en
// hogar_voz.dart. Frases inventadas.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

ResultadoInterpretacion interpretar(String frase, {ContextoDeVoz? ctx}) =>
    InterpreteDeVoz(ctx ?? contextoDeAna()).interpretar(frase);

List<TipoPreguntaVoz> tiposDePreguntas(ResultadoInterpretacion r) => [
  for (final p in r.preguntas) p.tipo,
];

void main() {
  group('F1 a F24 (prueba 7)', () {
    test('F1 gasté 150 pesos en gasolina con la Nu', () {
      final r = interpretar('gasté 150 pesos en gasolina con la Nu');
      expect(r.borradores.length, 1);
      final b = r.borradores.single;
      expect(b.tipo, TipoBorrador.gasto);
      expect(b.monto.valor, 15000);
      expect(b.monto.confianza, Confianza.segura);
      expect(b.categoria.valor, 'c-combustible');
      expect(b.cuenta.valor, nu);
      expect(b.cuenta.confianza, Confianza.segura);
      expect(b.libro.valor, libroAna);
      expect(b.fecha.valor, hoy);
      expect(b.realizadoPor.valor, 'ana');
      expect(r.preguntas, isEmpty);
    });

    test('F2 cien de gasolina y ochenta de tortillas', () {
      final r = interpretar('cien de gasolina y ochenta de tortillas');
      expect([for (final b in r.borradores) b.monto.valor], [10000, 8000]);
      expect(
        [for (final b in r.borradores) b.categoria.valor],
        ['c-combustible', 'c-panaderia'],
      );
      for (final b in r.borradores) {
        expect(b.cuenta.valor, efectivo);
        expect(b.cuenta.confianza, Confianza.probable);
        expect(b.cuenta.esAmbar, isTrue);
      }
      expect(r.preguntas, isEmpty, reason: 'lo probable no interrumpe');
    });

    test('F3 leche cuarenta y cinco y pan ochenta en efectivo', () {
      final r = interpretar('leche cuarenta y cinco y pan ochenta en efectivo');
      expect([for (final b in r.borradores) b.monto.valor], [4500, 8000]);
      expect(
        [for (final b in r.borradores) b.categoria.valor],
        ['c-lacteos', 'c-panaderia'],
      );
      for (final b in r.borradores) {
        expect(b.cuenta.valor, efectivo);
        expect(b.cuenta.confianza, Confianza.segura);
      }
    });

    test('F4 atributo compartido: la Nu se aplica a las dos', () {
      final r = interpretar(
        'gasté doscientos en el súper y cincuenta en el estacionamiento con la Nu',
      );
      expect([for (final b in r.borradores) b.monto.valor], [20000, 5000]);
      expect(
        [for (final b in r.borradores) b.categoria.valor],
        ['c-despensa', 'c-estacionamiento'],
      );
      expect([for (final b in r.borradores) b.cuenta.valor], [nu, nu]);
    });

    test('F5 ticket: un grupoId, dos líneas, total 92000', () {
      final r = interpretar(
        'súper: ochocientos de comida y ciento veinte de limpieza con la compartida',
      );
      expect(r.borradores.length, 2);
      expect([for (final b in r.borradores) b.monto.valor], [80000, 12000]);
      expect(
        [for (final b in r.borradores) b.categoria.valor],
        ['c-despensa', 'c-productos'],
      );
      final grupo = r.borradores.first.grupoId;
      expect(grupo, isNotNull);
      expect([for (final b in r.borradores) b.grupoId], [grupo, grupo]);
      expect(r.borradores.fold<int>(0, (s, b) => s + b.monto.valor!), 92000);
      for (final b in r.borradores) {
        expect(b.cuenta.valor, compartida);
        expect(b.libro.valor, libroCasa);
      }
      final conv = Conversacion.nueva(contextoDeAna()).decir(
        'súper: ochocientos de comida y ciento veinte de limpieza con la compartida',
      );
      expect(
        conv.estado.tarjetas.length,
        1,
        reason: 'una sola tarjeta de ticket',
      );
      expect(conv.estado.tarjetas.single.length, 2);
    });

    test('F6 ayer pagué mil doscientos de luz', () {
      final b = interpretar('ayer pagué mil doscientos de luz')
          .borradores
          .single;
      expect(b.monto.valor, 120000);
      expect(b.categoria.valor, 'c-luz');
      expect(b.fecha.valor, Fecha(2026, 12, 10));
    });

    test('F7 pañales para Mateo con la compartida', () {
      final b = interpretar(
        'doscientos ochenta de pañales para Mateo con la compartida',
      ).borradores.single;
      expect(b.monto.valor, 28000);
      expect(b.categoria.valor, 'c-panales');
      expect(b.paraQuien.valor, 'mateo');
      expect(b.cuenta.valor, compartida);
      expect(notaParaQuien('Mateo'), 'Para: Mateo');
    });

    test('F8 cien pesos de tacos: cuenta en ámbar y sin preguntas', () {
      final r = interpretar('cien pesos de tacos');
      final b = r.borradores.single;
      expect(b.monto.valor, 10000);
      expect(b.categoria.valor, 'c-fuera');
      expect(b.cuenta.valor, efectivo);
      expect(b.cuenta.confianza, Confianza.probable);
      expect(r.preguntas, isEmpty);
    });

    test('F9 compré algo: pregunta solo el monto', () {
      final r = interpretar('compré algo');
      expect(r.borradores.length, 1);
      expect(r.borradores.single.monto.valor, isNull);
      expect(r.borradores.single.monto.confianza, Confianza.faltante);
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.monto]);
      expect(r.borradores.single.completo, isFalse);
    });

    test('F10 cien con la azul: categoría faltante, cuenta por apodo', () {
      final r = interpretar('cien con la azul');
      final b = r.borradores.single;
      expect(b.monto.valor, 10000);
      expect(b.cuenta.valor, azul);
      expect(b.categoria.confianza, Confianza.faltante);
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.categoria]);
      final p = r.preguntas.single;
      expect(
        p.opciones.length,
        6,
        reason: 'cinco categorías y «Por clasificar»',
      );
      expect(p.opciones.last.id, OpcionDeRespuesta.porClasificar);
    });

    test('F11 cincuenta con la BBVA: pregunta cuál (dos coincidencias)', () {
      final r = interpretar('cincuenta con la BBVA');
      final b = r.borradores.single;
      expect(b.cuenta.valor, isNull);
      expect(b.cuenta.confianza, Confianza.dudosa);
      expect(b.cuenta.alternativas, [azul, debito]);
      final cuenta = r.preguntas.firstWhere(
        (p) => p.tipo == TipoPreguntaVoz.cuenta,
      );
      expect([for (final o in cuenta.opciones) o.id], [azul, debito]);
    });

    test('F12 pagó Alex: miembro del libro → Alex; si no, pregunta', () {
      final miembro = interpretar(
        'pagó Alex doscientos de gasolina con la compartida',
      );
      expect(miembro.borradores.single.realizadoPor.valor, 'alex');
      expect(miembro.borradores.single.realizadoPor.pideRespuesta, isFalse);

      final noMiembro = interpretar('pagó Alex doscientos de gasolina');
      final b = noMiembro.borradores.single; // cuenta Efectivo (libro de Ana)
      expect(b.realizadoPor.pideRespuesta, isTrue);
      expect(tiposDePreguntas(noMiembro), [TipoPreguntaVoz.quienPago]);
    });

    test('F12 un nombre que no es del hogar también pregunta quién pagó', () {
      final r = interpretar('pagó Roberto doscientos de gasolina');
      expect(r.borradores.single.realizadoPor.valor, isNull);
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.quienPago]);
    });

    test('F13 me pagaron mil quinientos: ingreso extra', () {
      final r = interpretar('me pagaron mil quinientos');
      final b = r.borradores.single;
      expect(b.tipo, TipoBorrador.ingresoExtra);
      expect(b.monto.valor, 150000);
      expect(b.cuenta.valor, efectivo);
      expect(b.cuenta.confianza, Confianza.probable);
      expect(b.categoria.pideRespuesta, isFalse);
      expect(r.preguntas, isEmpty);
    });

    test('F13 un ingreso extra no entra a una tarjeta de crédito', () {
      final b = interpretar('me depositaron mil con la Nu').borradores.single;
      expect(b.cuenta.valor, isNot(nu));
    });

    test('F14 gasté dos cincuenta de dulces: pregunta de monto', () {
      final r = interpretar('gasté dos cincuenta de dulces');
      final b = r.borradores.single;
      expect(b.monto.valor, isNull);
      expect(b.monto.confianza, Confianza.dudosa);
      expect(b.monto.alternativas, [250, 25000]);
      final p = r.preguntas.single;
      expect(p.tipo, TipoPreguntaVoz.monto);
      expect([for (final o in p.opciones) o.centavos], [250, 25000]);
      expect(b.completo, isFalse);
    });

    test('F15 el lunes cien de gasolina', () {
      final b = interpretar('el lunes cien de gasolina').borradores.single;
      expect(b.monto.valor, 10000);
      expect(b.fecha.valor, Fecha(2026, 12, 7));
      expect(b.categoria.valor, 'c-combustible');
    });

    test('F16 borra el último gasto: solo propone anular', () {
      final r = interpretar('borra el último gasto');
      expect(r.anularUltimo, isTrue);
      expect(r.borradores, isEmpty);
    });

    test(
      'F17 deposité tres mil en BBVA: no se registra y no pierde el monto',
      () {
        final r = interpretar('deposité tres mil en BBVA');
        expect(r.borradores, isEmpty);
        expect(r.avisos, [AvisoDeInterpretacion.esoNoPorVoz]);
        expect(r.montoNoSoportado, 300000);
      },
    );

    test('F17 pagué la tarjeta y transferí tampoco se registran', () {
      expect(interpretar('pagué la tarjeta quinientos').avisos, [
        AvisoDeInterpretacion.esoNoPorVoz,
      ]);
      expect(
        interpretar('transferí doscientos a Alex').montoNoSoportado,
        20000,
      );
    });

    test('F20 ochenta de Soriana (ya visto como Despensa)', () {
      final b = interpretar(
        'ochenta de Soriana',
        ctx: contextoDeAna(
          comercios: const [
            ComercioVisto(nombre: 'Soriana', categoriaId: 'c-despensa'),
          ],
        ),
      ).borradores.single;
      expect(b.monto.valor, 8000);
      expect(b.comercio.valor, 'Soriana');
      expect(b.categoria.valor, 'c-despensa');
      expect(b.categoria.confianza, Confianza.probable);
    });

    test(
      'un lugar desconocido tras «en» se propone como comercio en ámbar',
      () {
        final b = interpretar('ochenta en Papelería Luna').borradores.single;
        expect(b.comercio.valor, 'Papelería Luna');
        expect(b.comercio.confianza, Confianza.probable);
        expect(b.categoria.confianza, Confianza.faltante);
      },
    );

    test('F21 dos con fecha y cuenta compartidas', () {
      final r = interpretar(
        'dos mil de tinte y mil de medicinas en efectivo ayer',
      );
      expect([for (final b in r.borradores) b.monto.valor], [200000, 100000]);
      expect(
        [for (final b in r.borradores) b.categoria.valor],
        ['c-estetica', 'c-medicinas'],
      );
      for (final b in r.borradores) {
        expect(b.fecha.valor, Fecha(2026, 12, 10));
        expect(b.cuenta.valor, efectivo);
        expect(b.cuenta.confianza, Confianza.segura);
      }
    });

    test('F22 gasté cien pesos en (frase cortada): pregunta la categoría', () {
      final r = interpretar('gasté cien pesos en');
      expect(r.borradores.single.monto.valor, 10000);
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.categoria]);
      expect(r.preguntas.single.opciones.length, 6);
    });

    test('F23 cuarenta mil pesos de la camioneta', () {
      final b = interpretar('cuarenta mil pesos de la camioneta')
          .borradores
          .single;
      expect(b.monto.valor, 4000000);
    });

    test('F24 buenos días: no entendí un movimiento', () {
      final r = interpretar('buenos días');
      expect(r.borradores, isEmpty);
      expect(r.avisos, [AvisoDeInterpretacion.noEntendi]);
      expect(r.entendio, isFalse);
    });
  });

  group('segmentación (pruebas 8 a 11)', () {
    test('prueba 8: la «y» de «cuarenta y cinco» no corta; la otra sí', () {
      final uno = interpretar('leche cuarenta y cinco');
      expect(uno.borradores.length, 1);
      expect(uno.borradores.single.monto.valor, 4500);
      final dos = interpretar('leche cuarenta y cinco y pan ochenta');
      expect(dos.borradores.length, 2);
    });

    test('prueba 9: un atributo al final va a los segmentos sin el suyo', () {
      final r = interpretar(
        'cien de gasolina con la Nu y ochenta de tortillas',
      );
      expect(r.borradores[0].cuenta.valor, nu, reason: 'la suya');
      expect(
        r.borradores[1].cuenta.valor,
        efectivo,
        reason: 'la del primero no se hereda hacia adelante',
      );
      final r2 = interpretar(
        'cien de gasolina y ochenta de tortillas con la Nu',
      );
      expect([for (final b in r2.borradores) b.cuenta.valor], [nu, nu]);
    });

    test('un atributo antes del primer monto también se comparte', () {
      final r = interpretar(
        'ayer gasté cien de gasolina y ochenta de tortillas',
      );
      for (final b in r.borradores) {
        expect(b.fecha.valor, Fecha(2026, 12, 10));
      }
    });

    test('un segmento con su propia fecha no hereda la compartida', () {
      final r = interpretar(
        'cien de gasolina el lunes y ochenta de tortillas ayer',
      );
      expect(r.borradores[0].fecha.valor, Fecha(2026, 12, 7));
      expect(r.borradores[1].fecha.valor, Fecha(2026, 12, 10));
    });

    test('prueba 10: más de 8 montos → solo 8 y el aviso', () {
      final r = interpretar(
        'diez de pan y veinte de leche y treinta de pan y cuarenta de leche '
        'y cincuenta de pan y sesenta de leche y setenta de pan y ochenta de '
        'leche y noventa de pan',
      );
      expect(r.borradores.length, 8);
      expect(r.avisos, contains(AvisoDeInterpretacion.muchosMovimientos));
      expect(FraseFija.muchosMovimientos.texto, contains('Son muchos'));
    });

    test('exactamente 8 no avisa', () {
      final r = interpretar(
        'diez de pan y veinte de leche y treinta de pan y cuarenta de leche '
        'y cincuenta de pan y sesenta de leche y setenta de pan y ochenta de leche',
      );
      expect(r.borradores.length, 8);
      expect(r.avisos, isEmpty);
    });

    test('separadores: luego, después, también, coma', () {
      for (final sep in ['luego', 'después', 'también', ',', 'más']) {
        final r = interpretar('cien de gasolina $sep ochenta de tortillas');
        expect(r.borradores.length, 2, reason: sep);
      }
    });

    test('prueba 11: ticket con «en <comercio>» conocido', () {
      final r = interpretar(
        'en Soriana ochocientos de comida y ciento veinte de limpieza',
        ctx: contextoDeAna(comercios: const [ComercioVisto(nombre: 'Soriana')]),
      );
      expect(r.borradores.length, 2);
      expect(r.borradores[0].grupoId, isNotNull);
      expect(r.borradores[0].grupoId, r.borradores[1].grupoId);
      expect(r.borradores[0].comercio.valor, 'Soriana');
      expect(r.borradores[1].comercio.valor, 'Soriana');
    });

    test('varias compras sueltas no se agrupan', () {
      final r = interpretar('cien de gasolina y ochenta de tortillas');
      expect(r.borradores[0].grupoId, isNull);
      expect(r.borradores[1].grupoId, isNull);
    });

    test(
      'un gasto con montos que no cumplen el orden pregunta la categoría',
      () {
        final r = interpretar('leche cuarenta y cinco y ochenta de pan');
        expect(r.borradores.length, 2);
        expect(r.borradores[1].categoria.confianza, Confianza.faltante);
      },
    );

    test('«una pizza de doscientos» no cuenta «una» como un peso', () {
      final r = interpretar('compré una pizza de doscientos');
      expect(r.borradores.length, 1);
      expect(r.borradores.single.monto.valor, 20000);
      expect(r.borradores.single.categoria.valor, 'c-fuera');
    });

    test('«el 5» sin mes es fecha solo si hay otro monto', () {
      final con = interpretar('el 5 cien de gasolina').borradores.single;
      expect(con.fecha.valor, Fecha(2026, 12, 5));
      expect(con.monto.valor, 10000);
      final solo = interpretar('pagué el 20').borradores.single;
      expect(solo.monto.valor, 2000);
      expect(solo.fecha.valor, hoy);
    });

    test('montos rechazados avisan y no crean tarjeta', () {
      final cero = interpretar('gasté cero pesos de gasolina');
      expect(cero.borradores, isEmpty);
      expect(cero.avisos, [AvisoDeInterpretacion.montoNoValido]);
      final mucho = interpretar('gasté un millón de pesos');
      expect(mucho.borradores, isEmpty);
      expect(mucho.avisos, [AvisoDeInterpretacion.montoSobreTope]);
    });
  });

  group('resolución (pruebas 12 a 15)', () {
    test('prueba 12: apodo «la azul» → cuenta; «la BBVA» → pregunta', () {
      expect(
        interpretar('cien con la azul').borradores.single.cuenta.valor,
        azul,
      );
      expect(
        interpretar('cien con la BBVA').borradores.single.cuenta.pideRespuesta,
        isTrue,
      );
    });

    test('«débito» sola identifica BBVA Débito; un nombre exacto gana', () {
      expect(
        interpretar('cien con débito').borradores.single.cuenta.valor,
        debito,
      );
      expect(
        interpretar('cien de la cuenta compartida')
            .borradores
            .single
            .cuenta
            .valor,
        compartida,
      );
    });

    test(
      'prueba 13: una cuenta de un libro sin permiso no existe ni se nombra',
      () {
        final r = interpretar('cien con la cuenta Alex de gasolina');
        final b = r.borradores.single;
        expect(b.cuenta.valor, isNot(ctaAlex));
        expect(b.cuenta.alternativas, isNot(contains(ctaAlex)));
        final ctx = contextoDeAna();
        expect(ctx.cuentasPagables.map((c) => c.id), isNot(contains(ctaAlex)));
        // Ni siquiera en las preguntas con botones.
        final sinCuenta = interpretar(
          'cien de gasolina',
          ctx: contextoDeAna(ultima: null),
        );
        final p = sinCuenta.preguntas.firstWhere(
          (p) => p.tipo == TipoPreguntaVoz.cuenta,
        );
        expect(p.opciones.map((o) => o.id), isNot(contains(ctaAlex)));
        expect(
          p.opciones.map((o) => o.etiqueta),
          isNot(contains('Cuenta Alex')),
        );
      },
    );

    test('la última cuenta usada debe ser de un libro con escritura', () {
      final r = interpretar(
        'cien de gasolina',
        ctx: contextoDeAna(ultima: ctaAlex),
      );
      expect(r.borradores.single.cuenta.valor, isNull);
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.cuenta]);
    });

    test(
      'prueba 14: «pagó Alex» donde Alex no es miembro → pregunta quién pagó',
      () {
        final r = interpretar('pagó Alex ochenta de pan con la Nu');
        expect(tiposDePreguntas(r), [TipoPreguntaVoz.quienPago]);
      },
    );

    test(
      'prueba 15: Papá desconectado — «para papá» y sus cuentas no se ofrecen',
      () {
        final ctx = ContextoDeVoz.desdeDatos(
          DatosFinanzas(
            libros: librosVoz,
            cuentas: cuentasVoz(),
            categorias: categoriasVoz,
          ),
          personaId: 'ana',
          hoy: hoy,
          personas: personasVoz,
          librosDesconectados: {libroPapa},
          ultimaCuentaId: efectivo,
        );
        expect(ctx.libros.map((l) => l.id), isNot(contains(libroPapa)));
        expect(ctx.cuentasPagables.map((c) => c.id), isNot(contains(ctaPapa)));
        final b = interpretar(
          'cien de pan para papá con la cuenta papá',
          ctx: ctx,
        ).borradores.single;
        expect(b.paraQuien.valor, isNull);
        expect(b.cuenta.valor, isNot(ctaPapa));
        expect(ctx.personas.map((p) => p.id), isNot(contains('papa')));
      },
    );

    test(
      'Papá no existe para la voz: ni su libro ni «para papá» aunque se pasen '
      '(respuesta del dueño, 11/dic/2026)',
      () {
        final ctx = contextoDeAna(
          libros: [librosVoz[0], librosVoz[1], librosVoz[3]],
          personas: [
            for (final p in personasVoz)
              if (p.id != 'papa') p,
            const PersonaDelHogar(id: 'papa', nombre: 'Papá'),
          ],
        );
        expect(ctx.libros.map((l) => l.id), isNot(contains(libroPapa)));
        expect(ctx.cuentasPagables.map((c) => c.id), isNot(contains(ctaPapa)));
        expect(ctx.personas.map((p) => p.id), isNot(contains('papa')));
        final r = interpretar(
          'cien de pan para papá con la cuenta papá',
          ctx: ctx,
        );
        final b = r.borradores.single;
        expect(b.cuenta.valor, isNot(ctaPapa));
        expect(b.libro.valor, isNot(libroPapa));
        expect(b.paraQuien.valor, isNull);
      },
    );

    test(
      'apodos de un libro privado no se resuelven para quien no lo ve (45)',
      () {
        final ctx = contextoDeAna(
          diccionario: const DiccionarioDelHogar([
            Apodo(
              alias: 'la roja',
              tipo: TipoApodo.cuenta,
              destinoId: ctaAlex,
              libroId: libroAlex,
            ),
            Apodo(
              alias: 'el chofer',
              tipo: TipoApodo.categoria,
              destinoId: 'c-taxi',
              libroId: libroAlex,
            ),
          ]),
        );
        final b = interpretar(
          'cien con la roja del chofer',
          ctx: ctx,
        ).borradores.single;
        expect(b.cuenta.valor, isNot(ctaAlex));
        expect(b.categoria.valor, isNull);
      },
    );

    test('apodo de categoría del hogar (4.7)', () {
      final ctx = contextoDeAna(
        diccionario: const DiccionarioDelHogar([
          Apodo(
            alias: 'el chofer',
            tipo: TipoApodo.categoria,
            destinoId: 'c-taxi',
            libroId: libroAna,
          ),
        ]),
      );
      final b = interpretar(
        'ciento veinte del chofer',
        ctx: ctx,
      ).borradores.single;
      expect(b.categoria.valor, 'c-taxi');
      expect(b.categoria.confianza, Confianza.segura);
    });

    test('«de los niños»: apodo de personas del hogar', () {
      final ctx = contextoDeAna(
        diccionario: const DiccionarioDelHogar([
          Apodo(
            alias: 'los niños',
            tipo: TipoApodo.persona,
            destinoId: 'mateo',
            libroId: libroAna,
          ),
        ]),
      );
      final b = interpretar(
        'cien de pañales de los niños',
        ctx: ctx,
      ).borradores.single;
      expect(b.paraQuien.valor, 'mateo');
    });
  });

  group('ambigüedad (pruebas 16 y 17)', () {
    test(
      'prueba 16: lo probable no interrumpe y F9 pregunta una sola cosa',
      () {
        expect(interpretar('cien pesos de tacos').preguntas, isEmpty);
        expect(
          interpretar('cien de gasolina y ochenta de tortillas').preguntas,
          isEmpty,
        );
        expect(interpretar('compré algo').preguntas.length, 1);
      },
    );

    test('prueba 17: orden fijo monto → cuenta → libro → quién pagó → categoría → fecha', () {
      final ctx = contextoDeAna(ultima: null);
      final b = BorradorMovimiento(
        id: 'x',
        tipo: TipoBorrador.gasto,
        monto: const CampoVoz<int>(
          confianza: Confianza.dudosa,
          alternativas: [250, 25000],
        ),
        categoria: const CampoVoz<String>.faltante(),
        cuenta: const CampoVoz<String>.faltante(),
        libro: const CampoVoz<String>.faltante(),
        fecha: const CampoVoz<Fecha>(confianza: Confianza.dudosa),
        realizadoPor: const CampoVoz<String>.faltante(),
      );
      // Con el monto pendiente solo se pregunta el monto.
      expect(calcularPreguntas(ctx, [b]).map((p) => p.tipo), [
        TipoPreguntaVoz.monto,
      ]);
      // Con el monto resuelto salen todas, en el orden fijo (el libro solo se
      // pregunta si la cuenta ya está decidida).
      final conMonto = b.copiar(monto: const CampoVoz<int>(valor: 5000));
      expect(calcularPreguntas(ctx, [conMonto]).map((p) => p.tipo), [
        TipoPreguntaVoz.cuenta,
        TipoPreguntaVoz.quienPago,
        TipoPreguntaVoz.categoria,
        TipoPreguntaVoz.fecha,
      ]);
      final conCuenta = conMonto.copiar(
        cuenta: const CampoVoz<String>(valor: efectivo),
      );
      expect(calcularPreguntas(ctx, [conCuenta]).map((p) => p.tipo), [
        TipoPreguntaVoz.libro,
        TipoPreguntaVoz.quienPago,
        TipoPreguntaVoz.categoria,
        TipoPreguntaVoz.fecha,
      ]);
    });

    test('la misma duda en varias tarjetas se pregunta una sola vez', () {
      final r = interpretar(
        'cien de gasolina y ochenta de tortillas',
        ctx: contextoDeAna(ultima: null),
      );
      final cuentas = r.preguntas.where(
        (p) => p.tipo == TipoPreguntaVoz.cuenta,
      );
      expect(cuentas.length, 1);
      expect(cuentas.single.borradorIds.length, 2);
    });

    test('un monto ambiguo bloquea las demás preguntas de esa tarjeta', () {
      final r = interpretar(
        'gasté dos cincuenta',
        ctx: contextoDeAna(ultima: null),
      );
      expect(tiposDePreguntas(r), [TipoPreguntaVoz.monto]);
    });
  });
}
