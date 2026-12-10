// Compra a meses (MSI) por la cola, vínculos de MSI con la conciliación y «Dar
// de baja el MSI» (D36 cierre; migraciones 20261165 y 20261167). Todo con datos
// inventados.
import 'dart:convert';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_fase2.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/baja_msi.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/filas.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/cola/contrato_servidor.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../nucleo/cola/postgrest_simulado.dart';
import 'ayuda_finanzas.dart';

/// Enviador que deja todo pendiente (sin señal o con el servidor rechazando).
class _EnviadorQueEspera implements Enviador {
  ResultadoEnvio resultado = ResultadoEnvio.reintentar;
  final tipos = <String>[];

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async {
    tipos.add(peticion.tipo);
    return resultado;
  }
}

void main() {
  const libro = IdsDemostracion.libroDueno;
  final dueno = sesionDe(Rol.dueno);

  group('mensajeDeBajaDeMsi: español, sin códigos', () {
    final casos = <(String?, String?, String)>[
      ('42501', 'permission denied for table fin_msi', mensajeBajaMsiSinPermiso),
      ('23514', 'El motivo necesita al menos 3 caracteres visibles.',
          mensajeBajaMsiMotivo),
      ('23514', 'Una compra a meses se da de baja con su contraasiento: usa «Dar de baja el MSI».',
          mensajeBajaMsiGuardian),
      ('22023',
          'Esta compra a meses tiene movimientos (pagos o ajustes). Anúlalos primero y vuelve a darla de baja.',
          mensajeBajaMsiConPagos),
      ('22023', 'El motivo admite hasta 200 caracteres.', mensajeBajaMsiMotivo),
      ('22023', 'Falta el id del contraasiento.', mensajeBajaMsiGenerico),
      ('55000', 'El libro está archivado: no admite movimientos nuevos.',
          mensajeBajaMsiArchivado),
      ('23505', 'Ese id ya es de otro movimiento.', mensajeBajaMsiIdRepetido),
      (null, null, mensajeBajaMsiGenerico),
      ('XX000', 'algo raro', mensajeBajaMsiGenerico),
    ];
    for (final (codigo, texto, esperado) in casos) {
      test('$codigo → mensaje propio', () {
        final m = mensajeDeBajaDeMsi(codigo, texto);
        expect(m, esperado);
        // Nada de códigos ni de texto del servidor.
        for (final c in ['42501', '23514', '22023', '55000', '23505']) {
          expect(m, isNot(contains(c)));
        }
        if (texto != null) expect(m, isNot(contains(texto)));
      });
    }

    test('con pagos vivos dice que primero hay que anular los pagos del MSI',
        () {
      expect(mensajeBajaMsiConPagos.toLowerCase(),
          contains('primero anula los pagos del msi'));
    });
  });

  group('crear un MSI (servicio con repositorio en memoria)', () {
    late RepositorioFinanzasEnMemoria repo;
    late ServicioFinanzas base;
    late ServicioDeudasAhorro svc;

    setUp(() {
      repo = repositorioDe(dueno);
      base = servicioDe(repo, dueno);
      svc = ServicioDeudasAhorro(base);
    });
    tearDown(() => repo.cerrar());

    Future<Msi> crear({int pagadas = 0}) => svc.crearMsi(
      libroId: libro,
      comercio: 'Tienda de ejemplo',
      total: 600000,
      meses: 12,
      fechaCompra: Fecha(2026, 10, 1),
      diaPago: 5,
      pagadas: pagadas,
    );

    test('deja cuenta pasivo, deuda, ficha y apertura juntas', () async {
      final msi = await crear();
      final d = repo.datos;
      expect(d.cuenta(msi.cuentaPasivoId), isNotNull);
      expect(d.deudas.any((x) => x.id == msi.deudaId), isTrue);
      expect(d.msi.any((x) => x.id == msi.id), isTrue);
      final apertura = d.movimientos.where(
        (m) =>
            m.tipo == TipoMovimiento.apertura &&
            m.cuentaOrigenId == msi.cuentaPasivoId,
      );
      expect(apertura, hasLength(1));
      expect(apertura.single.monto, 600000);
    });

    test('con todas las mensualidades pagadas no hay apertura (saldo cero)',
        () async {
      final msi = await crear(pagadas: 12);
      expect(repo.datos.cuenta(msi.cuentaPasivoId), isNotNull);
      expect(
        repo.datos.movimientos.where(
          (m) => m.cuentaOrigenId == msi.cuentaPasivoId,
        ),
        isEmpty,
      );
    });
  });

  group('«Dar de baja el MSI» (servicio, repositorio en memoria)', () {
    late RepositorioFinanzasEnMemoria repo;
    late ServicioFinanzas base;
    late ServicioDeudasAhorro svc;

    setUp(() {
      repo = repositorioDe(dueno);
      base = servicioDe(repo, dueno);
      svc = ServicioDeudasAhorro(base);
    });
    tearDown(() => repo.cerrar());

    Future<Msi> crear() => svc.crearMsi(
      libroId: libro,
      comercio: 'Tienda de ejemplo',
      total: 600000,
      meses: 12,
      fechaCompra: Fecha(2026, 10, 1),
      diaPago: 5,
    );

    test('agrega el contraasiento con el motivo y desactiva MSI y deuda; no '
        'borra nada', () async {
      final msi = await crear();
      final antes = repo.datos.movimientos.length;
      expect(await svc.darDeBajaMsi(msiId: msi.id, motivo: ' La capturé dos '
          'veces '), isFalse);
      final d = repo.datos;
      expect(d.msi.singleWhere((m) => m.id == msi.id).activo, isFalse);
      expect(d.deudas.singleWhere((x) => x.id == msi.deudaId).activa, isFalse);
      expect(d.movimientos.length, antes + 1);
      final contra = d.movimientos.last;
      expect(contra.tipo, TipoMovimiento.anulacion);
      expect(contra.motivo, 'La capturé dos veces');
      expect(contra.id, idEstable(ClavesId.msiBaja(msi.id)));
      expect(saldoDeDeuda(d, d.deudas.singleWhere((x) => x.id == msi.deudaId)), 0);
    });

    test('repetir la baja no duplica y responde que ya estaba', () async {
      final msi = await crear();
      await svc.darDeBajaMsi(msiId: msi.id, motivo: 'Error mío');
      final n = repo.datos.movimientos.length;
      expect(await svc.darDeBajaMsi(msiId: msi.id, motivo: 'Error mío'), isTrue);
      expect(repo.datos.movimientos, hasLength(n));
    });

    test('con pagos vivos se rechaza: primero hay que anular los pagos',
        () async {
      final msi = await crear();
      final origen = repo.datos
          .cuentasDe(libro)
          .firstWhere((c) => c.clase == ClaseCuenta.activo);
      await svc.pagarDeuda(
        deudaId: msi.deudaId,
        cuentaOrigenId: origen.id,
        monto: 50000,
      );
      await expectLater(
        svc.darDeBajaMsi(msiId: msi.id, motivo: 'Me equivoqué'),
        throwsA(
          isA<ErrorFinanzas>().having(
            (e) => e.mensaje,
            'mensaje',
            mensajeBajaMsiConPagos,
          ),
        ),
      );
      expect(repo.datos.msi.singleWhere((m) => m.id == msi.id).activo, isTrue);
      // Se anula el pago y entonces sí.
      final pago = repo.datos.movimientos.lastWhere(
        (m) => m.tipo == TipoMovimiento.pagoDeuda,
      );
      await base.anular(pago.id, motivo: 'Lo pagué por error');
      await svc.darDeBajaMsi(msiId: msi.id, motivo: 'Me equivoqué');
      expect(repo.datos.msi.singleWhere((m) => m.id == msi.id).activo, isFalse);
    });

    test('motivo de menos de 3 o más de 200 caracteres: no se llama al '
        'servidor', () async {
      final msi = await crear();
      final n = repo.datos.movimientos.length;
      for (final motivo in ['', '  ', 'ab', 'Motivo claro ' * 16]) {
        await expectLater(
          svc.darDeBajaMsi(msiId: msi.id, motivo: motivo),
          throwsA(
            isA<ErrorFinanzas>().having(
              (e) => e.mensaje,
              'mensaje',
              mensajeBajaMsiMotivo,
            ),
          ),
        );
      }
      expect(repo.datos.movimientos, hasLength(n));
      await svc.darDeBajaMsi(msiId: msi.id, motivo: 'Motivo claro ' * 15);
    });

    test('un MSI que no existe', () async {
      await expectLater(
        svc.darDeBajaMsi(msiId: 'no-existe', motivo: 'Error mío'),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test('sin permiso de administrar (familiar) no baja nada', () async {
      final msi = await crear();
      final familiar = sesionDe(Rol.familiar);
      final ajeno = ServicioDeudasAhorro(servicioDe(repo, familiar));
      await expectLater(
        ajeno.darDeBajaMsi(msiId: msi.id, motivo: 'Error mío'),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect(repo.datos.msi.singleWhere((m) => m.id == msi.id).activo, isTrue);
    });
  });

  group('repositorio de Supabase (fuente y cola en memoria)', () {
    late FuenteTablasEnMemoria fuente;
    late _EnviadorQueEspera enviador;
    late BaseLocal base;
    late ColaSinConexion cola;
    late RepositorioFinanzasSupabase repo;
    late DateTime ahora;

    Cuenta cuentaPasivo() => const Cuenta(
      id: 'cuenta-msi',
      nombre: 'MSI ejemplo',
      tipo: TipoCuenta.prestamo,
      libroId: 'libro-1',
    );

    Deuda deuda() => Deuda(
      id: 'deuda-msi',
      libroId: 'libro-1',
      nombre: 'MSI ejemplo',
      tipo: TipoDeuda.msi,
      clase: ClaseDeuda.msi,
      acreedor: 'Tienda de ejemplo',
      montoOriginal: 600000,
      cuentaPasivoId: 'cuenta-msi',
      abono: 50000,
      frecuencia: Frecuencia.mensual,
      calendario: CalendarioConfig.mensual([
        5,
      ], regla: ReglaDiaInhabil.sinCambio),
      permitePagoAnticipado: false,
    );

    Msi msi() => Msi(
      id: 'msi-1',
      libroId: 'libro-1',
      deudaId: 'deuda-msi',
      tarjetaDeudaId: 'tarjeta-1',
      cuentaPasivoId: 'cuenta-msi',
      comercio: 'Tienda de ejemplo',
      fechaCompra: Fecha(2026, 12, 1),
      montoTotal: 600000,
      mensualidades: 12,
    );

    setUp(() async {
      fuente = FuenteTablasEnMemoria();
      enviador = _EnviadorQueEspera();
      base = BaseLocal.enMemoria();
      ahora = DateTime.utc(2026, 12, 9, 12);
      cola = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
      );
      repo = RepositorioFinanzasSupabase(
        fuente: fuente,
        cola: cola,
        hogarId: 'hogar-1',
        personaId: 'persona-1',
        esperaSubida: const Duration(milliseconds: 50),
      );
      addTearDown(base.close);
      addTearDown(repo.cerrar);
      await repo.cargar();
    });

    test('crearMsiCompleto: UN registro `finanzas.msi` con ficha, antes y '
        'después; nada va directo al servidor', () async {
      final r = await repo.crearMsiCompleto(
        cuentaPasivo: cuentaPasivo(),
        deuda: deuda(),
        msi: msi(),
      );
      expect(r, ResultadoEscritura.enCola);
      final regs = await cola.registros();
      expect(regs, hasLength(1));
      expect(regs.single.tipo, 'finanzas.msi');
      expect(regs.single.id, 'msi-1');
      final carga = jsonDecode(regs.single.carga) as Map;
      expect(carga['via'], 'manual');
      expect(carga['pagadas_al_crear'], 0);
      expect(
        [for (final p in carga['_antes'] as List) (p as Map)['tabla']],
        ['fin_cuentas', 'fin_deudas'],
      );
      // El camino directo ya no existe: nada se escribió en las tablas.
      expect(fuente.tabla(TablasFinanzas.msi), isEmpty);
      expect(fuente.tabla(TablasFinanzas.cuentas), isEmpty);
      expect(fuente.tabla(TablasFinanzas.deudas), isEmpty);
    });

    test('mientras espera en la cola, recargar la sigue mostrando; si queda en '
        '«Por revisar» desaparece sin dejar restos', () async {
      await repo.crearMsiCompleto(
        cuentaPasivo: cuentaPasivo(),
        deuda: deuda(),
        msi: msi(),
      );
      var datos = (await repo.cargar()).datos;
      expect(datos.msi.map((m) => m.id), ['msi-1']);
      expect(datos.deudas.map((d) => d.id), contains('deuda-msi'));
      expect(datos.cuentas.map((c) => c.id), contains('cuenta-msi'));

      // El servidor la rechaza al cabo de ~24 h.
      enviador.resultado = ResultadoEnvio.rechazado;
      ahora = ahora.add(const Duration(days: 2));
      await cola.procesar();
      datos = (await repo.cargar()).datos;
      expect(datos.msi, isEmpty);
      expect(datos.deudas.map((d) => d.id), isNot(contains('deuda-msi')));
      expect(datos.cuentas.map((c) => c.id), isNot(contains('cuenta-msi')));
      expect(await cola.requierenAtencion(), hasLength(1));
    });

    VinculoEstadoCuenta vinculoMsi({ComoVinculo como = ComoVinculo.difiere}) =>
        VinculoEstadoCuenta.deMsi(
          id: 'vin-1',
          libroId: 'libro-1',
          deudaId: 'tarjeta-1',
          fechaCorte: Fecha(2026, 12, 15),
          msiId: 'msi-1',
          resultado: ResultadoVinculo.conciliado,
          como: como,
          registradoPor: 'persona-1',
          registradoEn: DateTime.utc(2026, 12, 16),
        );

    test('el vínculo de un MSI sube por la cola con msi_id y como=difiere; '
        'el de un movimiento sigue directo', () async {
      await repo.crearMsiCompleto(
        cuentaPasivo: cuentaPasivo(),
        deuda: deuda(),
        msi: msi(),
      );
      await repo.agregarVinculosEstadoCuenta([
        vinculoMsi(),
        VinculoEstadoCuenta(
          id: 'vin-2',
          libroId: 'libro-1',
          deudaId: 'tarjeta-1',
          fechaCorte: Fecha(2026, 12, 15),
          movimientoId: 'mov-1',
          resultado: ResultadoVinculo.enEspera,
          como: ComoVinculo.marcadoPorPersona,
          registradoPor: 'persona-1',
          registradoEn: DateTime.utc(2026, 12, 16),
        ),
      ]);
      final regs = await cola.registros();
      expect(regs.map((r) => r.tipo), ['finanzas.msi', 'finanzas.vinculo_estado_cuenta']);
      final carga = jsonDecode(regs.last.carga) as Map;
      expect(carga['msi_id'], 'msi-1');
      expect(carga.containsKey('movimiento_id'), isFalse);
      expect(carga['como'], 'difiere');
      expect(carga['resultado'], 'conciliado');
      // El del movimiento fue directo, con movimiento_id.
      final directo = fuente.tabla(TablasFinanzas.vinculosEstadoCuenta);
      expect(directo, hasLength(1));
      expect(directo.single['movimiento_id'], 'mov-1');
      expect(directo.single.containsKey('msi_id'), isFalse);
      // Mientras espera, se ve al recargar y se lee de vuelta con su msi.
      final v = (await repo.cargar()).datos.vinculosEstadoCuenta
          .singleWhere((x) => x.id == 'vin-1');
      expect(v.esDeMsi, isTrue);
      expect(v.msiId, 'msi-1');
      expect(v.como, ComoVinculo.difiere);
    });

    test('si la ficha del MSI queda en «Por revisar», su vínculo se descarta '
        'con ella (no sube nunca)', () async {
      await repo.crearMsiCompleto(
        cuentaPasivo: cuentaPasivo(),
        deuda: deuda(),
        msi: msi(),
      );
      await repo.agregarVinculosEstadoCuenta([vinculoMsi()]);
      enviador.resultado = ResultadoEnvio.rechazado;
      ahora = ahora.add(const Duration(days: 2));
      await cola.procesar();
      // La ficha queda en «Por revisar»; el vínculo se descarta al cargar.
      final datos = (await repo.cargar()).datos;
      expect(datos.vinculosEstadoCuenta, isEmpty);
      final v = (await cola.registros()).singleWhere((r) => r.id == 'vin-1');
      expect(v.estado, EstadoPendiente.descartado);
    });

    test('«como = difiere» solo vale con un MSI conciliado', () {
      expect(
        () => filaVinculoEstadoCuenta(
          VinculoEstadoCuenta.deMsi(
            id: 'x',
            libroId: 'l',
            deudaId: 'd',
            fechaCorte: Fecha(2026, 12, 15),
            msiId: 'm',
            resultado: ResultadoVinculo.fuera,
            como: ComoVinculo.manual,
            registradoPor: 'p',
            registradoEn: DateTime.utc(2026, 12, 16),
          ),
          hogarId: 'h',
        )['como'],
        returnsNormally,
      );
      // Una fila de `difiere` sin MSI no se arma (el servidor la rechazaría con
      // 23514).
      expect(
        () => VinculoEstadoCuenta(
          id: 'x',
          libroId: 'l',
          deudaId: 'd',
          fechaCorte: Fecha(2026, 12, 15),
          movimientoId: 'mov',
          resultado: ResultadoVinculo.conciliado,
          como: ComoVinculo.difiere,
          registradoPor: 'p',
          registradoEn: DateTime.utc(2026, 12, 16),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    group('darDeBajaMsi llama a fin_msi_dar_de_baja', () {
      test('con el id de anulación y el motivo, y responde ya_estaba', () async {
        fuente.funciones[TablasFinanzas.msiDarDeBaja] = (p) => {
          'msi_id': p['p_msi_id'],
          'anulacion_id': p['p_anulacion_id'],
          'ya_estaba': false,
        };
        final ya = await repo.darDeBajaMsi(
          msiId: 'msi-1',
          motivo: 'Error mío',
          anulacionId: 'anul-1',
        );
        expect(ya, isFalse);
        final llamada = fuente.llamadas.singleWhere(
          (l) => l.$1 == 'fin_msi_dar_de_baja',
        );
        expect(llamada.$2, {
          'p_msi_id': 'msi-1',
          'p_motivo': 'Error mío',
          'p_anulacion_id': 'anul-1',
        });
        fuente.funciones[TablasFinanzas.msiDarDeBaja] = (_) => {
          'ya_estaba': true,
        };
        expect(
          await repo.darDeBajaMsi(
            msiId: 'msi-1',
            motivo: 'Error mío',
            anulacionId: 'anul-1',
          ),
          isTrue,
        );
      });

      for (final (codigo, texto, esperado) in [
        ('42501', 'permission denied for table fin_msi', mensajeBajaMsiSinPermiso),
        ('23514', 'El motivo necesita al menos 3 caracteres visibles.', mensajeBajaMsiMotivo),
        ('22023', 'Esta compra a meses tiene movimientos (pagos o ajustes). Anúlalos primero y vuelve a darla de baja.', mensajeBajaMsiConPagos),
        ('55000', 'El libro está archivado: no admite movimientos nuevos.', mensajeBajaMsiArchivado),
        ('23505', 'Ese id ya es de otro movimiento.', mensajeBajaMsiIdRepetido),
      ]) {
        test('$codigo se traduce y no enseña códigos', () async {
          fuente.funciones[TablasFinanzas.msiDarDeBaja] = (_) => throw ErrorFinanzas(
            'texto del servidor',
            codigoServidor: codigo,
            mensajeServidor: texto,
          );
          await expectLater(
            repo.darDeBajaMsi(
              msiId: 'msi-1',
              motivo: 'Error mío',
              anulacionId: 'anul-1',
            ),
            throwsA(
              isA<ErrorFinanzas>()
                  .having((e) => e.mensaje, 'mensaje', esperado)
                  .having((e) => e.mensaje, 'sin código', isNot(contains(codigo))),
            ),
          );
        });
      }

      test('sin señal avisa que necesita conexión', () async {
        fuente.sinSenal = true;
        await expectLater(
          repo.darDeBajaMsi(
            msiId: 'msi-1',
            motivo: 'Error mío',
            anulacionId: 'anul-1',
          ),
          throwsA(isA<ErrorFinanzas>().having((e) => e.sinConexion, 'sinConexion', isTrue)),
        );
      });
    });
  });

  group('crearMsiCompleto con el enviador real y la función fin_msi_crear', () {
    late PostgrestSimulado servidor;
    late SupabaseClient cliente;
    late BaseLocal base;
    late ColaSinConexion cola;
    late RepositorioFinanzasSupabase repo;
    late DateTime ahora;

    const cuenta = Cuenta(
      id: 'cuenta-msi',
      nombre: 'MSI ejemplo',
      tipo: TipoCuenta.prestamo,
      libroId: 'libro-1',
    );
    final deuda = Deuda(
      id: 'deuda-msi',
      libroId: 'libro-1',
      nombre: 'MSI ejemplo',
      tipo: TipoDeuda.msi,
      clase: ClaseDeuda.msi,
      acreedor: 'Tienda de ejemplo',
      montoOriginal: 600000,
      cuentaPasivoId: 'cuenta-msi',
      abono: 50000,
      frecuencia: Frecuencia.mensual,
      calendario: CalendarioConfig.mensual([
        5,
      ], regla: ReglaDiaInhabil.sinCambio),
      permitePagoAnticipado: false,
    );
    final ficha = Msi(
      id: 'msi-1',
      libroId: 'libro-1',
      deudaId: 'deuda-msi',
      tarjetaDeudaId: 'tarjeta-1',
      cuentaPasivoId: 'cuenta-msi',
      comercio: 'Tienda de ejemplo',
      fechaCompra: Fecha(2026, 12, 1),
      montoTotal: 600000,
      mensualidades: 12,
    );

    setUp(() async {
      servidor = await PostgrestSimulado.iniciar()
        ..exigirDependenciasDeMsi = true;
      servidor
        ..sembrar('fin_deudas', {'id': 'tarjeta-1', 'hogar_id': 'hogar-1'});
      cliente = await servidor.cliente('uid-ana');
      base = BaseLocal.enMemoria();
      ahora = DateTime.utc(2026, 12, 9, 12);
      cola = ColaSinConexion(
        base: base,
        enviador: EnviadorSupabase(cliente, tablas: tablasDeLaColaFinanzas),
        reloj: () => ahora,
      );
      repo = RepositorioFinanzasSupabase(
        fuente: FuenteTablasEnMemoria(),
        cola: cola,
        hogarId: 'hogar-1',
        personaId: 'persona-1',
        esperaSubida: const Duration(seconds: 5),
      );
      await repo.cargar();
    });

    tearDown(() async {
      await repo.cerrar();
      await cliente.dispose();
      await base.close();
      await servidor.cerrar();
    });

    test('cabe: una sola llamada, queda guardado y subido', () async {
      servidor.disponiblePorTarjetaDeuda['tarjeta-1'] = 600000;
      final r = await repo.crearMsiCompleto(
        cuentaPasivo: cuenta,
        deuda: deuda,
        msi: ficha,
      );
      expect(r, ResultadoEscritura.guardado);
      expect(
        [for (final p in servidor.peticiones) '${p.metodo} ${p.tabla}'],
        ['POST fin_msi_crear'],
      );
      expect(servidor.idsDe('fin_msi'), ['msi-1']);
      expect(servidor.idsDe('fin_cuentas'), ['cuenta-msi']);
      expect(servidor.idsDe('fin_deudas'), containsAll(['deuda-msi']));
    });

    test('FN001: se ve con su cuenta y su deuda mientras espera y el servidor '
        'no guarda nada; a las ~24 h desaparece sin restos', () async {
      servidor.disponiblePorTarjetaDeuda['tarjeta-1'] = 100000;
      final r = await repo.crearMsiCompleto(
        cuentaPasivo: cuenta,
        deuda: deuda,
        msi: ficha,
      );
      expect(r, ResultadoEscritura.enCola);
      var datos = (await repo.cargar()).datos;
      expect(datos.msi.map((m) => m.id), ['msi-1']);
      expect(datos.deudas.map((d) => d.id), contains('deuda-msi'));
      expect(datos.cuentas.map((c) => c.id), contains('cuenta-msi'));
      expect(servidor.idsDe('fin_msi'), isEmpty);
      expect(servidor.idsDe('fin_cuentas'), isEmpty);
      expect(servidor.idsDe('fin_deudas'), ['tarjeta-1']);

      // Pasan ~24 h de reintentos: queda en «Por revisar».
      for (var i = 0; i < 60; i++) {
        final reg = (await cola.registros()).singleWhere(
          (x) => x.id == 'msi-1',
        );
        if (reg.estado != EstadoPendiente.pendiente) break;
        ahora = reg.siguienteIntento ?? ahora.add(const Duration(hours: 1));
        await cola.procesar();
      }
      final reg = (await cola.registros()).singleWhere((x) => x.id == 'msi-1');
      expect(reg.estado, EstadoPendiente.rechazado);
      expect(reg.ultimoError, motivoLimiteTarjetaExcedido);
      datos = (await repo.cargar()).datos;
      expect(datos.msi, isEmpty);
      expect(datos.cuentas.map((c) => c.id), isNot(contains('cuenta-msi')));
      expect(datos.deudas.map((d) => d.id), isNot(contains('deuda-msi')));
      // Nada que limpiar en el servidor.
      expect(servidor.idsDe('fin_cuentas'), isEmpty);
      expect(servidor.idsDe('fin_deudas'), ['tarjeta-1']);
      expect(servidor.idsDe('fin_msi'), isEmpty);
    });

    test('sin permiso (42501): ErrorFinanzas legible, sin códigos, y no queda '
        'a la vista', () async {
      servidor.fallar(
        funcionCrearMsi,
        const ErrorForzado(
          '42501',
          'permission denied for table fin_msi',
          estado: 403,
        ),
      );
      await expectLater(
        repo.crearMsiCompleto(cuentaPasivo: cuenta, deuda: deuda, msi: ficha),
        throwsA(
          isA<ErrorFinanzas>().having(
            (e) => e.mensaje,
            'mensaje',
            allOf(contains('Por revisar'), isNot(contains('42501'))),
          ),
        ),
      );
      expect((await repo.cargar()).datos.msi, isEmpty);
      final reg = (await cola.registros()).single;
      expect(reg.estado, EstadoPendiente.rechazado);
      expect(reg.ultimoError, motivoMsiSinPermiso);
      expect(servidor.idsDe('fin_msi'), isEmpty);
    });

    test('el vínculo de un MSI sube después de la ficha cuando cabe', () async {
      servidor.disponiblePorTarjetaDeuda['tarjeta-1'] = 100000;
      await repo.crearMsiCompleto(
        cuentaPasivo: cuenta,
        deuda: deuda,
        msi: ficha,
      );
      await repo.agregarVinculosEstadoCuenta([
        VinculoEstadoCuenta.deMsi(
          id: 'vin-1',
          libroId: 'libro-1',
          deudaId: 'tarjeta-1',
          fechaCorte: Fecha(2026, 12, 15),
          msiId: 'msi-1',
          resultado: ResultadoVinculo.conciliado,
          como: ComoVinculo.difiere,
          registradoPor: 'persona-1',
          registradoEn: DateTime.utc(2026, 12, 16),
        ),
      ]);
      expect(servidor.idsDe('fin_vinculos_estado_cuenta'), isEmpty);
      servidor.disponiblePorTarjetaDeuda['tarjeta-1'] = 600000;
      ahora = ahora.add(const Duration(hours: 2));
      await cola.procesar();
      expect(servidor.idsDe('fin_msi'), ['msi-1']);
      expect(servidor.idsDe('fin_vinculos_estado_cuenta'), ['vin-1']);
    });
  });
}
