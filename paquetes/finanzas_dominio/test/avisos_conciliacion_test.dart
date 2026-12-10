// La alerta de «fuera del estado» y de la línea que el banco cobró y no está
// capturada (E3; criterios CE17 a CE20 de
// docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md y decisión P-C3 del
// dueño). Frase fija, sin cifras. Datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_conciliacion.dart';

List<String> _claves(List<AvisoDeConciliacion> a) => [
  for (final x in a) x.clave,
];

List<AvisoDeConciliacion> _aviso(
  Fecha hoy, {
  Fecha? conciliadoEl,
  int fuera = 1,
  int lineas = 0,
  bool confiable = true,
}) => avisosDeConciliacion(
  deudaId: deudaId,
  corte: corte,
  limitePago: limitePago,
  hoy: hoy,
  conciliadoEl: conciliadoEl,
  fueraSinResolver: fuera,
  lineasSinCapturar: lineas,
  confiable: confiable,
);

void main() {
  final conc = Fecha(2027, 1, 16);

  group('CE17 · cuándo avisa', () {
    test('conciliado el 16/ene (L = 03/feb) con algo fuera: un aviso', () {
      expect(_claves(_aviso(Fecha(2027, 1, 16), conciliadoEl: conc)), [
        'fuera_ec:$deudaId:2027-01-14:1',
      ]);
      expect(_claves(_aviso(Fecha(2027, 1, 25), conciliadoEl: conc)), [
        'fuera_ec:$deudaId:2027-01-14:1',
      ]);
    });

    test('el 31/ene (L − 3) un recordatorio si sigue abierta', () {
      expect(
        _claves(_aviso(Fecha(2027, 1, 30), conciliadoEl: conc)),
        hasLength(1),
      );
      expect(_claves(_aviso(Fecha(2027, 1, 31), conciliadoEl: conc)), [
        'fuera_ec:$deudaId:2027-01-14:1',
        'fuera_ec:$deudaId:2027-01-14:2',
      ]);
      // Si ya se resolvió todo, no hay recordatorio.
      expect(_aviso(Fecha(2027, 1, 31), conciliadoEl: conc, fuera: 0), isEmpty);
    });

    test('ninguno el 03/feb ni después', () {
      expect(_aviso(Fecha(2027, 2, 2), conciliadoEl: conc), isNotEmpty);
      expect(_aviso(Fecha(2027, 2, 3), conciliadoEl: conc), isEmpty);
      expect(_aviso(Fecha(2027, 2, 10), conciliadoEl: conc), isEmpty);
    });

    test('conciliado el 05/feb: sin aviso al teléfono (solo la insignia)', () {
      expect(
        _aviso(Fecha(2027, 2, 5), conciliadoEl: Fecha(2027, 2, 5)),
        isEmpty,
      );
    });

    test('sin conciliación no pasa nada, ni mientras hoy ≤ corte', () {
      expect(_aviso(Fecha(2027, 1, 20)), isEmpty);
      expect(
        _aviso(Fecha(2027, 1, 14), conciliadoEl: Fecha(2027, 1, 14)),
        isEmpty,
      );
    });

    test('conciliar dentro de los 3 días antes del límite da solo el aviso, sin recordatorio extra', () {
      expect(
        _claves(_aviso(Fecha(2027, 2, 1), conciliadoEl: Fecha(2027, 2, 1))),
        ['fuera_ec:$deudaId:2027-01-14:1'],
      );
    });
  });

  group('CE18 · un aviso por tarjeta y corte', () {
    test(
      'con tres movimientos fuera, un solo aviso; la clave impide repetirlo',
      () {
        final a = _aviso(Fecha(2027, 1, 20), conciliadoEl: conc, fuera: 3);
        expect(a, hasLength(1));
        final otra = _aviso(Fecha(2027, 1, 21), conciliadoEl: conc, fuera: 3);
        expect(otra.single.clave, a.single.clave);
      },
    );

    test('la clave cumple el formato del servidor', () {
      final c = _aviso(Fecha(2027, 1, 20), conciliadoEl: conc).single.clave;
      expect(RegExp(r'^[a-z0-9_:.\-]{1,120}$').hasMatch(c), isTrue);
    });
  });

  group('P-C3 · la línea que el banco cobró y no está capturada', () {
    test('llega al teléfono con su propia clave y frase', () {
      final a = _aviso(
        Fecha(2027, 1, 20),
        conciliadoEl: conc,
        fuera: 0,
        lineas: 2,
      );
      expect(_claves(a), ['falta_ec:$deudaId:2027-01-14:1']);
      expect(a.single.tipo, TipoAvisoConciliacion.lineaSinCapturar);
      expect(a.single.frase, fraseAvisoLineaSinCapturar);
    });

    test(
      'con ambos casos hay un aviso de cada tipo, con las mismas ventanas',
      () {
        final a = _aviso(
          Fecha(2027, 1, 31),
          conciliadoEl: conc,
          fuera: 1,
          lineas: 1,
        );
        expect(_claves(a).toSet(), {
          'fuera_ec:$deudaId:2027-01-14:1',
          'fuera_ec:$deudaId:2027-01-14:2',
          'falta_ec:$deudaId:2027-01-14:1',
          'falta_ec:$deudaId:2027-01-14:2',
        });
        expect(
          _aviso(Fecha(2027, 2, 3), conciliadoEl: conc, fuera: 1, lineas: 1),
          isEmpty,
        );
      },
    );

    test(
      'una conciliación que no parece confiable tampoco avisa de líneas',
      () {
        expect(
          _aviso(
            Fecha(2027, 1, 20),
            conciliadoEl: conc,
            fuera: 0,
            lineas: 3,
            confiable: false,
          ),
          isEmpty,
        );
      },
    );

    test('nace de conciliar con las líneas: las líneas no se guardan, solo cuántas faltan', () {
      final movs = comparablesDelEscenario();
      final lineas = lineasDelEscenario();
      final d = datos(
        extra: comprasDelEscenario(),
        estados: [estadoDe('ec-1', corte, limite: limitePago, lde: 650000)],
      );
      final lista = listaManualDeCorte(
        d,
        deudaId,
        corte,
        hoy: Fecha(2027, 1, 16),
      );
      final r =
          emparejarEstadoDeCuenta(
            corte: corte,
            desde: corteAnterior,
            movimientos: movs,
            lineas: lineas,
          ).rechazarPosible(
            'L6',
            fechaDelMovimiento: Fecha(2027, 1, 7),
            corte: corte,
          );
      final c = conciliarConEmparejamiento(
        lista: lista,
        resultado: r,
        libroId: libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16, 10),
        idVinculo: idVinculoDePrueba,
        idCorte: 'corte-pdf',
      );
      expect(c.corte.via, ViaConciliacion.pdf);
      expect(c.corte.lineasSinCapturar, 2); // 130.00 y la línea de 575.00
      final por = {for (final v in c.vinculos) v.movimientoId: v};
      expect(por['L1']!.como, ComoVinculo.exacto);
      expect(por['L5']!.como, ComoVinculo.tolerancia);
      expect(por['L4']!.resultado, ResultadoVinculo.fuera);
      expect(por['L4']!.como, ComoVinculo.sinPareja);
      expect(por['L7']!.resultado, ResultadoVinculo.enEspera);
      // Lo único que se guarda de la línea: cuántas faltan. Ningún importe ni
      // texto en vínculos ni en el resumen.
      final despues = d.copiar(
        vinculosEstadoCuenta: c.vinculos,
        cortesConciliados: [c.corte],
      );
      final pendientes = avisosPendientesDeLaTarjeta(
        despues,
        deudaId,
        hoy: Fecha(2027, 1, 20),
      );
      expect(_claves(pendientes).toSet(), {
        'fuera_ec:$deudaId:2027-01-14:1', // L4
        'falta_ec:$deudaId:2027-01-14:1', // líneas sin capturar
      });
    });
  });

  group('CE19 · texto sin cifras', () {
    test('las frases son fijas y no llevan dígitos, \$, comercios ni el nombre de la tarjeta', () {
      for (final t in TipoAvisoConciliacion.values) {
        final f = t.frase;
        expect(RegExp(r'[0-9]').hasMatch(f), isFalse, reason: f);
        expect(f.contains(r'$'), isFalse, reason: f);
        expect(f.toLowerCase().contains('ejemplo'), isFalse, reason: f);
        expect(f.toLowerCase().contains('terminación'), isFalse, reason: f);
        expect(f.startsWith('Revisa tu tarjeta'), isTrue, reason: f);
      }
      expect(
        fraseAvisoMovimientoFuera,
        'Revisa tu tarjeta: hay movimientos que registraste y no salen en el '
        'estado de cuenta.',
      );
    });

    test('los tipos del catálogo son importantes, discretos y no críticos', () {
      for (final t in [
        TipoAlerta.movimientoFueraDeEstado,
        TipoAlerta.lineaSinCapturar,
      ]) {
        expect(t.nivel, NivelAlerta.importante);
        expect(t.esCritica, isFalse);
        expect(TextoAviso.esDiscreto(t.titulo), isTrue, reason: t.titulo);
        expect(TipoAlerta.deClave(t.clave), t);
        // P-C6 (respuesta del dueño, 10/dic/2026): llegaba solo a quien
        // registró el movimiento (`quienRegistro`); ahora llega a TODOS los que
        // escriben en el libro de la tarjeta. Esta es la única aserción previa
        // que cambia: fijaba el comportamiento anterior, que el dueño revocó.
        expect(t.destino, DestinoAlerta.quienesEscribenEnElLibro);
        expect(t.destino, isNot(DestinoAlerta.quienRegistro));
      }
      expect(
        {for (final t in TipoAvisoConciliacion.values) t.tipoDeAlerta},
        {'movimiento_fuera_de_estado', 'linea_sin_capturar'},
      );
    });

    test(
      'el aviso y el vínculo no tienen dónde guardar cifras ni comercios',
      () {
        // La clave solo lleva ids y fechas: nunca importes ni nombres.
        final a = _aviso(
          Fecha(2027, 1, 20),
          conciliadoEl: conc,
          fuera: 3,
          lineas: 1,
        );
        for (final x in a) {
          expect(x.clave.contains('tarjeta de ejemplo'), isFalse);
          expect(x.clave.startsWith(RegExp(r'(fuera|falta)_ec:')), isTrue);
        }
      },
    );
  });

  group('CE20 · resolver', () {
    final fuera = SituacionDeMovimiento(
      comparable: MovimientoComparable(
        id: 'm1',
        fecha: Fecha(2027, 1, 5),
        tipo: TipoComparable.compra,
        monto: 40000,
        registradoEn: DateTime.utc(2027, 1, 5),
      ),
      estado: EstadoConciliacion.fuera,
      vinculo: VinculoEstadoCuenta(
        id: 'v-fuera',
        libroId: libroId,
        deudaId: deudaId,
        fechaCorte: corte,
        movimientoId: 'm1',
        resultado: ResultadoVinculo.fuera,
        como: ComoVinculo.marcadoPorPersona,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16),
      ),
      corte: corte,
    );

    VinculoEstadoCuenta resolver(
      SalidaDeAlerta s, {
      String? nota,
      SituacionDeMovimiento? sit,
      Iterable<VinculoEstadoCuenta> previos = const [],
    }) => vinculoDeResolucion(
      situacion: sit ?? fuera,
      salida: s,
      corte: corte,
      libroId: libroId,
      deudaId: deudaId,
      vinculosDeLaTarjeta: previos,
      registradoPor: 'ana',
      registradoEn: DateTime.utc(2027, 1, 20),
      idVinculo: idVinculoDePrueba,
      nota: nota,
    );

    test('ya apareció → conciliado (ya_aparecio)', () {
      final v = resolver(SalidaDeAlerta.yaAparecio);
      expect(v.resultado, ResultadoVinculo.conciliado);
      expect(v.como, ComoVinculo.yaAparecio);
      expect(v.masRecienteQue(fuera.vinculo!), isTrue);
    });

    test('revisado, está bien → resuelto con nota opcional de hasta 120', () {
      final v = resolver(
        SalidaDeAlerta.revisadoOk,
        nota: '  Me lo confirmó el banco  ',
      );
      expect(v.resultado, ResultadoVinculo.resuelto);
      expect(v.como, ComoVinculo.revisadoOk);
      expect(v.nota, 'Me lo confirmó el banco');
      expect(resolver(SalidaDeAlerta.revisadoOk).nota, isNull);
      expect(
        resolver(SalidaDeAlerta.revisadoOk, nota: 'x' * 120).nota,
        hasLength(120),
      );
      expect(
        () => resolver(SalidaDeAlerta.revisadoOk, nota: 'x' * 121),
        throwsA(isA<ErrorConciliacion>()),
      );
      // La nota solo viaja con revisado_ok o error_anulado.
      expect(resolver(SalidaDeAlerta.yaAparecio, nota: 'algo').nota, isNull);
    });

    test('error mío y «no es de esta tarjeta» → resuelto (error_anulado)', () {
      for (final s in [
        SalidaDeAlerta.errorMio,
        SalidaDeAlerta.noEsDeEstaTarjeta,
      ]) {
        final v = resolver(s);
        expect(v.resultado, ResultadoVinculo.resuelto);
        expect(v.como, ComoVinculo.errorAnulado);
      }
    });

    test('todavía no → en espera, una sola vez por corte', () {
      final v = resolver(SalidaDeAlerta.todaviaNo);
      expect(v.resultado, ResultadoVinculo.enEspera);
      expect(v.como, ComoVinculo.marcadoPorPersona);
      expect(
        () => resolver(SalidaDeAlerta.todaviaNo, previos: [v]),
        throwsA(isA<ErrorConciliacion>()),
      );
      // Para otro corte sí.
      final otro = vinculoDeResolucion(
        situacion: fuera,
        salida: SalidaDeAlerta.todaviaNo,
        corte: Fecha(2027, 2, 14),
        libroId: libroId,
        deudaId: deudaId,
        vinculosDeLaTarjeta: [v],
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 2, 20),
        idVinculo: idVinculoDePrueba,
      );
      expect(otro.fechaCorte, Fecha(2027, 2, 14));
    });

    test('solo se resuelve lo que está fuera o por revisar', () {
      final ok = SituacionDeMovimiento(
        comparable: fuera.comparable,
        estado: EstadoConciliacion.conciliado,
      );
      expect(sePuedeResolver(ok), isFalse);
      expect(
        () => resolver(SalidaDeAlerta.revisadoOk, sit: ok),
        throwsA(isA<ErrorConciliacion>()),
      );
    });

    test('resolver cierra la alerta y no borra nada del historial', () {
      final base = datos(
        extra: [compra(40000, Fecha(2027, 1, 5), id: 'm1')],
        estados: [estadoDe('ec-1', corte, limite: limitePago, lde: 650000)],
        vinculos: [fuera.vinculo!],
        cortes: [
          CorteConciliado(
            id: 'k',
            libroId: libroId,
            deudaId: deudaId,
            fechaCorte: corte,
            comparables: 1,
            registradoPor: 'ana',
            registradoEn: DateTime.utc(2027, 1, 16),
          ),
        ],
      );
      final hoy = Fecha(2027, 1, 20);
      expect(panoramaDeConciliacion(base, deudaId, hoy: hoy).porRevisar, 1);
      expect(avisosPendientesDeLaTarjeta(base, deudaId, hoy: hoy), isNotEmpty);
      for (final s in [
        SalidaDeAlerta.yaAparecio,
        SalidaDeAlerta.revisadoOk,
        SalidaDeAlerta.errorMio,
      ]) {
        final nuevo = resolver(s);
        final d = base.copiar(
          vinculosEstadoCuenta: [...base.vinculosEstadoCuenta, nuevo],
        );
        expect(d.vinculosEstadoCuenta, hasLength(2)); // el anterior sigue ahí
        expect(panoramaDeConciliacion(d, deudaId, hoy: hoy).porRevisar, 0);
        expect(avisosPendientesDeLaTarjeta(d, deudaId, hoy: hoy), isEmpty);
      }
    });

    test(
      'un movimiento conciliado en un estado posterior cierra solo su alerta',
      () {
        final corte2 = Fecha(2027, 2, 14);
        final d = datos(
          extra: [compra(40000, Fecha(2027, 1, 5), id: 'm1')],
          estados: [
            estadoDe('ec-1', corte, limite: limitePago, lde: 650000),
            estadoDe('ec-2', corte2, limite: Fecha(2027, 3, 5), lde: 650000),
          ],
          vinculos: [
            fuera.vinculo!,
            VinculoEstadoCuenta(
              id: 'v-despues',
              libroId: libroId,
              deudaId: deudaId,
              fechaCorte: corte2,
              movimientoId: 'm1',
              resultado: ResultadoVinculo.conciliado,
              como: ComoVinculo.debil,
              registradoPor: 'ana',
              registradoEn: DateTime.utc(2027, 2, 16),
            ),
          ],
        );
        expect(
          panoramaDeConciliacion(
            d,
            deudaId,
            hoy: Fecha(2027, 2, 20),
          ).porRevisar,
          0,
        );
      },
    );
  });

  group('P-C6 · a quién llega: todos los que escriben en el libro', () {
    final hoy = Fecha(2027, 1, 20);
    const ana = 'ana';
    const alex = 'alex';
    const lola = 'lola';
    const papa = 'papa';

    Libro compartido({
      List<MiembroLibro>? miembros,
      VisibilidadLibro v = VisibilidadLibro.privada,
      bool activo = true,
    }) => Libro(
      id: libroId,
      nombre: 'Casa',
      tipo: TipoLibro.compartido,
      activo: activo,
      visibilidad: v,
      miembros:
          miembros ??
          const [
            MiembroLibro(personaId: ana, papel: PapelLibro.miembro),
            MiembroLibro(personaId: alex, papel: PapelLibro.miembro),
          ],
    );

    test('en un compartido llega a los dos, sin importar quién registró', () {
      // El movimiento lo registró 'ana' (ver `mov`), pero 'alex' también
      // escribe en el libro: los dos reciben el aviso (antes, solo 'ana').
      expect(destinatariosDeAvisoDeConciliacion(compartido(), hoy: hoy), [
        alex,
        ana,
      ]);
    });

    test(
      'en un libro personal llega solo a su titular; la pareja no (D19)',
      () {
        final personal = Libro(
          id: libroId,
          nombre: 'Mío',
          tipo: TipoLibro.personal,
          titularId: ana,
          miembros: const [
            MiembroLibro(personaId: ana, papel: PapelLibro.titular),
          ],
        );
        expect(destinatariosDeAvisoDeConciliacion(personal, hoy: hoy), [ana]);
      },
    );

    test('un lector de un compartido público no es miembro y no lo recibe', () {
      final publico = compartido(v: VisibilidadLibro.publica);
      final r = destinatariosDeAvisoDeConciliacion(publico, hoy: hoy);
      expect(r, isNot(contains(lola)));
      expect(r, [alex, ana]);
    });

    test('quien ya no es miembro vigente, o aún no lo es, no lo recibe', () {
      final libro = compartido(
        miembros: [
          const MiembroLibro(personaId: ana, papel: PapelLibro.miembro),
          MiembroLibro(
            personaId: alex,
            papel: PapelLibro.miembro,
            hasta: Fecha(2027, 1, 20), // exclusivo: hoy ya no es vigente
          ),
          MiembroLibro(
            personaId: lola,
            papel: PapelLibro.miembro,
            desde: Fecha(2027, 1, 21),
          ),
        ],
      );
      expect(destinatariosDeAvisoDeConciliacion(libro, hoy: hoy), [ana]);
      expect(
        destinatariosDeAvisoDeConciliacion(libro, hoy: Fecha(2027, 1, 21)),
        [ana, lola],
      );
    });

    test(
      'la cuenta maestra que no es la dueña y quien no tiene Finanzas no',
      () {
        final libro = compartido();
        expect(
          destinatariosDeAvisoDeConciliacion(
            libro,
            hoy: hoy,
            sinEscritura: {alex},
          ),
          [ana],
        );
        expect(
          destinatariosDeAvisoDeConciliacion(
            libro,
            hoy: hoy,
            sinRolFinanzas: {ana},
          ),
          [alex],
        );
      },
    );

    test('un libro archivado no tiene a nadie que escriba: sin aviso', () {
      expect(
        destinatariosDeAvisoDeConciliacion(compartido(activo: false), hoy: hoy),
        isEmpty,
      );
    });

    test('libro de Papá: el albacea; el suplente solo sin albacea (D17)', () {
      Libro papaCon(List<MiembroLibro> m) => Libro(
        id: libroId,
        nombre: 'Papá',
        tipo: TipoLibro.representado,
        titularId: papa,
        miembros: m,
      );
      expect(
        destinatariosDeAvisoDeConciliacion(
          papaCon(const [
            MiembroLibro(personaId: ana, papel: PapelLibro.albacea),
            MiembroLibro(personaId: alex, papel: PapelLibro.albaceaSuplente),
          ]),
          hoy: hoy,
        ),
        [ana],
      );
      expect(
        destinatariosDeAvisoDeConciliacion(
          papaCon(const [
            MiembroLibro(personaId: alex, papel: PapelLibro.albaceaSuplente),
          ]),
          hoy: hoy,
        ),
        [alex],
      );
    });

    test(
      'el resultado no cambia con el orden de los miembros ni repite ids',
      () {
        final a = compartido(
          miembros: const [
            MiembroLibro(personaId: alex, papel: PapelLibro.miembro),
            MiembroLibro(personaId: ana, papel: PapelLibro.miembro),
          ],
        );
        expect(destinatariosDeAvisoDeConciliacion(a, hoy: hoy), [alex, ana]);
      },
    );
  });

  group(
    'Avisos pendientes de la tarjeta (lo que el servidor calcula con vínculos)',
    () {
      test('sin tarjeta, sin estados o sin conciliar no hay nada', () {
        expect(
          avisosPendientesDeLaTarjeta(
            datos(),
            deudaId,
            hoy: Fecha(2027, 1, 20),
          ),
          isEmpty,
        );
        expect(
          avisosPendientesDeLaTarjeta(
            datos(),
            'no-existe',
            hoy: Fecha(2027, 1, 20),
          ),
          isEmpty,
        );
      });
    },
  );
}
