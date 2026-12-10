// Cuándo la app usa el repositorio del servidor para el presupuesto de comida:
// solo con una sesión real de Supabase, con hogar, y con una cuenta que la
// matriz de permisos deja ver la lista (dueño, pareja, cuenta maestra, y el
// familiar solo con Papá conectado). Sin eso, se conserva el comportamiento
// honesto de «sin servidor».
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/alimentacion/repositorio_presupuesto_servidor.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/modulos/alimentacion/datos/presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores.dart'
    show alimentacionSinServidorProvider;
import 'package:gravity/modulos/alimentacion/estado/proveedores_presupuesto.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart';
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_supabase.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _EnviadorNulo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.enviado;
}

void main() {
  late BaseLocal base;
  late SupabaseClient cliente;
  late ServicioSesionSupabase servicioReal;

  setUp(() {
    base = BaseLocal.enMemoria();
    cliente = SupabaseClient(
      'http://127.0.0.1:9',
      'llave-publica-de-prueba',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    servicioReal = ServicioSesionSupabase(
      cliente: cliente,
      almacen: AlmacenSeguroEnMemoria(),
      url: 'http://127.0.0.1:9',
      llavePublica: 'llave-publica-de-prueba',
    );
  });

  tearDown(() async {
    await servicioReal.cerrar();
    await cliente.dispose();
    await base.close();
  });

  ProviderContainer contenedor({
    required Rol rol,
    bool maestra = false,
    bool papa = false,
    String? hogar = 'hogar-1',
    bool servicioDeSupabase = true,
    bool sinSesion = false,
  }) {
    final c = ProviderContainer(
      overrides: [
        almacenSeguroProvider.overrideWithValue(AlmacenSeguroEnMemoria()),
        servicioSesionProvider.overrideWithValue(
          servicioDeSupabase ? servicioReal : ServicioSesionFalso(),
        ),
        sesionEfectivaProvider.overrideWithValue(
          sinSesion
              ? null
              : Sesion(
                  persona: const Persona(id: 'ana', nombre: 'Ana'),
                  rol: rol,
                  hogarId: hogar,
                  esMaestra: maestra,
                ),
        ),
        almacenModoPapaProvider.overrideWithValue(
          AlmacenModoPapaMemoria(conectado: papa),
        ),
        baseLocalProvider.overrideWithValue(base),
        colaSinConexionProvider.overrideWith(
          (ref) => ColaSinConexion(base: base, enviador: _EnviadorNulo()),
        ),
        alimentacionSinServidorProvider.overrideWithValue(true),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  RepositorioPresupuestoSimple? servidor(ProviderContainer c) =>
      c.read(repositorioPresupuestoServidorProvider);

  group('con sesión real de Supabase y hogar', () {
    test('el dueño usa el servidor', () {
      expect(
        servidor(contenedor(rol: Rol.dueno)),
        isA<RepositorioPresupuestoSimpleServidor>(),
      );
    });

    test('la pareja usa el servidor', () {
      expect(
        servidor(contenedor(rol: Rol.coadministrador)),
        isA<RepositorioPresupuestoSimpleServidor>(),
      );
    });

    test('la cuenta maestra usa el servidor (solo lectura: lo decide el '
        'servidor)', () {
      expect(
        servidor(contenedor(rol: Rol.coadministrador, maestra: true)),
        isA<RepositorioPresupuestoSimpleServidor>(),
      );
    });

    test('el familiar solo con Papá conectado (D32)', () {
      expect(servidor(contenedor(rol: Rol.familiar)), isNull);
      expect(
        servidor(contenedor(rol: Rol.familiar, papa: true)),
        isA<RepositorioPresupuestoSimpleServidor>(),
      );
    });

    test('el cuidador y la cuenta Casa nunca (D14, D28)', () {
      expect(servidor(contenedor(rol: Rol.cuidador)), isNull);
      expect(servidor(contenedor(rol: Rol.casa)), isNull);
      expect(servidor(contenedor(rol: Rol.casa, papa: true)), isNull);
    });
  });

  group('sin servidor', () {
    test('sin hogar no hay repositorio', () {
      expect(servidor(contenedor(rol: Rol.dueno, hogar: null)), isNull);
    });

    test('sin sesión no hay repositorio', () {
      expect(servidor(contenedor(rol: Rol.dueno, sinSesion: true)), isNull);
    });

    test('con el servicio de demostración no hay repositorio', () {
      expect(
        servidor(contenedor(rol: Rol.dueno, servicioDeSupabase: false)),
        isNull,
      );
    });

    test('sin repositorio del servidor, la app dice «sin servidor» y no '
        'inventa datos', () {
      final c = contenedor(rol: Rol.dueno, servicioDeSupabase: false);
      final repo = c.read(repositorioPresupuestoSimpleProvider);
      expect(repo.disponible, isFalse);
    });

    test('con servidor, la app lo usa', () {
      final c = contenedor(rol: Rol.dueno);
      expect(
        c.read(repositorioPresupuestoSimpleProvider),
        isA<RepositorioPresupuestoSimpleServidor>(),
      );
    });
  });
}
