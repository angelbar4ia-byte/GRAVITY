// Revisión de calidad · registro por voz · guardado, límite de tarjeta (D35),
// libro solo-agregar, Deshacer y roles, a nivel de servicio (sin pantalla).
// docs/revisiones/fase-8-registro-voz-alimentacion-ci.md
//
// Datos inventados (hogar de ejemplo). Repositorio en memoria: no se probó
// contra Supabase.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, VisibilidadLibro, puntosBaseEnCien;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/casos_uso/registrar_lote_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/contexto_voz.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../modulos/finanzas/ayuda_finanzas.dart';

void main() {
  const libro = IdsDemostracion.libroDueno;
  final dueno = sesionDe(Rol.dueno);

  late RepositorioFinanzasEnMemoria repo;
  late ServicioFinanzas base;
  var n = 0;

  setUp(() {
    n = 0;
    repo = repositorioDe(dueno);
    base = servicioDe(repo, dueno);
  });
  tearDown(() => repo.cerrar());

  ContextoDeVoz ctx() => contextoDeVozDesde(
    ContextoFinanzas.armar(
      carga: CargaFinanzas(
        datos: repo.datos,
        personas: personasDeDemostracion(),
        adultosConFinanzas: adultosDeEjemplo,
      ),
      personaId: dueno.persona.id,
      rol: Rol.dueno,
      hoy: hoyDePrueba,
      esMaestra: false,
    ),
  );

  BorradorMovimiento gasto(String cuentaId, int monto, {String? id}) =>
      BorradorMovimiento(
        id: id ?? 'borrador-${++n}',
        tipo: TipoBorrador.gasto,
        monto: CampoVoz<int>(valor: monto),
        cuenta: CampoVoz<String>(valor: cuentaId),
        libro: const CampoVoz<String>(valor: libro),
        fecha: CampoVoz<Fecha>(valor: hoyDePrueba),
        realizadoPor: CampoVoz<String>(valor: dueno.persona.id),
      );

  Future<Cuenta> tarjeta({int limite = 100000}) => base.crearCuenta(
    libroId: libro,
    nombre: 'Tarjeta de revisión',
    tipo: TipoCuenta.tarjeta,
    limiteCentavos: limite,
  );

  String efectivo() => repo.cuentaDe(libro, 'Mi banco').id;

  group('D35 · el límite de tarjeta bloquea también en lotes', () {
    test('dos compras que caben solas pero no juntas: error y NADA se guarda (ni lo que sí cabía)', () async {
      final t = await tarjeta(limite: 100000);
      final antes = repo.datos.movimientos.length;
      final lote = [
        gasto(t.id, 60000),
        gasto(t.id, 60000),
        gasto(efectivo(), 1000), // esta sí cabe y no debe quedarse a medias
      ];
      await expectLater(
        registrarLoteVoz(base, ctx(), lote),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      expect(repo.datos.movimientos.length, antes);
    });

    test('CONTROL: la mitad sola entra; la otra mitad después ya no cabe', () async {
      final t = await tarjeta(limite: 100000);
      await registrarLoteVoz(base, ctx(), [gasto(t.id, 60000)]);
      await expectLater(
        registrarLoteVoz(base, ctx(), [gasto(t.id, 60000)]),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
    });

    test('el aviso del límite no lleva cifras (también lo leen los registros)', () async {
      final t = await tarjeta(limite: 100000);
      try {
        await registrarLoteVoz(base, ctx(), [gasto(t.id, 123457)]);
        fail('debía bloquear');
      } on ErrorLimiteTarjeta catch (e) {
        expect(e.mensaje, isNot(matches(RegExp(r'\d'))));
        expect(e.toString(), isNot(contains('1234')));
      }
    });
  });

  group('libro solo-agregar, doble toque y Deshacer', () {
    test('guardar dos veces el mismo lote (doble toque) no duplica', () async {
      final lote = [gasto(efectivo(), 5000, id: 'fijo-1'), gasto(efectivo(), 7000, id: 'fijo-2')];
      final antes = repo.datos.movimientos.length;
      await registrarLoteVoz(base, ctx(), lote);
      final tras1 = repo.datos.movimientos.length;
      await registrarLoteVoz(base, ctx(), lote);
      expect(tras1, antes + 2);
      expect(repo.datos.movimientos.length, tras1);
    });

    test('Deshacer: un contraasiento por movimiento, con motivo; el original se conserva; el segundo Deshacer avisa y no duplica', () async {
      final r = await registrarLoteVoz(base, ctx(), [
        gasto(efectivo(), 5000, id: 'orig-1'),
        gasto(efectivo(), 7000, id: 'orig-2'),
      ]);
      final conLote = repo.datos.movimientos.length;
      await base.deshacer(r);
      final tras = repo.datos.movimientos;
      expect(tras.length, conLote + 2, reason: 'solo se agregaron contraasientos');
      for (final id in ['orig-1', 'orig-2']) {
        expect(tras.where((m) => m.id == id).length, 1, reason: 'el original sigue ahí');
        final contra = tras.where((m) => m.anulaA == id).toList();
        expect(contra.length, 1);
        expect((contra.single.motivo ?? '').trim(), isNotEmpty);
      }
      await expectLater(base.deshacer(r), throwsA(isA<ErrorFinanzas>()));
      expect(repo.datos.movimientos.length, conLote + 2);
    });

    test('un lote con un ingreso extra y un gasto se deshace completo', () async {
      final ingreso = BorradorMovimiento(
        id: 'ing-1',
        tipo: TipoBorrador.ingresoExtra,
        monto: const CampoVoz<int>(valor: 20000),
        cuenta: CampoVoz<String>(valor: efectivo()),
        libro: const CampoVoz<String>(valor: libro),
        fecha: CampoVoz<Fecha>(valor: hoyDePrueba),
        realizadoPor: CampoVoz<String>(valor: dueno.persona.id),
      );
      final r = await registrarLoteVoz(base, ctx(), [
        ingreso,
        gasto(efectivo(), 3000, id: 'g-1'),
      ]);
      expect(r.movimientos.every((m) => m.via == ViaCaptura.voz), isTrue);
      final antes = repo.datos.movimientos.length;
      await base.deshacer(r);
      expect(repo.datos.movimientos.length, antes + 2);
    });
  });

  group('roles · la escritura se rechaza en el servicio aunque la pantalla se abriera', () {
    test('cuenta maestra no dueña (solo lectura): registrarLoteVoz lanza y no guarda', () async {
      final maestra = sesionDe(Rol.coadministrador, maestra: true);
      final repoM = repositorioDe(maestra);
      addTearDown(repoM.cerrar);
      final svc = servicioDe(repoM, maestra);
      final antes = repoM.datos.movimientos.length;
      await expectLater(
        registrarLoteVoz(svc, ctx(), [gasto(efectivo(), 1000)]),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect(repoM.datos.movimientos.length, antes);
    });

    for (final rol in [Rol.cuidador, Rol.casa]) {
      test('$rol: no escribe en el libro del dueño', () async {
        final s = sesionDe(rol);
        final repoR = repositorioDe(s);
        addTearDown(repoR.cerrar);
        final svc = servicioDe(repoR, s);
        final antes = repoR.datos.movimientos.length;
        await expectLater(
          registrarLoteVoz(svc, ctx(), [gasto(efectivo(), 1000)]),
          throwsA(isA<Object>()),
        );
        expect(repoR.datos.movimientos.length, antes);
      });
    }
  });

  group('HALLAZGO V-B2 · quién pagó no se valida contra los miembros del libro', () {
    test(
      'un borrador con «realizadoPor» de Papá (o de cualquiera) se guarda en el libro personal del dueño',
      () async {
        final r = await registrarLoteVoz(base, ctx(), [
          BorradorMovimiento(
            id: 'ajeno-1',
            tipo: TipoBorrador.gasto,
            monto: const CampoVoz<int>(valor: 1000),
            cuenta: CampoVoz<String>(valor: efectivo()),
            libro: const CampoVoz<String>(valor: libro),
            fecha: CampoVoz<Fecha>(valor: hoyDePrueba),
            realizadoPor: const CampoVoz<String>(valor: IdsDemostracion.papa),
          ),
        ]);
        // Debería rechazarse (Papá no es miembro del libro del dueño y D32 lo
        // desconecta). Hoy el servicio lo acepta.
        expect(r.movimientos.single.realizadoPor, isNot(IdsDemostracion.papa));
      },
      tags: ['hallazgo'],
    );
  });
}
