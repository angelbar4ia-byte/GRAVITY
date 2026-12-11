// Conversación (pruebas 16 a 20 de la sección 9): preguntar solo lo faltante,
// respuestas cortas, comandos cerrados y «guardar» que no salta nada.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

Conversacion conv({
  String? ultima = efectivo,
  List<String> guardados = const [],
}) => Conversacion.nueva(
  contextoDeAna(ultima: ultima),
  guardadosDeLaSesion: guardados,
);

void main() {
  group('prueba 18: respuestas cortas completan la tarjeta', () {
    test(
      '«con la Nu» responde la pregunta de cuenta y no se vuelve a pedir',
      () {
        var t = conv(ultima: null).decir('cien de gasolina');
        expect(t.estado.siguientePregunta!.tipo, TipoPreguntaVoz.cuenta);
        expect(t.frase, FraseFija.preguntaCuenta);
        t = t.estado.decir('con la Nu');
        expect(t.estado.borradores.single.cuenta.valor, nu);
        expect(t.estado.borradores.single.libro.valor, libroAna);
        expect(t.estado.preguntas, isEmpty);
        expect(t.frase, FraseFija.reviseYGuarda);
      },
    );

    test('«efectivo» y «la primera»', () {
      var t = conv(ultima: null)
          .decir('cien de gasolina')
          .estado
          .decir('efectivo');
      expect(t.estado.borradores.single.cuenta.valor, efectivo);
      t = conv(ultima: null)
          .decir('cien de gasolina')
          .estado
          .decir('la primera');
      expect(t.estado.borradores.single.cuenta.valor, efectivo);
      t = conv(ultima: null)
          .decir('cien de gasolina')
          .estado
          .decir('la tercera');
      expect(t.estado.borradores.single.cuenta.valor, azul);
    });

    test('con dos cuentas posibles responde «la azul» o «débito»', () {
      final base = conv().decir('cincuenta con la BBVA').estado;
      expect(base.siguientePregunta!.tipo, TipoPreguntaVoz.cuenta);
      expect(base.decir('la azul').estado.borradores.single.cuenta.valor, azul);
      expect(
        base.decir('débito').estado.borradores.single.cuenta.valor,
        debito,
      );
    });

    test('«ayer» responde la pregunta de fecha', () {
      var t = conv().decir('cien de gasolina mañana');
      expect(t.estado.siguientePregunta!.tipo, TipoPreguntaVoz.fecha);
      expect(t.frase, FraseFija.preguntaFecha);
      t = t.estado.decir('ayer');
      expect(t.estado.borradores.single.fecha.valor, Fecha(2026, 12, 10));
      expect(t.estado.preguntas, isEmpty);
    });

    test('«doscientos cincuenta» responde la pregunta de monto', () {
      var t = conv().decir('gasté dos cincuenta de dulces');
      expect(t.estado.siguientePregunta!.tipo, TipoPreguntaVoz.monto);
      // Otra respuesta ambigua no cambia nada.
      t = t.estado.decir('dos cincuenta');
      expect(t.avisos, [AvisoDeTurno.respuestaNoEntendida]);
      expect(t.estado.siguientePregunta!.tipo, TipoPreguntaVoz.monto);
      t = t.estado.decir('doscientos cincuenta');
      expect(t.estado.borradores.single.monto.valor, 25000);
      t = conv()
          .decir('gasté dos cincuenta de dulces')
          .estado
          .decir('la primera');
      expect(t.estado.borradores.single.monto.valor, 250);
    });

    test('categoría: «gasolina» y «por clasificar»', () {
      var t = conv().decir('cien con la Nu').estado.decir('gasolina');
      expect(t.estado.borradores.single.categoria.valor, 'c-combustible');
      expect(t.estado.preguntas, isEmpty);
      t = conv().decir('cien con la Nu').estado.decir('por clasificar');
      expect(t.estado.borradores.single.categoria.valor, isNull);
      expect(t.estado.borradores.single.categoria.pideRespuesta, isFalse);
      expect(t.estado.preguntas, isEmpty);
    });

    test('quién pagó: «Ana» responde y se revalida contra el libro', () {
      var t = conv().decir('pagó Alex doscientos de gasolina');
      expect(t.estado.siguientePregunta!.tipo, TipoPreguntaVoz.quienPago);
      t = t.estado.decir('Ana');
      expect(t.estado.borradores.single.realizadoPor.valor, 'ana');
      expect(t.estado.preguntas, isEmpty);
    });

    test('un botón también responde (elegir)', () {
      final t = conv(ultima: null).decir('cien de gasolina');
      final p = t.estado.siguientePregunta!;
      final e = t.estado.elegir(p, compartida);
      expect(e.borradores.single.cuenta.valor, compartida);
      expect(e.borradores.single.libro.valor, libroCasa);
    });

    test('una pregunta para dos tarjetas se contesta una vez', () {
      var t = conv(ultima: null)
          .decir('cien de gasolina y ochenta de tortillas');
      expect(t.estado.preguntas.length, 1);
      t = t.estado.decir('con la Nu');
      expect([for (final b in t.estado.borradores) b.cuenta.valor], [nu, nu]);
    });

    test('si no es respuesta pero trae movimientos, se agregan', () {
      var t = conv(ultima: null).decir('cien de gasolina');
      t = t.estado.decir('ochenta de tortillas');
      expect(t.estado.borradores.length, 2);
    });

    test('una respuesta que no se entiende no cambia nada', () {
      final t = conv(ultima: null).decir('cien de gasolina');
      final r = t.estado.decir('mmm quién sabe');
      expect(r.avisos, [AvisoDeTurno.respuestaNoEntendida]);
      expect(r.estado.borradores.single.cuenta.valor, isNull);
    });
  });

  // DECISIÓN DEL DUEÑO (11/dic/2026): «guardar», «guarda», «guardar todo» y
  // «listo» ya NO guardan. Con todo en regla solo piden el toque en el botón
  // Guardar (`enfocarGuardar`); el guardado exige un toque deliberado. Antes la
  // acción era `guardarTodo` y la pantalla guardaba al oír la palabra.
  group('prueba 19: «guardar» por voz no guarda ni salta nada', () {
    test('con una tarjeta en rojo no guarda y pide lo que falta', () {
      final t = conv(ultima: null).decir('cien de gasolina');
      expect(t.estado.hayRojos, isTrue);
      final g = t.estado.decir('guardar');
      expect(g.accion, AccionDeTurno.ninguna);
      expect(g.avisos, [AvisoDeTurno.guardarBloqueadoPorFaltantes]);
      expect(g.frase, FraseFija.preguntaCuenta);
    });

    test('con todo en regla NO guarda: lleva el foco al botón (ámbar no bloquea)', () {
      final t = conv().decir('cien de gasolina');
      expect(t.estado.borradores.single.cuenta.esAmbar, isTrue);
      expect(t.estado.puedeGuardar, isTrue);
      for (final palabra in [
        'guardar',
        'guarda',
        'guardar todo',
        'guarda todo',
        'listo',
        'guárdalo',
      ]) {
        final r = t.estado.decir(palabra);
        expect(r.accion, AccionDeTurno.enfocarGuardar, reason: palabra);
        expect(r.avisos, [AvisoDeTurno.tocaGuardar], reason: palabra);
        expect(r.frase, FraseFija.tocaGuardar, reason: palabra);
        // El estado no cambia: nada se guardó ni se marcó como guardado.
        expect(r.estado.borradores.length, 1, reason: palabra);
        expect(r.estado.guardados, isEmpty, reason: palabra);
      }
    });

    AvisoDeLote aviso(String id, TipoAviso tipo) =>
        AvisoDeLote(tipo: tipo, borradorId: id);

    test('con monto atípico no guarda hasta el toque «Es correcto»', () {
      var e = conv().decir('cuarenta mil pesos de la camioneta').estado;
      final id = e.borradores.single.id;
      e = e.conAvisos([aviso(id, TipoAviso.montoAtipico)]);
      expect(e.puedeGuardar, isFalse);
      final g = e.decir('guardar');
      expect(g.accion, AccionDeTurno.ninguna);
      expect(g.avisos, [AvisoDeTurno.guardarBloqueadoPorAvisos]);
      expect(g.frase, FraseFija.revisaCampoAmbar);
      e = e.reconocer(id, TipoAviso.montoAtipico);
      expect(e.decir('guardar').accion, AccionDeTurno.enfocarGuardar);
    });

    test('con posible duplicado no guarda hasta «Es otro»', () {
      var e = conv().decir('cien de gasolina').estado;
      final id = e.borradores.single.id;
      e = e.conAvisos([aviso(id, TipoAviso.posibleDuplicado)]);
      expect(e.decir('guardar').accion, AccionDeTurno.ninguna);
      e = e.reconocer(id, TipoAviso.posibleDuplicado);
      expect(e.decir('guardar').accion, AccionDeTurno.enfocarGuardar);
    });

    test('el límite de tarjeta no se acepta con ningún toque ni voz', () {
      var e = conv().decir('cien de gasolina con la Nu').estado;
      final id = e.borradores.single.id;
      e = e.conAvisos([aviso(id, TipoAviso.noCabeEnTarjeta)]);
      expect(e.puedeGuardar, isFalse);
      final g = e.decir('guardar');
      expect(g.accion, AccionDeTurno.ninguna);
      expect(g.frase, FraseFija.noCabeEnTarjeta);
      e = e.reconocer(id, TipoAviso.noCabeEnTarjeta);
      expect(e.puedeGuardar, isFalse, reason: 'no se puede aceptar');
      // Quitar la tarjeta sí lo resuelve.
      e = e.quitar(id).conAvisos(const []);
      expect(e.borradores, isEmpty);
    });

    test('sin tarjetas, «guardar» no hace nada', () {
      expect(conv().decir('guardar').accion, AccionDeTurno.ninguna);
    });
  });

  group('prueba 20: «borra el último gasto»', () {
    test('propone anular solo el último de esta sesión', () {
      final t = conv(guardados: ['m1', 'm2']).decir('borra el último gasto');
      expect(t.accion, AccionDeTurno.proponerAnularUltimo);
      expect(t.movimientoAAnular, 'm2');
      expect(t.estado.borradores, isEmpty, reason: 'no crea tarjetas');
    });

    test('sin nada guardado: «No hay nada que borrar en esta sesión»', () {
      final t = conv().decir('borra el último gasto');
      expect(t.accion, AccionDeTurno.ninguna);
      expect(t.avisos, [AvisoDeTurno.nadaQueBorrar]);
    });

    test('lo guardado entra a la lista de la sesión', () {
      var e = conv().decir('cien de gasolina').estado;
      final id = e.borradores.single.id;
      e = e.alGuardar();
      expect(e.borradores, isEmpty);
      expect(e.guardados, [id]);
      expect(e.decir('anula el último gasto').movimientoAAnular, id);
    });
  });

  group('comandos cerrados', () {
    test('cancelar vacía la lista', () {
      final t = conv().decir('cien de gasolina').estado.decir('cancelar');
      expect(t.accion, AccionDeTurno.cancelar);
      expect(t.estado.borradores, isEmpty);
    });

    test('quita el segundo', () {
      final e = conv().decir('cien de gasolina y ochenta de tortillas').estado;
      final t = e.decir('quita el segundo');
      expect(t.estado.borradores.length, 1);
      expect(t.estado.borradores.single.monto.valor, 10000);
      expect(e.decir('quita el quinto').avisos, [
        AvisoDeTurno.respuestaNoEntendida,
      ]);
    });

    test('cámbialo a ayer', () {
      final t = conv()
          .decir('cien de gasolina')
          .estado
          .decir('cámbialo a ayer');
      expect(t.estado.borradores.single.fecha.valor, Fecha(2026, 12, 10));
    });

    test('el segundo es en efectivo', () {
      final e = conv()
          .decir('cien de gasolina con la Nu y ochenta de tortillas con la Nu')
          .estado;
      final t = e.decir('el segundo es en efectivo');
      expect(
        [for (final b in t.estado.borradores) b.cuenta.valor],
        [nu, efectivo],
      );
    });

    test('deshacer dicho solo lleva el foco al botón: no anula', () {
      expect(conv().decir('deshacer').accion, AccionDeTurno.ninguna);
      expect(
        conv(guardados: ['m1']).decir('deshacer').accion,
        AccionDeTurno.enfocarDeshacer,
      );
    });

    test('frases fijas de los avisos', () {
      expect(conv().decir('buenos días').frase, FraseFija.noEntendi);
      // Decisión del dueño (11/dic/2026): los depósitos, retiros,
      // transferencias y pagos de tarjeta ya se registran por voz (con un
      // toque de confirmación); antes aquí se rechazaban. Lo que sigue sin
      // soportarse (un préstamo o hipoteca) conserva la frase fija.
      expect(
        conv().decir('pagué la hipoteca mil pesos').frase,
        FraseFija.esoNoPorVoz,
      );
      expect(
        conv().decir('pagué la hipoteca mil pesos').montoNoSoportado,
        100000,
      );
      expect(
        conv().decir('deposité tres mil en BBVA Débito').frase,
        FraseFija.traspasoListo,
      );
      expect(conv().decir('cien de gasolina').frase, FraseFija.reviseYGuarda);
    });
  });

  group('el libro representado (Papá) no existe para la voz', () {
    test('no se ofrece: ni cuenta de Papá ni pregunta de motivo', () {
      final ctx = contextoDeAna(
        libros: [librosVoz[0], librosVoz[1], librosVoz[3]],
        personas: const [PersonaDelHogar(id: 'ana', nombre: 'Ana')],
      );
      final t = Conversacion.nueva(ctx).decir('cien de pan con la cuenta papá');
      expect(
        t.estado.preguntas.map((p) => p.tipo),
        isNot(contains(TipoPreguntaVoz.motivo)),
      );
      expect(t.estado.borradores.single.cuenta.valor, isNot(ctaPapa));
    });
  });

  group('libro que no existe (el nombre no se guarda; no se crea nada)', () {
    test('«en el libro de las vacaciones» marca libroInexistente', () {
      final t = conv().decir('cien de gasolina en el libro de las vacaciones');
      expect(t.libroInexistente, isTrue);
      expect(t.estado.borradores, hasLength(1));
    });

    test('un libro que sí existe no marca nada', () {
      final nombre = librosVoz.firstWhere((l) => l.activo).nombre;
      final t = conv().decir('cien de gasolina en el libro de $nombre');
      expect(t.libroInexistente, isFalse);
    });

    test('«en mi libro» sin nombre, o sin la palabra libro, no marca', () {
      expect(conv().decir('cien de gasolina en mi libro').libroInexistente,
          isFalse);
      expect(conv().decir('cien de gasolina').libroInexistente, isFalse);
      expect(conv().decir('compre un libro de cien pesos').libroInexistente,
          isFalse);
    });

    test('el libro de papá no existe para la voz: tampoco se ofrece crearlo',
        () {
      expect(
        conv().decir('cien de pan en el libro de papa').libroInexistente,
        isFalse,
      );
    });

    test('el nombre sale limpio: sin artículo, con mayúscula y acotado', () {
      final t = conv().decir('cien de gasolina en el libro de las vacaciones');
      expect(t.libroNuevo, 'Vacaciones');
      final largo = conv().decir(
        'cien de gasolina en el libro de abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz',
      );
      expect(largo.libroNuevo!.length, lessThanOrEqualTo(40));
      final raro = conv().decir('cien de gasolina en el libro de viaje@2027!');
      expect(raro.libroNuevo, anyOf(isNull, isNot(contains('@'))));
    });

    test('privacidad: el resultado no lleva el nombre dicho', () {
      final t = conv().decir('cien de gasolina en el libro de centinela');
      expect(t.libroInexistente, isTrue);
      expect('$t ${t.estado} ${t.avisos}'.contains('centinela'), isFalse);
    });
  });
}
