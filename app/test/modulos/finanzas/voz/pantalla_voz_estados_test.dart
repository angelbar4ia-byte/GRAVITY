// V2: estados de la pantalla (3.2), roles, tablet, cola sin conexión y límite
// de tarjeta. Reconocedor falso; nada se probó con micrófono real.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/navegacion.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/contexto_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../revision_calidad/ayuda_calidad.dart';
import '../ayuda_finanzas.dart';

/// Repositorio que simula «sin conexión»: guarda en la cola y no confirma.
class _RepoSinConexion extends RepositorioFinanzasEnMemoria {
  _RepoSinConexion({
    required super.datos,
    required super.personaId,
    required super.personas,
    required super.adultosConFinanzas,
    required super.reloj,
  });
  int llamadas = 0;
  @override
  Future<ResultadoEscritura> agregarMovimientos(
    List<Movimiento> movimientos,
  ) async {
    llamadas++;
    return ResultadoEscritura.enCola;
  }
}

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<void> _montar(
  WidgetTester tester,
  RepositorioFinanzasEnMemoria repo,
  ReconocedorFalso falso, {
  Rol rol = Rol.dueno,
}) async {
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: sesionDe(rol)),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(repo),
      reconocedorVozProvider.overrideWith((ref) => falso),
    ],
  );
  tester.view.physicalSize = const Size(411, 850);
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _p(WidgetTester t, [int ms = 300]) async {
  await t.pump(Duration(milliseconds: ms));
  await t.pump(Duration(milliseconds: ms));
}

Future<void> _escribir(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await _p(tester);
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await _p(tester);
}

