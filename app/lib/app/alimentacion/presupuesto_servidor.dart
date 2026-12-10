/// El repositorio del presupuesto de comida simple con la sesión real. Vive en la
/// capa de la app para que el módulo no importe `nucleo/sesion` ni la red
/// (guardia D3 de la revisión F4): el módulo solo recibe la interfaz.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../diseno/proveedores.dart' show relojProvider;
import '../../modulos/alimentacion/datos/presupuesto_simple.dart';
import '../../modulos/finanzas/datos/fuente_tablas.dart';
import '../../nucleo/cola/proveedores_cola.dart';
import '../../nucleo/seguridad/proveedores_seguridad.dart';
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../sesion_efectiva.dart';
import 'copia_presupuesto.dart';
import 'repositorio_presupuesto_servidor.dart';

/// El repositorio del servidor con el cliente de la persona activa (en la
/// tablet, la que entró con su PIN), o `null` si no hay sesión real con hogar
/// (demostración o sin sesión). Quién puede usarlo lo decide la matriz de
/// permisos (`repositorioPresupuestoServidorProvider`); aquí solo se arma.
final repositorioPresupuestoDelServidorProvider =
    Provider<RepositorioPresupuestoSimple?>((ref) {
      final sesion = ref.watch(sesionEfectivaProvider);
      final servicio = ref.watch(servicioSesionProvider);
      final hogarId = sesion?.hogarId;
      if (sesion == null ||
          servicio is! ServicioSesionSupabase ||
          hogarId == null) {
        return null;
      }
      final reloj = ref.read(relojProvider);
      return RepositorioPresupuestoSimpleServidor(
        fuente: FuenteTablasSupabase(() => servicio.clienteActivo),
        cola: ref.watch(colaSinConexionProvider),
        copia: CopiaLocalPresupuesto(
          ref.watch(almacenSeguroProvider),
          personaId: sesion.persona.id,
          hogarId: hogarId,
          ahora: reloj.ahora,
        ),
        hogarId: hogarId,
        personaId: sesion.persona.id,
        nombre: sesion.persona.nombre,
        ahora: reloj.ahora,
      );
    });
