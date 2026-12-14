// Revisión del lote (pruebas 21 a 25 en lo que toca al dominio, F18, F19, F23
// y los avisos de 3.4). La regla del límite de tarjeta ya existe
// (`limite_tarjeta.dart`): aquí solo se prueba que el lote la usa, en orden.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

const apertura = 'cta-apertura';
final ahora = DateTime.utc(2026, 12, 11, 15);
var _n = 0;

Movimiento mov(
  TipoMovimiento tipo,
  String origen,
  String destino,
  int monto, {
  ViaCaptura via = ViaCaptura.manual,
}) => Movimiento(
  id: 'm${++_n}',
  tipo: tipo,
  fecha: Fecha(2026, 12, 9),
  registradoEn: DateTime.utc(2026, 12, 9, 8).add(Duration(minutes: _n)),
  cuentaOrigenId: origen,
  cuentaDestinoId: destino,
  monto: monto,
  realizadoPor: 'ana',
  via: via,
);

/// El hogar con la tarjeta Nu de [limite] y [saldo] adeudado.
DatosFinanzas datos({
  int? limite = 300000,
  int saldo = 0,
  List<Movimiento> extra = const [],
}) => DatosFinanzas(
  libros: librosVoz,
  cuentas: [
    const Cuenta(
      id: apertura,
      nombre: 'Apertura',
      tipo: TipoCuenta.apertura,
      libroId: libroAna,
    ),
    ...cuentasVoz(limiteNu: limite),
    const Cuenta(
      id: 'g-despensa',
      nombre: 'Despensa',
      tipo: TipoCuenta.deGasto,
    ),
  ],
  categorias: categoriasVoz,
  movimientos: [
    mov(TipoMovimiento.apertura, apertura, efectivo, 5000000),
    if (saldo > 0) mov(TipoMovimiento.apertura, nu, apertura, saldo),
    ...extra,
  ],
);

List<BorradorMovimiento> lote(String frase) =>
    InterpreteDeVoz(contextoDeAna()).interpretar(frase).borradores;

List<AvisoDeLote> revisar(
  DatosFinanzas d,
  List<BorradorMovimiento> b, {
  Map<String, List<int>> historial = const {},
  List<MovimientoReciente> recientes = const [],
}) => revisarLote(
  datos: d,
  borradores: b,
  hoy: hoy,
  ahora: ahora,
  personaId: 'ana',
  historial: historial,
  recientes: recientes,
);

Iterable<TipoAviso> tipos(List<AvisoDeLote> a) => a.map((x) => x.tipo);

