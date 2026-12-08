/// Maquetas del **modo pareja o equipo de la bici**: cada pantalla armada
/// **solo con los componentes de diseño** y datos de ejemplo inventados. El
/// agente de Hábitos las usa como guía de composición (la tarjeta va en
/// Planear y en Ajustes de la bicicleta; las filas, en Planear y en Hoy; el
/// aviso, en «Por revisar») y las pruebas las miden (estilos, claro y oscuro,
/// letra al doble, 48 dp). No hay lógica: los toques no hacen nada.
///
/// La fase `noDisponible` (tablet pública) **no dibuja nada**: su maqueta
/// muestra solo un rótulo fuera del componente.
library;

import 'package:flutter/material.dart';

import '../../nucleo/contratos/roles.dart';
import '../tema_modulo.dart';
import '../valores_diseno.dart';
import 'aviso_activar_pareja.dart';
import 'piezas_pareja.dart';
import 'salida_pareja.dart';
import 'tarjeta_modo_pareja.dart';
import 'tipos_pareja.dart';

/// Las pantallas y estados del modo pareja.
enum PantallaMaquetaPareja {
  p1Apagado('P1 · Modo pareja apagado'),
  p1VariasCandidatas('P1 · Apagado, con varias personas para elegir'),
  p1Laptop('P1 · Apagado en la laptop: solo ver y dejar de compartir'),
  p2Esperando('P2 · Esperando a que acepte'),
  p3ConOferta('P3 · Con una oferta'),
  p4Activo('P4 · Activo: la salida de mi pareja y la mía'),
  p5PorCompartir('P5 · Activo, mi salida por compartir (sin señal)'),
  p6Confirmacion('P6 · Confirmar que dejo de compartir'),
  p7Estados('P7 · Sin conexión, cargando y error'),
  p8NoDisponible('P8 · No disponible: no se dibuja nada'),
  p9AvisoActivar('P9 · Aviso «Activa el modo pareja»');

  const PantallaMaquetaPareja(this.titulo);

  final String titulo;
}

/// Una pantalla de maqueta con datos de ejemplo.
class MaquetaPareja extends StatelessWidget {
  const MaquetaPareja({super.key, required this.pantalla, this.hoy});

  final PantallaMaquetaPareja pantalla;

  /// El día de hoy (pruebas). Por omisión, martes 8 de diciembre de 2026.
  final DateTime? hoy;

