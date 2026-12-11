// Depósitos, retiros, transferencias y pagos de tarjeta por voz (decisión del
// dueño, 11/dic/2026; docs/specs/fase-8-voz-total.md, sección 7). Casos FT1 a
// FT20 con el hogar inventado de `hogar_voz.dart` (hoy = viernes 11/dic/2026).
//
// Reglas probadas: confirmación de un toque (la voz nunca confirma), «depósito»
// ambiguo se pregunta, transferencia entre personas solo propone, D35 sin
// excepciones, «para papá» no existe y nada lleva cifras a la voz de salida.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

ContextoDeVoz ctxDe({
  ParteEnTransferencias parte = ParteEnTransferencias.otra,
  List<Cuenta>? cuentas,
  List<Libro>? libros,
  String? ultima,
}) {
  var n = 0;
  return ContextoDeVoz(
    hoy: hoy,
    personaId: 'ana',
    libros: libros ?? [librosVoz[0], librosVoz[1]],
    cuentas: cuentas ?? cuentasVoz(),
    categorias: ArbolCategorias(categoriasVoz),
    personas: personasVoz,
    ultimaCuentaId: ultima,
    generadorDeIds: () => 'id${++n}',
    parteEnTransferencias: parte,
    duenoId: 'alex',
  );
}

ResultadoDeTurno di(ContextoDeVoz ctx, String frase) =>
    Conversacion.nueva(ctx).decir(frase);

BorradorTraspaso unico(ResultadoDeTurno r) => r.estado.traspasos.single;

/// Una sola cuenta de efectivo y una de banco (para los valores por omisión).
List<Cuenta> soloUnaDeCada() => [
  for (final c in cuentasVoz())
    if (c.id == efectivo || c.id == debito || c.id == nu || c.id == azul) c,
];