void main() {
  group('tarjeta al límite (21 a 25 y F19)', () {
    test('F19 cuatro mil de la tele con la Nu no cabe (límite de \$3,000)', () {
      final b = lote('cuatro mil de la tele con la Nu');
      final avisos = revisar(datos(), b);
      expect(tipos(avisos), contains(TipoAviso.noCabeEnTarjeta));
      final a = avisos.firstWhere((x) => x.tipo == TipoAviso.noCabeEnTarjeta);
      expect(a.bloquea, isTrue);
      expect(a.pideSegundoToque, isFalse);
      expect(a.exceso!.mensaje, ExcesoDeLimite.texto, reason: 'sin cifras');
    });

    test('prueba 21: dos compras que caben solas y no juntas → la segunda', () {
      final b = lote('mil quinientos con la Nu y mil seiscientos con la Nu');
      expect(b.length, 2);
      final avisos = revisar(datos(), b);
      final marcadas = [
        for (final a in avisos)
          if (a.tipo == TipoAviso.noCabeEnTarjeta) a.borradorId,
      ];
      expect(marcadas, [b[1].id]);
      // Cada una sola sí cabe.
      expect(revisar(datos(), [b[0]]), isEmpty);
      expect(revisar(datos(), [b[1]]), isEmpty);
    });

    test('es la misma regla que excesoDeCompras (no se duplica)', () {
      final d = datos(saldo: 150000);
      final b = lote('mil seiscientos con la Nu');
      final m = movimientoDeBorrador(d, b.single, ahora, 'ana')!;
      expect(m.via, ViaCaptura.voz);
      expect(excesoDeCompras(d, [m]), isNotNull);
      expect(tipos(revisar(d, b)), contains(TipoAviso.noCabeEnTarjeta));
    });

    test('prueba 22: un abono previo levanta el bloqueo', () {
      final b = lote('mil quinientos con la Nu');
      final adeudada = datos(saldo: 250000);
      expect(tipos(revisar(adeudada, b)), contains(TipoAviso.noCabeEnTarjeta));
      final conAbono = datos(
        saldo: 250000,
        extra: [mov(TipoMovimiento.pagoDeuda, efectivo, nu, 250000)],
      );
      expect(
        tipos(revisar(conAbono, b)),
        isNot(contains(TipoAviso.noCabeEnTarjeta)),
      );
    });

    test('prueba 23: sin límite definido nada se bloquea', () {
      final b = lote('cuatro mil de la tele con la Nu');
      expect(revisar(datos(limite: null), b), isEmpty);
    });

    test('prueba 25: un ingreso extra y lo que no es compra no se revisa', () {
      final ingreso = InterpreteDeVoz(contextoDeAna())
          .interpretar('me pagaron cuatro mil')
          .borradores;
      expect(
        movimientoDeBorrador(datos(), ingreso.single, ahora, 'ana'),
        isNull,
      );
      expect(revisar(datos(), ingreso), isEmpty);
    });

    test(
      'un borrador incompleto (sin cuenta) no se convierte en movimiento',
      () {
        final b = InterpreteDeVoz(contextoDeAna(ultima: null))
            .interpretar('cien de gasolina')
            .borradores;
        expect(movimientoDeBorrador(datos(), b.single, ahora, 'ana'), isNull);
      },
    );
  });

  group('duplicado, atípico y fecha futura (3.4)', () {
    test('F18 «cien de gasolina» dos veces en la misma lista: la segunda', () {
      final b = lote('cien de gasolina y cien de gasolina');
      final avisos = revisar(datos(), b);
      expect(
        [
          for (final a in avisos)
            if (a.tipo == TipoAviso.posibleDuplicado) a.borradorId,
        ],
        [b[1].id],
      );
      expect(avisos.first.pideSegundoToque, isTrue);
    });

    test(
      'F18 dos veces seguidas: la segunda frase contra lo recién guardado',
      () {
        final primera = lote('cien de gasolina').single;
        final reciente = MovimientoReciente(
          libroId: libroAna,
          cuentaId: efectivo,
          categoriaId: 'c-combustible',
          monto: 10000,
          registradoEn: ahora.subtract(const Duration(minutes: 3)),
        );
        final segunda = lote('cien de gasolina');
        expect(tipos(revisar(datos(), segunda, recientes: [reciente])), [
          TipoAviso.posibleDuplicado,
        ]);
        expect(primera.monto.valor, 10000);
      },
    );

    test('fuera de los 10 minutos o con otro monto no es duplicado', () {
      final viejo = MovimientoReciente(
        libroId: libroAna,
        cuentaId: efectivo,
        categoriaId: 'c-combustible',
        monto: 10000,
        registradoEn: ahora.subtract(const Duration(minutes: 11)),
      );
      expect(
        revisar(datos(), lote('cien de gasolina'), recientes: [viejo]),
        isEmpty,
      );
      final otro = MovimientoReciente(
        libroId: libroAna,
        cuentaId: efectivo,
        categoriaId: 'c-combustible',
        monto: 9000,
        registradoEn: ahora,
      );
      expect(
        revisar(datos(), lote('cien de gasolina'), recientes: [otro]),
        isEmpty,
      );
    });

    test(
      'F23 cuarenta mil de la camioneta: atípico sin historial (desde \$5,000)',
      () {
        final b = lote('cuarenta mil pesos de la camioneta');
        expect(tipos(revisar(datos(), b)), [TipoAviso.montoAtipico]);
        expect(
          tipos(
            revisar(
              datos(),
              lote('cuatro mil novecientos noventa y nueve de pan'),
            ),
          ),
          isEmpty,
        );
        expect(tipos(revisar(datos(), lote('cinco mil de pan'))), [
          TipoAviso.montoAtipico,
        ]);
      },
    );

    test(
      'con historial: más de 5 veces el percentil 90 (mínimo 5 movimientos)',
      () {
        final h = {
          'c-combustible': [10000, 10000, 10000, 10000, 10000],
        };
        expect(
          tipos(revisar(datos(), lote('quinientos de gasolina'), historial: h)),
          isEmpty,
          reason: '50,000 no es mayor que 5 × 10,000',
        );
        expect(
          tipos(
            revisar(
              datos(),
              lote('quinientos un pesos de gasolina'),
              historial: h,
            ),
          ),
          [TipoAviso.montoAtipico],
        );
        // Con menos de 5 movimientos se usa el umbral sin historial.
        final poco = {
          'c-combustible': [10000, 10000, 10000, 10000],
        };
        expect(
          tipos(
            revisar(
              datos(),
              lote('quinientos un pesos de gasolina'),
              historial: poco,
            ),
          ),
          isEmpty,
        );
      },
    );

    test('percentil 90 por rango más cercano', () {
      expect(percentil90([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]), 9);
      expect(percentil90([5]), 5);
    });

    test('desde \$100,000 pide la segunda confirmación', () {
      final avisos = revisar(datos(), lote('cien mil pesos de la camioneta'));
      expect(
        tipos(avisos),
        containsAll([TipoAviso.montoAtipico, TipoAviso.montoMuyAlto]),
      );
      expect(
        revisar(
          datos(),
          lote('noventa y nueve mil de la camioneta'),
        ).map((a) => a.tipo),
        [TipoAviso.montoAtipico],
      );
    });

    test('una fecha futura bloquea (nunca la propone el intérprete)', () {
      final b = lote('cien de gasolina').single
          .copiar(fecha: CampoVoz<Fecha>(valor: Fecha(2026, 12, 12)));
      final a = revisar(datos(), [b]).single;
      expect(a.tipo, TipoAviso.fechaFutura);
      expect(a.bloquea, isTrue);
    });

    test('el reloj se inyecta: el mismo lote con otra «ahora» no repite', () {
      final reciente = MovimientoReciente(
        libroId: libroAna,
        cuentaId: efectivo,
        categoriaId: 'c-combustible',
        monto: 10000,
        registradoEn: ahora,
      );
      final avisos = revisarLote(
        datos: datos(),
        borradores: lote('cien de gasolina'),
        hoy: hoy,
        ahora: ahora.add(const Duration(hours: 2)),
        personaId: 'ana',
        recientes: [reciente],
      );
      expect(avisos, isEmpty);
    });
  });

  group('permisos del contexto (49 a 51, en lo del dominio)', () {
    DatosFinanzas hogar() => DatosFinanzas(
      libros: librosVoz,
      cuentas: cuentasVoz(),
      categorias: categoriasVoz,
    );

    ContextoDeVoz paraPersona(
      String id, {
      bool rol = true,
      bool maestra = false,
      bool soloLectura = false,
    }) => ContextoDeVoz.desdeDatos(
      hogar(),
      personaId: id,
      hoy: hoy,
      rolConFinanzas: rol,
      esMaestra: maestra,
      soloLectura: soloLectura,
    );

    test(
      'la pareja escribe en su libro y en el compartido, no en el del otro',
      () {
        final ana = paraPersona('ana');
        expect(ana.libros.map((l) => l.id), containsAll([libroAna, libroCasa]));
        expect(ana.libros.map((l) => l.id), isNot(contains(libroAlex)));
        final alex = paraPersona('alex');
        expect(alex.libros.map((l) => l.id), [libroCasa, libroAlex]);
        expect(
          alex.cuentasPagables.map((c) => c.id),
          isNot(contains(efectivo)),
        );
      },
    );

    test(
      'cuenta maestra no dueña (solo lectura) y roles sin Finanzas: nada',
      () {
        expect(
          paraPersona('ana', soloLectura: true, maestra: true).libros,
          isEmpty,
        );
        expect(paraPersona('ana', rol: false).cuentasPagables, isEmpty);
      },
    );

    test('comerciosVistosDeMovimientos toma la categoría más usada', () {
      Movimiento g(String id, String cat, String comercio) => Movimiento(
        id: id,
        tipo: TipoMovimiento.gasto,
        fecha: hoy,
        registradoEn: ahora,
        cuentaOrigenId: efectivo,
        cuentaDestinoId: 'g',
        monto: 100,
        realizadoPor: 'ana',
        categoriaId: cat,
        comercio: comercio,
      );
      final v = comerciosVistosDeMovimientos([
        g('1', 'c-despensa', 'Soriana'),
        g('2', 'c-despensa', 'Soriana'),
        g('3', 'c-fuera', 'Soriana'),
        g('4', 'c-fuera', 'Tacos Pepe'),
      ]);
      expect(v.length, 2);
      expect(
        v.firstWhere((c) => c.nombre == 'Soriana').categoriaId,
        'c-despensa',
      );
    });
  });
}