  @override
  Widget build(BuildContext context) {
    final dia = hoy ?? DateTime(2026, 12, 8);
    final cuerpo = switch (pantalla) {
      PantallaMaquetaPareja.p1Apagado => const _P1Apagado(),
      PantallaMaquetaPareja.p1VariasCandidatas => const _P1Varias(),
      PantallaMaquetaPareja.p1Laptop => const _P1Laptop(),
      PantallaMaquetaPareja.p2Esperando => const _P2Esperando(),
      PantallaMaquetaPareja.p3ConOferta => const _P3ConOferta(),
      PantallaMaquetaPareja.p4Activo => _P4Activo(hoy: dia),
      PantallaMaquetaPareja.p5PorCompartir => _P5PorCompartir(hoy: dia),
      PantallaMaquetaPareja.p6Confirmacion => const _P6Confirmacion(),
      PantallaMaquetaPareja.p7Estados => const _P7Estados(),
      PantallaMaquetaPareja.p8NoDisponible => const _P8NoDisponible(),
      PantallaMaquetaPareja.p9AvisoActivar => const _P9Aviso(),
    };
    return TemaModulo(
      modulo: Modulo.habitos,
      child: Builder(
        builder: (context) {
          final v = ValoresDiseno.de(context);
          return ColoredBox(
            color: v.fondo,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(pantalla.titulo, style: v.titulo(tamano: 22)),
                    ),
                    SizedBox(height: v.espacio * 2),
                    cuerpo,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// --- Datos de ejemplo (inventados) -------------------------------------------

const _marina = OfertaParejaVista(id: 'persona-1', nombre: 'Marina');
const _lucia = OfertaParejaVista(id: 'persona-2', nombre: 'Lucía');

/// La salida de mi pareja: sábado 12 de diciembre, 8:00, unas 4 h.
final _salidaDeMarina = SalidaParejaVista(
  fecha: DateTime(2026, 12, 12),
  inicioMin: 480,
  duracionMin: 240,
  nombre: 'Marina',
);

/// La mía: el mismo sábado, 8:00, unas 4 h.
final _miSalida = SalidaParejaVista(
  fecha: DateTime(2026, 12, 12),
  inicioMin: 480,
  duracionMin: 240,
);

final _miSalidaPorCompartir = SalidaParejaVista(
  fecha: DateTime(2026, 12, 12),
  inicioMin: 480,
  duracionMin: 240,
  porCompartir: true,
);

class _P1Apagado extends StatelessWidget {
  const _P1Apagado();

  @override
  Widget build(BuildContext context) => TarjetaModoPareja(
    fase: FasePareja.apagado,
    candidatas: const [_marina],
    alConceder: (_) {},
  );
}

class _P1Varias extends StatelessWidget {
  const _P1Varias();

  @override
  Widget build(BuildContext context) => TarjetaModoPareja(
    fase: FasePareja.apagado,
    candidatas: const [_marina, _lucia],
    alConceder: (_) {},
  );
}

class _P1Laptop extends StatelessWidget {
  const _P1Laptop();

  @override
  Widget build(BuildContext context) => const TarjetaModoPareja(
    fase: FasePareja.apagado,
    candidatas: [_marina],
    puedeActivar: false,
  );
}

class _P2Esperando extends StatelessWidget {
  const _P2Esperando();

  @override
  Widget build(BuildContext context) => TarjetaModoPareja(
    fase: FasePareja.esperando,
    invitadaA: 'Marina',
    alRevocar: () {},
  );
}

class _P3ConOferta extends StatelessWidget {
  const _P3ConOferta();

  @override
  Widget build(BuildContext context) => TarjetaModoPareja(
    fase: FasePareja.conOferta,
    ofertas: const [_marina],
    alConceder: (_) {},
    alRechazar: (_) {},
  );
}

class _P4Activo extends StatelessWidget {
  const _P4Activo({required this.hoy});

  final DateTime hoy;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TarjetaModoPareja(
        fase: FasePareja.activo,
        nombreDeLaPareja: 'Marina',
        alRevocar: () {},
      ),
      const SizedBox(height: 12),
      FilaSalidaDeLaPareja(salida: _salidaDeMarina, hoy: hoy),
      const SizedBox(height: 12),
      FilaMiSalidaCompartida(salida: _miSalida, hoy: hoy),
    ],
  );
}

class _P5PorCompartir extends StatelessWidget {
  const _P5PorCompartir({required this.hoy});

  final DateTime hoy;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TarjetaModoPareja(
        fase: FasePareja.activo,
        nombreDeLaPareja: 'Marina',
        alRevocar: () {},
      ),
      const SizedBox(height: 12),
      FilaMiSalidaCompartida(salida: _miSalidaPorCompartir, hoy: hoy),
      const SizedBox(height: 12),
      const FilaSalidaDeLaPareja(
        estado: EstadoVistaPareja.sinConexion,
        mensajes: MensajesEstadoPareja(
          sinConexion: 'Sin conexión. No se pudo ver la salida de tu pareja.',
        ),
      ),
    ],
  );
}

class _P6Confirmacion extends StatelessWidget {
  const _P6Confirmacion();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _PanelDeMaqueta(
        child: ConfirmacionDejarDeCompartir(
          nombre: 'Marina',
          alConfirmar: () {},
          alCancelar: () {},
        ),
      ),
      const SizedBox(height: 16),
      _PanelDeMaqueta(
        child: ConfirmacionDejarDeCompartir(
          esperando: true,
          alConfirmar: () {},
          alCancelar: () {},
        ),
      ),
    ],
  );
}

class _P7Estados extends StatelessWidget {
  const _P7Estados();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TarjetaModoPareja(fase: FasePareja.sinConexion, alReintentar: () {}),
      const SizedBox(height: 12),
      const TarjetaModoPareja(
        fase: FasePareja.apagado,
        estado: EstadoVistaPareja.cargando,
      ),
      const SizedBox(height: 12),
      TarjetaModoPareja(
        fase: FasePareja.apagado,
        estado: EstadoVistaPareja.error,
        alReintentar: () {},
      ),
      const SizedBox(height: 12),
      const FilaSalidaDeLaPareja(),
    ],
  );
}

class _P8NoDisponible extends StatelessWidget {
  const _P8NoDisponible();

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'En la tablet de la casa el modo pareja no se dibuja. Debajo de esta '
          'línea el componente no pinta nada.',
          style: v.lectura(tamano: 14, color: v.texto),
        ),
        SizedBox(height: v.espacio * 1.5),
        const TarjetaModoPareja(fase: FasePareja.noDisponible),
        Text(
          'Fin de la pantalla.',
          style: v.lectura(tamano: 14, color: v.textoTenue),
        ),
      ],
    );
  }
}

class _P9Aviso extends StatelessWidget {
  const _P9Aviso();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AvisoActivaModoPareja(alIrAlModo: () {}),
      const SizedBox(height: 12),
      const AvisoActivaModoPareja(puedeActivar: false),
    ],
  );
}

/// Un panel con el color y el borde del tema para mostrar de corrido el
/// contenido de un diálogo.
class _PanelDeMaqueta extends StatelessWidget {
  const _PanelDeMaqueta({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: v.panel,
        border: Border.all(color: v.borde, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioGrande),
      ),
      child: child,
    );
  }
}
