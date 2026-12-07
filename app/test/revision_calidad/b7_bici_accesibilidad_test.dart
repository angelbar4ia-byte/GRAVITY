// B7 · Revisión de cierre de la bicicleta V1: accesibilidad en las PANTALLAS
// REALES B1 a B9 (CA-B-30; las pruebas de diseño solo miden las maquetas).
//
// Cada pantalla se monta con los casos de uso y los datos de la app (no con la
// maqueta), con letra al 200 %, en el teléfono de 360 dp y en la laptop de
// 1000 dp, y se piden con las guías oficiales de `flutter_test`:
//   - sin desbordes ni excepciones al dibujar;
//   - objetivos táctiles de 48 dp o más (`androidTapTargetGuideline`);
//   - todo lo tocable con etiqueta (`labeledTapTargetGuideline`);
//   - contraste de texto (`textContrastGuideline`).
// La ventana alta (4200 dp) sirve para que el árbol de semántica traiga TODA la
// pantalla (una lista perezosa no construye lo que queda fuera de la vista).
//
// Las que fallan quedan en el grupo `hallazgo` y se describen en el informe.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';

/// Una persona con vida: guía aceptada, bicicleta, agenda, cinco salidas, un
/// mantenimiento hecho, una lista de música, una ruta, el contacto y enlaces.
Future<MundoBici> mundoConVida(TipoEquipoAvisos equipo, DateTime ahora) async {
  final m = MundoBici(ahora: ahora, equipo: equipo);
  await m.listaParaSalir();
  await m.diaTipo();
  await m.servicio.ponerEnMiAgenda();
  for (var i = 5; i >= 1; i--) {
    final f = DateTime(2026, 11, 28).subtract(Duration(days: 7 * i));
    m.ahoraActual = DateTime(f.year, f.month, f.day, 13);
    await m.servicio.guardarSalida(
      SalidaCaptura(
        fecha: f,
        inicioMin: 480,
        duracionMin: 220 + 10 * i,
        distanciaM: 55000 + 1000 * i,
        desnivelM: 300,
        superficie: SuperficieSalida.mixta,
        esfuerzo: 3,
        clima: ClimaSalida.despejado,
      ),
    );
  }
  m.ahoraActual = ahora;
  final d = await m.servicio.cargar();
  await m.servicio.marcarMantenimiento(d, TareaMantenimiento.lubricarCadena);
  await m.servicio.guardarLista(
    nombre: 'Para pedalear (ejemplo)',
    enlace: 'https://musica.ejemplo.test/lista/abc123',
  );
  if (equipoAdmiteUbicacion(equipo)) {
    await m.ubicacion.guardarRuta(
      const RutaLocal(
        id: 'r1',
        nombre: 'Vuelta al cerro (ejemplo)',
        superficie: 'mixta',
        distanciaM: 42000,
        desnivelM: 310,
        tiempoEstMin: 210,
        dificultad: 3,
        tramos: [
          TramoRuta(superficie: 'calle', metros: 12000),
          TramoRuta(superficie: 'terreno', metros: 30000),
        ],
      ),
    );
    await m.ubicacion.guardarContacto(
      const ContactoLocal(nombre: 'Mi contacto', telefono: '+52 55 5555 0188'),
    );
    await m.ubicacion.guardarEnlaces(
      const EnlacesLocales(
        clima: 'https://clima.ejemplo.test/x',
        mapa: 'https://mapas.ejemplo.test/x',
      ),
    );
    await m.servicio.elegirRuta(DateTime(2026, 11, 28), 'r1');
  }
  return m;
}

void main() {
  for (final (ancho, equipo, nombre) in [
    (360.0, TipoEquipoAvisos.telefono, 'teléfono 360 dp'),
    (1000.0, TipoEquipoAvisos.laptop, 'laptop 1000 dp'),
  ]) {
    group('B7 · letra al 200 % en $nombre', () {
      for (final destino in DestinoBici.values) {
        for (final (dia, etiqueta) in [
          (sabado28, 'sábado 7:30'),
          (viernes27, 'viernes 19:45'),
        ]) {
          // Solo Hoy y Planear cambian con el día; el resto se mide una vez.
          if (dia == viernes27 &&
              destino != DestinoBici.hoy &&
              destino != DestinoBici.preparacion) {
            continue;
          }
          testWidgets('${destino.name} · $etiqueta', (t) async {
            final handle = t.ensureSemantics();
            t.platformDispatcher.textScaleFactorTestValue = 2.0;
            addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
            final m = await mundoConVida(equipo, dia);
            addTearDown(m.cerrar);

            // 1) Ventana de teléfono: sin desbordes ni excepciones.
            await montarBici(t, m, destino, tamano: Size(ancho, 800));
            expect(t.takeException(), isNull, reason: 'desborde al 200 %');

            // 2) Ventana alta: toda la pantalla en el árbol de semántica.
            await montarBici(t, m, destino, tamano: Size(ancho, 4200));
            expect(t.takeException(), isNull, reason: 'desborde (ventana alta)');
            // Que no sea vacía: se dibujó con el contenido de la persona.
            // (Rutas en la laptop solo dice «Tus rutas y tu contacto están solo
            // en tu teléfono»: una línea.)
            final soloAviso =
                destino == DestinoBici.rutas && equipo == TipoEquipoAvisos.laptop;
            expect(
              find.byType(Text).evaluate().length,
              soloAviso ? greaterThan(0) : greaterThan(6),
            );
            if (equipo == TipoEquipoAvisos.telefono &&
                (destino == DestinoBici.planear ||
                    destino == DestinoBici.rutas)) {
              expect(find.textContaining('Vuelta al cerro'), findsWidgets);
            }
            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(t, meetsGuideline(textContrastGuideline));
            await t.pumpWidget(const SizedBox());
            await t.pump(const Duration(milliseconds: 50));
            handle.dispose();
          });
        }
      }
    });
  }
}
