/// Proveedores de «Bicicleta» para la app (Fase 8, B3). B5 los usa para guardar,
/// leer, programar los avisos, abrir enlaces, llamar al contacto y proteger las
/// rutas.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modulos/habitos/bicicleta/casos_uso/copia_local_bici.dart';
import '../../nucleo/avisos/recordatorios_habitos.dart'
    show FuenteDeRecordatoriosHabitos;
import '../../nucleo/avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../../nucleo/bici/enlaces_externos.dart';
import '../../nucleo/bici/recordatorios_bici.dart';
import '../../nucleo/bici/repositorio_bici.dart';
import '../../nucleo/bici/ubicacion_local.dart';
import '../../nucleo/cola/proveedores_cola.dart';
import '../../nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import '../avisos/con_avisos.dart';
import '../sensibles/sensibles.dart';
import '../sesion_efectiva.dart';

// La pantalla encendida es **la del gimnasio** (canal nativo ya aprobado y
// construido; decisión del dueño del 25/nov/2026, también en tablets Android):
// el cronómetro de la V1 no la necesita (cuenta por instantes), pero B5 la tiene
// a la mano con `ref.read(pantallaEncendidaProvider).pedir()`.
export '../../nucleo/gimnasio/pantalla_encendida.dart'
    show PantallaEncendida, pantallaEncendidaProvider;
export '../../nucleo/bici/enlaces_externos.dart'
    show
        AbridorDeEnlaces,
        AbridorNulo,
        AbridorUrlLauncher,
        ContactoDeEmergencia,
        EnlacesExternos;

/// Tablas locales y cola de la bicicleta y de la música: **local primero**; cada
/// cambio se encola con los tipos `habitos.bici_*` y `habitos.musica_lista`.
final repositorioBiciProvider = Provider<RepositorioBici>(
  (ref) => RepositorioBici(
    ref.watch(baseLocalProvider),
    cola: ref.watch(colaSinConexionProvider),
  ),
);

/// Las rutas, el contacto y los enlaces de quien está en pantalla, **solo en este
/// equipo**; `null` si nadie ha entrado. En la laptop y en la tablet pública no
/// los guarda ni los muestra (`equipoAdmiteUbicacion`).
final ubicacionLocalProvider = Provider<UbicacionLocal?>((ref) {
  final persona = ref.watch(sesionEfectivaProvider)?.persona.id;
  if (persona == null) return null;
  final TipoEquipoAvisos equipo = ref.watch(tipoEquipoAvisosProvider);
  return UbicacionLocal(
    llaves: ref.watch(llavesHabitosProvider),
    sobres: ref.watch(almacenDeSobresProvider),
    modos: ref.watch(modosLocalesProvider),
    persona: persona,
    equipoLaAdmite: () => equipoAdmiteUbicacion(equipo),
  );
});

/// Quien abre enlaces de otras apps (`https`, `tel`, `sms`, `geo`). El arranque
/// pone `url_launcher`; por omisión (pruebas, demostración) no abre nada.
final abridorDeEnlacesProvider = Provider<AbridorDeEnlaces>(
  (ref) => const AbridorNulo(),
);

final enlacesExternosProvider = Provider<EnlacesExternos>(
  (ref) => EnlacesExternos(ref.watch(abridorDeEnlacesProvider)),
);

/// Llamar o escribir al contacto (un toque; nunca envía nada solo).
final contactoDeEmergenciaProvider = Provider<ContactoDeEmergencia>(
  (ref) => ContactoDeEmergencia(ref.watch(enlacesExternosProvider)),
);

/// ¿La persona ya puso la salida o la preparación de la bicicleta en su agenda?
/// Con bloques en la agenda, esos bloques ya recuerdan y los avisos propios de
/// la bicicleta no se duplican (spec 4.1 y 4.12). **B5 lo sobrescribe** al
/// armar «Poner en mi agenda»; por omisión, no hay bloques.
final hayBloquesDeBiciProvider = Provider<Future<bool> Function()>(
  (ref) =>
      () async => false,
);

/// Los avisos locales de la bicicleta («Prepara tu bici para mañana» el
/// viernes y «Hora de tu salida en bici» el sábado), con títulos genéricos.
/// El arranque los suma a los recordatorios de Hábitos
/// (`fuentesExtraDeRecordatoriosProvider`).
final fuenteDeRecordatoriosBiciProvider =
    Provider<FuenteDeRecordatoriosHabitos>(
      (ref) => FuenteDeRecordatoriosBici(
        () => ref.read(repositorioBiciProvider),
        persona: () => ref.read(sesionEfectivaProvider)?.persona.id,
        hayBloquesDeBici: ref.watch(hayBloquesDeBiciProvider),
        // La hora que la persona eligió sin agenda (copia local de este equipo).
        horaSalidaMin: () async {
          final persona = ref.read(sesionEfectivaProvider)?.persona.id;
          if (persona == null) return null;
          return CopiaLocalBici(
            ref.read(almacenSeguroProvider),
            persona,
          ).horaSalidaMin();
        },
      ),
    );