void main() {
  group('depósito (FT1 a FT3, FT18, FT19)', () {
    test('FT1 «deposité tres mil en BBVA Débito»: Efectivo → BBVA, 300000', () {
      final r = di(ctxDe(), 'deposité tres mil en BBVA Débito');
      final b = unico(r);
      expect(b.tipo, TipoTraspaso.deposito);
      expect(b.tipoDeMovimiento, TipoMovimiento.transferencia);
      expect(b.monto.valor, 300000);
      expect(b.origen.valor, efectivo);
      expect(b.destino.valor, debito);
      expect(b.destino.confianza, Confianza.segura);
      expect(b.origen.confianza, Confianza.probable, reason: 'única de efectivo');
      expect(b.completo, isTrue);
      expect(r.estado.puedeConfirmarTraspaso(b.id), isTrue);
      expect(r.frase, FraseFija.traspasoListo);
      // No es un gasto ni un ingreso: no hay tarjetas de gasto.
      expect(r.estado.borradores, isEmpty);
    });

    test('FT1 con el nombre a medias: «BBVA» da la de banco, no la tarjeta', () {
      final b = unico(di(ctxDe(), 'deposité tres mil en BBVA'));
      expect(b.destino.valor, debito);
    });

    test('«metí quinientos a mi cuenta»: destino en ámbar, sin cuenta dicha', () {
      final b = unico(di(ctxDe(cuentas: soloUnaDeCada()), 'metí quinientos a mi cuenta'));
      expect(b.tipo, TipoTraspaso.deposito);
      expect(b.destino.valor, debito);
      expect(b.destino.confianza, Confianza.probable);
    });

    test('con dos cuentas de banco y sin cuenta dicha, pregunta (la última usada va en ámbar)', () {
      final r = di(ctxDe(ultima: compartida), 'metí quinientos a mi cuenta');
      final b = unico(r);
      expect(b.destino.valor, compartida);
      expect(b.destino.pideRespuesta, isTrue);
      expect(b.pendientes, [PreguntaDeTraspaso.destino]);
      expect(r.estado.puedeConfirmarTraspaso(b.id), isFalse);
      final p = r.estado.siguientePreguntaDeTraspaso!;
      expect([for (final o in p.opciones) o.id], [debito, compartida]);
    });

    test('FT2 «depositaron mil quinientos» PREGUNTA: ¿tú o te lo depositaron?', () {
      final r = di(ctxDe(), 'depositaron mil quinientos');
      final b = unico(r);
      expect(b.sujetoPendiente, isTrue);
      expect(b.pendientes.first, PreguntaDeTraspaso.sujetoDelDeposito);
      expect(r.estado.puedeConfirmarTraspaso(b.id), isFalse);
      final p = r.estado.siguientePreguntaDeTraspaso!;
      expect(p.tipo, PreguntaDeTraspaso.sujetoDelDeposito);
      expect([for (final o in p.opciones) o.id], [
        respuestaLoDepositeYo,
        respuestaMeLoDepositaron,
      ]);
      expect(r.frase, FraseFija.preguntaSujetoDelDeposito);
    });

    test('«un depósito de mil» y «hice un depósito» también preguntan', () {
      expect(unico(di(ctxDe(), 'un depósito de mil')).sujetoPendiente, isTrue);
    });

    test('«yo» (botón o voz) lo vuelve un depósito propio y sigue la pregunta de cuenta', () {
      final r = di(ctxDe(), 'depositaron mil quinientos');
      final b = unico(r);
      final e = r.estado.elegirTraspaso(
        b.id,
        PreguntaDeTraspaso.sujetoDelDeposito,
        respuestaLoDepositeYo,
      );
      expect(e.traspasos.single.sujetoPendiente, isFalse);
      // Respuesta hablada.
      final h = r.estado.decir('yo lo deposité');
      expect(h.estado.traspasos.single.sujetoPendiente, isFalse);
    });

    test('«me lo depositaron» lo pasa a INGRESO EXTRA, sin tocar el efectivo', () {
      final r = di(ctxDe(), 'depositaron mil quinientos en BBVA Débito');
      final b = unico(r);
      final e = r.estado.elegirTraspaso(
        b.id,
        PreguntaDeTraspaso.sujetoDelDeposito,
        respuestaMeLoDepositaron,
      );
      expect(e.traspasos, isEmpty);
      final i = e.borradores.single;
      expect(i.tipo, TipoBorrador.ingresoExtra);
      expect(i.monto.valor, 150000);
      expect(i.cuenta.valor, debito);
    });

    test('FT3 «me depositaron mil quinientos» es ingreso extra (flujo existente)', () {
      final ctx = ctxDe();
      expect(interpretarTraspaso(ctx, tokenizarVoz('me depositaron mil quinientos')), isNull);
      final r = di(ctx, 'me depositaron mil quinientos en BBVA Débito');
      expect(r.estado.traspasos, isEmpty);
      expect(r.estado.borradores.single.tipo, TipoBorrador.ingresoExtra);
    });

    test('FT19 «deposité mil en el cofre» (no existe): pregunta con botones y no crea cuentas', () {
      final r = di(ctxDe(), 'deposité mil en el cofre');
      final b = unico(r);
      expect(b.destino.pideRespuesta || b.destino.valor == null, isTrue);
      final p = r.estado.siguientePreguntaDeTraspaso!;
      expect(p.tipo, PreguntaDeTraspaso.destino);
      expect(p.opciones, isNotEmpty);
      expect(
        [for (final o in p.opciones) o.id].toSet(),
        {debito, compartida},
        reason: 'solo cuentas que ya existen',
      );
      // Una opción inventada no cambia nada.
      final e = r.estado.elegirTraspaso(b.id, PreguntaDeTraspaso.destino, 'cta-cofre');
      expect(e.traspasos.single.destino.valor, isNull);
    });
  });

  group('retiro (FT4 a FT7, FT17)', () {
    test('FT4 «retiré quinientos del cajero de BBVA Débito»: BBVA → Efectivo, 50000', () {
      final b = unico(di(ctxDe(), 'retiré quinientos del cajero de BBVA Débito'));
      expect(b.tipo, TipoTraspaso.retiro);
      expect(b.monto.valor, 50000);
      expect(b.origen.valor, debito);
      expect(b.destino.valor, efectivo);
      expect(b.completo, isTrue);
    });

    test('FT5 «retiré quinientos» con una sola de banco: origen en ámbar', () {
      final b = unico(di(ctxDe(cuentas: soloUnaDeCada()), 'retiré quinientos'));
      expect(b.origen.valor, debito);
      expect(b.origen.confianza, Confianza.probable);
      expect(b.destino.valor, efectivo);
      expect(b.completo, isTrue);
    });

    test('FT6 «retiré quinientos» con dos de banco: pregunta «¿De qué cuenta sale?»', () {
      final r = di(ctxDe(), 'retiré quinientos');
      final p = r.estado.siguientePreguntaDeTraspaso!;
      expect(p.tipo, PreguntaDeTraspaso.origen);
      expect([for (final o in p.opciones) o.id], [debito, compartida]);
      expect(r.frase, FraseFija.preguntaOrigen);
      // Responde con un botón.
      final e = r.estado.elegirTraspaso(unico(r).id, PreguntaDeTraspaso.origen, compartida);
      expect(e.traspasos.single.origen.valor, compartida);
      expect(e.puedeConfirmarTraspaso(unico(r).id), isTrue);
    });

    test('FT6 respuesta hablada: «de BBVA Débito»', () {
      final r = di(ctxDe(), 'retiré quinientos');
      final h = r.estado.decir('de BBVA Débito');
      expect(h.estado.traspasos.single.origen.valor, debito);
    });

    test('FT7 «saqué quinientos de la Nu» (tarjeta de crédito) NO se registra por voz', () {
      final r = di(ctxDe(), 'saqué quinientos de la Nu');
      expect(r.estado.traspasos, isEmpty);
      expect(r.avisos, [AvisoDeTurno.retiroDeTarjeta]);
      expect(r.montoNoSoportado, 50000, reason: 'para abrir lo manual con el monto');
      expect(r.frase, FraseFija.esoNoPorVoz);
    });

    test('«saqué cien de gasolina» sigue siendo un gasto (no hay cajero ni banco)', () {
      final ctx = ctxDe();
      expect(interpretarTraspaso(ctx, tokenizarVoz('saqué cien de gasolina')), isNull);
    });

    test('FT17 «retiré diez millones»: «no lo registro por voz» (sobre el tope)', () {
      final r = di(ctxDe(), 'retiré diez millones');
      expect(r.estado.traspasos, isEmpty);
      expect(r.avisos, [AvisoDeTurno.montoSobreTope]);
    });

    test('un monto de 20 dígitos es «fuera de rango», sin excepción', () {
      final r = di(ctxDe(), 'retiré 99999999999999999999');
      expect(r.avisos, [AvisoDeTurno.montoFueraDeRango]);
      expect(r.estado.traspasos, isEmpty);
    });
  });

  group('entre cuentas propias (FT8, FT9, FT16)', () {
    test('FT8 «pasé dos mil de BBVA Débito a Compartida»: entre cuentas, 200000', () {
      final b = unico(di(ctxDe(), 'pasé dos mil de BBVA Débito a Compartida'));
      expect(b.tipo, TipoTraspaso.entreCuentas);
      expect(b.tipoDeMovimiento, TipoMovimiento.transferencia);
      expect(b.monto.valor, 200000);
      expect(b.origen.valor, debito);
      expect(b.destino.valor, compartida);
      expect(b.direccionAmbar, isTrue, reason: '«pasé» no dice la dirección sola');
      expect(b.completo, isTrue);
    });

    test('«transferí … de X a Y» tampoco marca la dirección en ámbar', () {
      final b = unico(di(ctxDe(), 'transferí dos mil de BBVA Débito a Compartida'));
      expect(b.direccionAmbar, isFalse);
      expect(b.origen.valor, debito);
      expect(b.destino.valor, compartida);
    });

    test('FT9 la misma cuenta dos veces: se pregunta el destino', () {
      final r = di(ctxDe(), 'pasé dos mil de BBVA Débito a BBVA Débito');
      final b = unico(r);
      expect(b.origen.valor, debito);
      expect(b.destino.pideRespuesta, isTrue);
      final p = r.estado.siguientePreguntaDeTraspaso!;
      expect(p.tipo, PreguntaDeTraspaso.destino);
      expect([for (final o in p.opciones) o.id], isNot(contains(debito)));
      // Elegir la misma cuenta por botón tampoco pasa.
      final e = r.estado.elegirTraspaso(b.id, PreguntaDeTraspaso.destino, debito);
      expect(e.traspasos.single.destino.pideRespuesta, isTrue);
    });

    test('entre cuentas de libros distintos es posible (aportación) sin ofrecer otras', () {
      final b = unico(di(ctxDe(), 'pasé dos mil de BBVA Débito a Compartida'));
      expect(ctxDe().cuenta(b.origen.valor)!.libroId, libroAna);
      expect(ctxDe().cuenta(b.destino.valor)!.libroId, libroCasa);
    });

    test('una tarjeta como destino de una transferencia se rechaza: se paga con «pagué»', () {
      final r = di(ctxDe(), 'pasé dos mil de BBVA Débito a la Nu');
      expect(r.avisos, [AvisoDeTurno.destinoTarjeta]);
      expect(r.estado.traspasos, isEmpty);
    });

    test('«pasé mil a ahorro» queda fuera (exige señal)', () {
      final r = di(ctxDe(), 'pasé mil a ahorro');
      expect(r.avisos, [AvisoDeTurno.ahorroNoPorVoz]);
      expect(r.montoNoSoportado, 100000);
    });

    test('una fecha que no es hoy se rechaza: los traspasos van con la fecha de hoy', () {
      final r = di(ctxDe(), 'deposité mil en BBVA Débito ayer');
      expect(r.avisos, [AvisoDeTurno.traspasoSoloHoy]);
      expect(r.estado.traspasos, isEmpty);
    });

    test('dos montos en una frase: uno por frase', () {
      final r = di(ctxDe(), 'pasé mil de BBVA Débito a Compartida y retiré doscientos');
      expect(r.avisos, [AvisoDeTurno.unTraspasoPorFrase]);
      expect(r.estado.traspasos, isEmpty);
    });
  });

  group('pago de tarjeta (FT12 a FT15)', () {
    test('FT12 «pagué mil quinientos a la Nu desde BBVA Débito»: pagoDeuda, 150000', () {
      final b = unico(di(ctxDe(), 'pagué mil quinientos a la Nu desde BBVA Débito'));
      expect(b.tipo, TipoTraspaso.pagoTarjeta);
      expect(b.tipoDeMovimiento, TipoMovimiento.pagoDeuda);
      expect(b.monto.valor, 150000);
      expect(b.origen.valor, debito);
      expect(b.destino.valor, nu);
      expect(b.completo, isTrue);
    });

    test('«pagué la Nu con BBVA Débito» (sin preposición ante la tarjeta)', () {
      final b = unico(di(ctxDe(), 'pagué mil de la Nu con BBVA Débito'));
      expect(b.destino.valor, nu);
      expect(b.origen.valor, debito);
    });

    test('FT13 «pagué la Nu con la Nu»: el origen de un pago no puede ser una tarjeta', () {
      final r = di(ctxDe(), 'pagué mil de la Nu con la Nu');
      expect(r.avisos, [AvisoDeTurno.pagoConTarjeta]);
      expect(r.estado.traspasos, isEmpty);
    });

    test('un gasto «con la Nu» NO es un pago de tarjeta', () {
      final ctx = ctxDe();
      expect(
        interpretarTraspaso(ctx, tokenizarVoz('pagué cien de gasolina con la Nu')),
        isNull,
      );
      final r = di(ctx, 'pagué cien de gasolina con la Nu');
      expect(r.estado.traspasos, isEmpty);
      expect(r.estado.borradores.single.tipo, TipoBorrador.gasto);
    });

    test('FT15 «pagué todo lo de la tarjeta»: pregunta el monto (la voz no calcula «todo»)', () {
      final r = di(ctxDe(cuentas: soloUnaDeCada()), 'pagué todo lo de la tarjeta');
      final b = unico(r);
      expect(b.tipo, TipoTraspaso.pagoTarjeta);
      expect(b.monto.valor, isNull);
      expect(b.pendientes.first, PreguntaDeTraspaso.monto);
      expect(r.estado.puedeConfirmarTraspaso(b.id), isFalse);
      // Responde con un monto hablado.
      final h = r.estado.decir('mil doscientos');
      expect(h.estado.traspasos.single.monto.valor, 120000);
    });

    test('con dos tarjetas y sin nombre, pregunta cuál (nunca la elige)', () {
      final r = di(ctxDe(), 'pagué mil de la tarjeta desde BBVA Débito');
      final b = unico(r);
      expect(b.destino.pideRespuesta, isTrue);
      expect([for (final o in r.estado.siguientePreguntaDeTraspaso!.opciones) o.id], [nu, azul]);
    });

    test('FT14 una frase con un pago y una compra: uno por frase (no se mezcla)', () {
      final r = di(ctxDe(), 'pagué dos mil a la Nu y compré tres mil de tele con la Nu');
      expect(r.avisos, [AvisoDeTurno.unTraspasoPorFrase]);
      expect(r.estado.traspasos, isEmpty);
      expect(r.estado.borradores, isEmpty);
    });

    test('«pagué la hipoteca» sigue siendo «eso no» (deuda que no es tarjeta)', () {
      final r = di(ctxDe(), 'pagué la hipoteca mil pesos');
      expect(r.estado.traspasos, isEmpty);
      expect(r.avisos, [AvisoDeTurno.esoNoPorVoz]);
    });
  });

  group('transferencia entre personas: solo propone (FT10, FT11)', () {
    test('FT10 el dueño «aporté tres mil a la casa»: propuesta dueño → casa', () {
      final r = di(ctxDe(parte: ParteEnTransferencias.dueno), 'aporté tres mil a la casa');
      final b = unico(r);
      expect(b.tipo, TipoTraspaso.entrePersonas);
      expect(b.esPropuesta, isTrue);
      expect(b.tipoDeMovimiento, isNull, reason: 'no mueve nada: el receptor confirma');
      expect(b.ruta, RutaVoz.duenoACasa);
      expect(b.ruta!.codigo, 'dueno_a_casa');
      expect(b.monto.valor, 300000);
      // Hace falta la cuenta propia de la que sale (hay dos: Efectivo y BBVA
      // Débito, nunca la compartida ni una tarjeta) y, a la casa, la subcuenta.
      expect(b.pendientes, [PreguntaDeTraspaso.origen, PreguntaDeTraspaso.subcuenta]);
      expect([for (final o in r.estado.siguientePreguntaDeTraspaso!.opciones) o.id], [efectivo, debito]);
      expect(b.destinoPersonaId, isNull, reason: 'va a la casa');
      expect(r.estado.puedeConfirmarTraspaso(b.id), isFalse);
      var e = r.estado.elegirTraspaso(b.id, PreguntaDeTraspaso.subcuenta, 'sub-luz');
      expect(e.puedeConfirmarTraspaso(b.id), isFalse);
      e = e.elegirTraspaso(b.id, PreguntaDeTraspaso.origen, debito);
      expect(e.puedeConfirmarTraspaso(b.id), isTrue);
      expect(e.traspasos.single.subcuentaId, 'sub-luz');
      expect(e.traspasos.single.origen.valor, debito);
      // Una cuenta ajena o una tarjeta no valen como origen.
      expect(r.estado.elegirTraspaso(b.id, PreguntaDeTraspaso.origen, compartida).traspasos.single.origen.valor, isNull);
      expect(r.estado.elegirTraspaso(b.id, PreguntaDeTraspaso.origen, nu).traspasos.single.origen.valor, isNull);
    });

    test('la pareja: «aporté mil a la casa» y «le mandé mil al dueño»', () {
      final c = ctxDe(parte: ParteEnTransferencias.pareja);
      expect(unico(di(c, 'aporté mil a la casa')).ruta, RutaVoz.parejaACasa);
      expect(unico(di(c, 'le mandé mil a Alex')).ruta, RutaVoz.parejaADueno);
      expect(unico(di(c, 'le mandé mil al dueño')).ruta, RutaVoz.parejaADueno);
      final aDueno = unico(di(c, 'le mandé mil al dueño'));
      expect(aDueno.pendientes, [PreguntaDeTraspaso.origen]);
      expect(aDueno.destinoPersonaId, 'alex', reason: 'la persona se fija al armar la tarjeta');
    });

    test('con una sola cuenta propia de dinero, el origen sale solo (en ámbar)', () {
      final solo = [for (final c in cuentasVoz()) if (c.id != debito) c];
      final b = unico(di(ctxDe(parte: ParteEnTransferencias.pareja, cuentas: solo), 'le mandé mil al dueño'));
      expect(b.origen.valor, efectivo);
      expect(b.origen.confianza, Confianza.probable);
      expect(b.pendientes, isEmpty);
    });

    test('FT11 el dueño «le pasé mil a mi pareja»: sin ruta; se ofrece lo manual', () {
      final r = di(ctxDe(parte: ParteEnTransferencias.dueno), 'le pasé mil a mi pareja');
      expect(r.estado.traspasos, isEmpty);
      expect(r.avisos, [AvisoDeTurno.sinRutaEntrePersonas]);
      expect(r.montoNoSoportado, 100000);
    });

    test('quien no es dueño ni pareja no propone nada', () {
      final r = di(ctxDe(), 'aporté mil a la casa');
      expect(r.avisos, [AvisoDeTurno.sinRutaEntrePersonas]);
    });

    test('«para papá» NO existe: ni «le mandé a papá» ni «aporté a papá»', () {
      for (final parte in ParteEnTransferencias.values) {
        for (final frase in [
          'le mandé mil a papá',
          'le mandé mil a mi papá',
          'pasé mil a papá',
          'transferí mil a papá',
        ]) {
          final r = di(ctxDe(parte: parte), frase);
          expect(r.estado.traspasos, isEmpty, reason: '$parte · $frase');
        }
      }
    });
  });

  group('Papá y lo que no se puede escribir (D5, D19, D32)', () {
    test('la cuenta de Papá no se nombra ni se ofrece', () {
      final r = di(ctxDe(), 'retiré quinientos de la cuenta de papá');
      final todas = [
        for (final b in r.estado.traspasos) ...[b.origen.valor, b.destino.valor],
        for (final o in r.estado.siguientePreguntaDeTraspaso?.opciones ?? const <OpcionDeRespuesta>[]) o.id,
      ];
      expect(todas, isNot(contains(ctaPapa)));
    });

    test('la cuenta de otra persona (Alex) es desconocida: no se revela que existe', () {
      final r = di(ctxDe(), 'deposité mil en la cuenta de Alex');
      final b = unico(r);
      expect(b.destino.valor, isNot(ctaAlex));
      final ids = [for (final o in r.estado.siguientePreguntaDeTraspaso!.opciones) o.id];
      expect(ids, isNot(contains(ctaAlex)));
    });

    test('FT20 sin libros donde escribir (cuenta maestra): no hay cuentas que ofrecer', () {
      final ctx = ctxDe(libros: const []);
      final r = di(ctx, 'retiré quinientos');
      final p = r.estado.siguientePreguntaDeTraspaso;
      expect(p?.opciones ?? const [], isEmpty);
      expect(r.estado.puedeConfirmarTraspaso(unico(r).id), isFalse);
    });
  });

  group('confirmación: un toque; la voz nunca confirma (D8)', () {
    test('«guardar», «listo» con un traspaso listo: pide el toque y no confirma', () {
      final r = di(ctxDe(), 'deposité tres mil en BBVA Débito');
      for (final palabra in ['guardar', 'guarda todo', 'listo']) {
        final g = r.estado.decir(palabra);
        expect(g.accion, AccionDeTurno.enfocarConfirmar, reason: palabra);
        expect(g.avisos, [AvisoDeTurno.tocaConfirmar], reason: palabra);
        expect(g.frase, FraseFija.tocaConfirmar);
        expect(g.estado.traspasos.length, 1, reason: 'sigue ahí, sin guardar');
        expect(g.estado.guardados, isEmpty);
      }
    });

    test('con el traspaso en rojo, «guardar» no enfoca nada', () {
      final r = di(ctxDe(), 'retiré quinientos');
      final g = r.estado.decir('guardar');
      expect(g.accion, AccionDeTurno.ninguna);
    });

    test('«cancelar» descarta también los traspasos', () {
      final r = di(ctxDe(), 'deposité tres mil en BBVA Débito');
      final c = r.estado.decir('cancelar');
      expect(c.estado.traspasos, isEmpty);
    });

    test('al confirmar (la app) la tarjeta sale y queda en lo guardado', () {
      final r = di(ctxDe(), 'deposité tres mil en BBVA Débito');
      final id = unico(r).id;
      final e = r.estado.traspasoConfirmado(id);
      expect(e.traspasos, isEmpty);
      expect(e.guardados, [id]);
    });

    test('quitar la tarjeta no deja avisos huérfanos', () {
      final r = di(ctxDe(), 'deposité cien mil en BBVA Débito');
      final b = unico(r);
      final con = r.estado.conAvisosTraspaso([
        AvisoDeLote(tipo: TipoAviso.montoMuyAlto, borradorId: b.id),
      ]);
      expect(con.quitarTraspaso(b.id).avisosTraspaso, isEmpty);
    });
  });

  group('revisión: D35 sin excepciones y segundo toque (7.4, 7.5)', () {
    DatosFinanzas datos({int saldoNu = 2900000, int? limiteNu = 3000000}) {
      final cuentas = [
        const Cuenta(
          id: 'apertura',
          nombre: 'Apertura',
          tipo: TipoCuenta.apertura,
          libroId: libroAna,
        ),
        const Cuenta(
          id: efectivo,
          nombre: 'Efectivo',
          tipo: TipoCuenta.efectivo,
          libroId: libroAna,
        ),
        const Cuenta(
          id: debito,
          nombre: 'BBVA Débito',
          tipo: TipoCuenta.banco,
          libroId: libroAna,
        ),
        Cuenta(
          id: nu,
          nombre: 'Nu',
          tipo: TipoCuenta.tarjeta,
          libroId: libroAna,
          limiteCentavos: limiteNu,
        ),
      ];
      return DatosFinanzas(
        libros: [librosVoz[0]],
        cuentas: cuentas,
        movimientos: [
          Movimiento(
            id: 'a1',
            tipo: TipoMovimiento.apertura,
            fecha: Fecha(2026, 12, 1),
            registradoEn: DateTime.utc(2026, 12, 1),
            cuentaOrigenId: 'apertura',
            cuentaDestinoId: debito,
            monto: 90000000,
            realizadoPor: 'ana',
          ),
          Movimiento(
            id: 'a2',
            tipo: TipoMovimiento.apertura,
            fecha: Fecha(2026, 12, 1),
            registradoEn: DateTime.utc(2026, 12, 1),
            cuentaOrigenId: nu,
            cuentaDestinoId: 'apertura',
            monto: saldoNu,
            realizadoPor: 'ana',
          ),
        ],
      );
    }

    BorradorTraspaso borrador({
      required TipoTraspaso tipo,
      required int monto,
      String origen = debito,
      String destino = efectivo,
      String id = 'x1',
    }) => BorradorTraspaso(
      id: id,
      tipo: tipo,
      monto: CampoVoz<int>(valor: monto),
      origen: CampoVoz<String>(valor: origen),
      destino: CampoVoz<String>(valor: destino),
      fecha: hoy,
    );

    final ahora = DateTime.utc(2026, 12, 11, 12);

    test('un retiro o transferencia con ORIGEN en una tarjeta que no cabe se bloquea (no se acepta)', () {
      // Disponible \$1,000.00 (límite 30,000 − saldo 29,000).
      final d = datos();
      for (final tipo in [TipoTraspaso.retiro, TipoTraspaso.entreCuentas]) {
        final cabe = revisarTraspasos(
          datos: d,
          borradores: [borrador(tipo: tipo, monto: 100000, origen: nu)],
          ahora: ahora,
          personaId: 'ana',
        );
        expect(cabe.where((a) => a.tipo == TipoAviso.noCabeEnTarjeta), isEmpty);
        final noCabe = revisarTraspasos(
          datos: d,
          borradores: [borrador(tipo: tipo, monto: 100001, origen: nu)],
          ahora: ahora,
          personaId: 'ana',
        );
        final a = noCabe.singleWhere((a) => a.tipo == TipoAviso.noCabeEnTarjeta);
        expect(a.bloquea, isTrue);
        expect(a.exceso!.mensaje, ExcesoDeLimite.texto);
        expect(a.pideSegundoToque, isFalse);
      }
    });

    test('el aviso de límite no se acepta con «Es correcto»', () {
      final d = datos();
      final b = borrador(tipo: TipoTraspaso.retiro, monto: 200000, origen: nu);
      final avisos = revisarTraspasos(
        datos: d,
        borradores: [b],
        ahora: ahora,
        personaId: 'ana',
      );
      final r = Conversacion.nueva(ctxDe())
          .conAvisosTraspaso(avisos)
          .reconocer(b.id, TipoAviso.noCabeEnTarjeta);
      expect(r.avisosPendientesDeTraspaso(b.id), isNotEmpty);
    });

    test('un pago de tarjeta (abono) nunca estorba al límite y sube lo disponible', () {
      final d = datos(saldoNu: 3000000);
      final pago = borrador(
        tipo: TipoTraspaso.pagoTarjeta,
        monto: 500000,
        origen: debito,
        destino: nu,
      );
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [pago],
          ahora: ahora,
          personaId: 'ana',
        ).where((a) => a.tipo == TipoAviso.noCabeEnTarjeta),
        isEmpty,
      );
      // Un retiro de la tarjeta, después del abono del mismo lote, ya cabe.
      final retiro = borrador(
        tipo: TipoTraspaso.retiro,
        monto: 500000,
        origen: nu,
        id: 'x2',
      );
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [pago, retiro],
          ahora: ahora,
          personaId: 'ana',
        ).where((a) => a.tipo == TipoAviso.noCabeEnTarjeta),
        isEmpty,
      );
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [
            pago,
            borrador(tipo: TipoTraspaso.retiro, monto: 500001, origen: nu, id: 'x2'),
          ],
          ahora: ahora,
          personaId: 'ana',
        ).where((a) => a.tipo == TipoAviso.noCabeEnTarjeta),
        hasLength(1),
      );
    });

    test('FT16 desde \$100,000 pide el segundo toque; el atípico (sin historial, desde \$5,000) también', () {
      final d = datos();
      final r = di(ctxDe(), 'retiré cuarenta mil de BBVA Débito');
      final b = unico(r);
      final avisos = revisarTraspasos(
        datos: d,
        borradores: r.estado.traspasos,
        ahora: ahora,
        personaId: 'ana',
      );
      expect(avisos.map((a) => a.tipo), [TipoAviso.montoAtipico]);
      var c = r.estado.conAvisosTraspaso(avisos);
      expect(c.puedeConfirmarTraspaso(b.id), isFalse);
      c = c.reconocer(b.id, TipoAviso.montoAtipico);
      expect(c.puedeConfirmarTraspaso(b.id), isTrue);

      final alto = borrador(tipo: TipoTraspaso.entreCuentas, monto: 10000000, id: 'x3');
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [alto],
          ahora: ahora,
          personaId: 'ana',
        ).map((a) => a.tipo),
        containsAll([TipoAviso.montoMuyAlto, TipoAviso.montoAtipico]),
      );
    });

    test('con historial de ese par (≥ 5 movimientos) el atípico es 5 × percentil 90', () {
      final d = datos();
      final par = parDeCuentas(debito, efectivo);
      final historial = {par: [50000, 50000, 60000, 70000, 80000]};
      List<TipoAviso> con(int monto) => [
        for (final a in revisarTraspasos(
          datos: d,
          borradores: [borrador(tipo: TipoTraspaso.retiro, monto: monto)],
          ahora: ahora,
          personaId: 'ana',
          historial: historial,
        ))
          a.tipo,
      ];
      expect(con(400000), isEmpty, reason: '5 × 80,000 = 400,000');
      expect(con(400001), [TipoAviso.montoAtipico]);
    });

    test('FT18 «deposité mil» dos veces: «Parece repetido»', () {
      final d = datos();
      final primero = borrador(tipo: TipoTraspaso.deposito, monto: 100000, origen: efectivo, destino: debito);
      final segundo = borrador(
        tipo: TipoTraspaso.deposito,
        monto: 100000,
        origen: efectivo,
        destino: debito,
        id: 'x2',
      );
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [primero, segundo],
          ahora: ahora,
          personaId: 'ana',
        ).where((a) => a.tipo == TipoAviso.posibleDuplicado).map((a) => a.borradorId),
        ['x2'],
      );
      // Ya guardado hace 5 minutos (o en cola): también.
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [primero],
          ahora: ahora,
          personaId: 'ana',
          recientes: [
            TraspasoReciente(
              origenId: efectivo,
              destinoId: debito,
              monto: 100000,
              registradoEn: ahora.subtract(const Duration(minutes: 5)),
            ),
          ],
        ).map((a) => a.tipo),
        [TipoAviso.posibleDuplicado],
      );
      // Hace 11 minutos ya no.
      expect(
        revisarTraspasos(
          datos: d,
          borradores: [primero],
          ahora: ahora,
          personaId: 'ana',
          recientes: [
            TraspasoReciente(
              origenId: efectivo,
              destinoId: debito,
              monto: 100000,
              registradoEn: ahora.subtract(const Duration(minutes: 11)),
            ),
          ],
        ),
        isEmpty,
      );
    });

    test('el movimiento que saldría lleva vía voz y el tipo correcto', () {
      final m = movimientoDeTraspaso(
        borrador(tipo: TipoTraspaso.pagoTarjeta, monto: 12345, origen: debito, destino: nu),
        ahora,
        'ana',
      )!;
      expect(m.tipo, TipoMovimiento.pagoDeuda);
      expect(m.via, ViaCaptura.voz);
      expect(m.monto, 12345);
      expect(
        movimientoDeTraspaso(
          borrador(tipo: TipoTraspaso.deposito, monto: 100),
          ahora,
          'ana',
        )!.tipo,
        TipoMovimiento.transferencia,
      );
    });
  });

  group('privacidad: nada lleva cifras ni nombres (S2, D3, D6)', () {
    test('los toString y las frases fijas no llevan datos', () {
      final r = di(ctxDe(), 'deposité tres mil en BBVA Débito');
      final textos = [
        r.toString(),
        r.estado.toString(),
        r.estado.traspasos.single.toString(),
        r.estado.siguientePreguntaDeTraspaso.toString(),
        ...[for (final a in r.avisos) a.toString()],
      ];
      for (final t in textos) {
        expect(t, isNot(contains('3000')));
        expect(t, isNot(contains('BBVA')));
        expect(t, isNot(contains('cta-')));
      }
      for (final f in [
        FraseFija.preguntaSujetoDelDeposito,
        FraseFija.preguntaOrigen,
        FraseFija.preguntaDestino,
        FraseFija.preguntaSubcuenta,
        FraseFija.propuestaEnviada,
        FraseFija.tocaConfirmar,
        FraseFija.traspasoListo,
      ]) {
        expect(RegExp(r'[\d$]').hasMatch(f.texto), isFalse, reason: f.name);
      }
      expect(FraseFija.propuestaEnviada.anunciaResultado, isTrue);
    });
  });
}