void main() {
  final dueno = sesionDe(Rol.dueno);

  group('con micrófono (falso)', () {
    testWidgets('listo: botón de micrófono; al tocar escucha, muestra lo que '
        'va entendiendo y arma la tarjeta sin guardar', (tester) async {
      final repo = repositorioDe(dueno);
      final f = ReconocedorFalso();
      await _montar(tester, repo, f);
      expect(find.byKey(const ValueKey('voz-microfono')), findsOneWidget);
      final antes = repo.datos.movimientos.length;
      await tester.tap(find.byKey(const ValueKey('voz-microfono')));
      await _p(tester);
      expect(f.escuchando, isTrue);
      f.emitirParcial('cien de gaso');
      await _p(tester);
      expect(find.textContaining('cien de gaso'), findsWidgets);
      f.emitirFinal('cien de gasolina con mi efectivo');
      await _p(tester);
      expect(find.byKey(const ValueKey('voz-guardar-todo')), findsOneWidget);
      expect(repo.datos.movimientos.length, antes);
    });

    testWidgets('sin modelo sin conexión: sin botón de micrófono y con los '
        'pasos para instalarlo', (tester) async {
      final f = ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(
          PuertaVoz.sinModeloLocal,
          MotivoSinModelo.sinEspanolMexico,
        ),
      );
      await _montar(tester, repositorioDe(dueno), f);
      expect(find.byKey(const ValueKey('voz-microfono')), findsNothing);
      expect(find.byKey(const ValueKey('voz-sin-modelo')), findsOneWidget);
      expect(find.textContaining('Instalar'), findsWidgets);
      expect(f.escuchasIniciadas, 0);
      expect(find.byKey(const ValueKey('voz-campo-escribir')), findsOneWidget);
    });

    testWidgets('sin permiso: sin micrófono activo y se puede escribir', (
      tester,
    ) async {
      final f = ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(PuertaVoz.sinPermiso),
      );
      await _montar(tester, repositorioDe(dueno), f);
      expect(find.byKey(const ValueKey('voz-sin-microfono')), findsOneWidget);
      expect(f.escuchasIniciadas, 0);
    });

    testWidgets('apagado por la prueba V0: sin botón de micrófono', (
      tester,
    ) async {
      final f = ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(PuertaVoz.apagadoPorPrueba),
      );
      await _montar(tester, repositorioDe(dueno), f);
      expect(find.byKey(const ValueKey('voz-microfono')), findsNothing);
      expect(find.byKey(const ValueKey('voz-apagado')), findsOneWidget);
    });

    testWidgets('error de red del reconocedor: «sin modelo», no se vuelve a '
        'escuchar', (tester) async {
      final f = ReconocedorFalso();
      await _montar(tester, repositorioDe(dueno), f);
      await tester.tap(find.byKey(const ValueKey('voz-microfono')));
      await _p(tester);
      f.emitirError(CodigoErrorVoz.sinModeloLocal);
      await _p(tester);
      final n = f.escuchasIniciadas;
      await _p(tester, 600);
      expect(f.escuchasIniciadas, n);
      expect(find.byKey(const ValueKey('voz-microfono')), findsNothing);
    });
  });

  group('cola sin conexión', () {
    testWidgets('guardar sin red: una sola llamada, mensaje «en cola», sin '
        'duplicar', (tester) async {
      final base = repositorioDe(dueno);
      final repo = _RepoSinConexion(
        datos: base.datos,
        personaId: dueno.persona.id,
        personas: personasDeDemostracion(),
        adultosConFinanzas: adultosDeEjemplo,
        reloj: () => ahoraDePrueba,
      );
      await _montar(tester, repo, ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
      ));
      await _escribir(tester, 'cien de gasolina y cincuenta de tacos con mi efectivo');
      final b = find.byKey(const ValueKey('voz-guardar-todo'));
      await tester.tap(b);
      await tester.tap(b, warnIfMissed: false);
      await _p(tester);
      expect(repo.llamadas, 1);
      expect(find.textContaining('se sube al volver la señal'), findsOneWidget);
    });
  });

  group('límite de tarjeta (D35)', () {
    testWidgets('la compra que supera lo disponible no se guarda y se avisa',
        (tester) async {
      final repo = repositorioDe(dueno);
      final base = servicioDe(repo, dueno);
      final cuenta = await base.crearCuenta(
        libroId: IdsDemostracion.libroDueno,
        nombre: 'Tarjeta de ejemplo',
        tipo: TipoCuenta.tarjeta,
        saldoInicial: 95000,
        limiteCentavos: 100000,
      );
      await _montar(tester, repo, ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
      ));
      final antes = repo.datos.movimientos.length;
      await _escribir(tester, 'mil de gasolina con tarjeta de ejemplo');
      final b = find.byKey(const ValueKey('voz-guardar-todo'));
      if (b.evaluate().isNotEmpty) {
        await tester.tap(b);
        await _p(tester);
      }
      expect(repo.datos.movimientos.length, antes);
      expect(cuenta.id, isNotEmpty);
      expect(find.textContaining('supera lo disponible'), findsWidgets);
    });
  });

  group('roles y dispositivos', () {
    test('la opción solo la ven quienes registran en Finanzas', () {
      for (final rol in Rol.values) {
        final ve = opcionesRegistrar(rol).any((o) => o.tipo == TipoRegistro.voz);
        final deberia = puedeRegistrarEn(rol, Modulo.finanzas);
        expect(ve, deberia, reason: '$rol');
      }
      expect(
        opcionesRegistrar(Rol.dueno).first.tipo,
        TipoRegistro.voz,
      );
      expect(
        opcionesRegistrar(Rol.coadministrador, esMaestra: true).any(
          (o) => o.tipo == TipoRegistro.voz,
        ),
        isFalse,
        reason: 'la cuenta maestra es de solo lectura',
      );
    });

    test('Papá no es destino ni libro de la voz (D32 y respuesta del dueño)',
        () {
      final repo = repositorioDe(dueno);
      final datos = repo.datos;
      final titulares = titularesRepresentados(datos);
      expect(titulares, isNotEmpty);
      final libroPapa = datos.libros.firstWhere(
        (l) => l.tipo == TipoLibro.representado,
      );
      final ctx = contextoDeVozDesde(
        ContextoFinanzas.armar(
          carga: CargaFinanzas(
            datos: datos,
            personas: personasDeDemostracion(),
            adultosConFinanzas: adultosDeEjemplo,
          ),
          personaId: dueno.persona.id,
          rol: Rol.dueno,
          hoy: hoyDePrueba,
          esMaestra: false,
        ),
      );
      expect(ctx.libros.any((l) => l.id == libroPapa.id), isFalse);
      expect(ctx.personas.any((p) => titulares.contains(p.id)), isFalse);
    });
  });
}
