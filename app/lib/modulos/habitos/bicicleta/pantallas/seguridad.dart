/// B8 · Seguridad y contacto (4.4, 7.2; CA-B-33): los textos fijos, el contacto
/// de confianza y el número de emergencias.
///
/// - **Todo contenido de seguridad nace `borrador`:** «Contenido en revisión».
/// - **GRAVITY no vigila la salida** y se dice con esas palabras.
/// - El contacto vive **solo en el teléfono** (`UbicacionLocal`); *Llamar* abre el
///   marcador y *Avisar mi hora de regreso* abre la aplicación de mensajes con el
///   texto: **la persona toca Llamar o Enviar**, la app no envía nada sola ni
///   pide permisos de SMS ni de contactos.
/// - En la laptop solo se ven los textos.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_bicicleta.dart'
    show contactoDeEmergenciaProvider, ubicacionLocalProvider;
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';

/// Los consejos de seguridad (4.4), con sus iconos. La línea fija «Esta guía no
/// sustituye tu prudencia…» la agrega la propia tarjeta.
List<ui.ConsejoSeguridadVista> consejosDeSeguridad() => const [
  ui.ConsejoSeguridadVista(
    titulo: 'Si te sientes mal',
    texto: dom.MensajesBici.siTeSientesMal,
    icono: Icons.health_and_safety_outlined,
  ),
  ui.ConsejoSeguridadVista(
    titulo: 'En calle',
    texto: dom.MensajesBici.seguridadCalle,
    icono: Icons.traffic_outlined,
  ),
  ui.ConsejoSeguridadVista(
    titulo: 'En terreno',
    texto: dom.MensajesBici.seguridadTerreno,
    icono: Icons.terrain,
  ),
  ui.ConsejoSeguridadVista(
    titulo: 'Tu hora de regreso',
    texto: dom.MensajesBici.horaDeRegreso,
    icono: Icons.schedule,
  ),
  ui.ConsejoSeguridadVista(
    titulo: 'Agua y comida',
    texto: dom.MensajesBici.aguaYComida,
    icono: Icons.water_drop_outlined,
  ),
  ui.ConsejoSeguridadVista(
    titulo: 'Emergencias',
    texto: dom.MensajesBici.emergencia,
    icono: Icons.call,
  ),
];

class PantallaSeguridad extends ConsumerWidget {
  const PantallaSeguridad({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.seguridad,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : _Cuerpo(servicio: servicio),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.servicio});

  final ServicioBicicleta servicio;

  Future<void> _editarContacto(
    BuildContext context,
    WidgetRef ref,
    ContactoLocal? actual,
  ) async {
    final u = ref.read(ubicacionLocalProvider);
    if (u == null) return;
    final nombre = TextEditingController(text: actual?.nombre ?? '');
    final tel = TextEditingController(text: actual?.telefono ?? '');
    final msg = TextEditingController(text: actual?.mensaje ?? '');
    String? error;
    final res = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text(TextosHabitosBici.contactoTitulo),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('contacto-nombre'),
                  controller: nombre,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: TextosHabitosBici.nombreContacto,
                  ),
                ),
                TextField(
                  key: const ValueKey('contacto-telefono'),
                  controller: tel,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: TextosHabitosBici.telefonoContacto,
                  ),
                ),
                TextField(
                  key: const ValueKey('contacto-mensaje'),
                  controller: msg,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: TextosHabitosBici.mensajeContacto,
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    key: const ValueKey('contacto-error'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
              ],
            ),
          ),
          actions: [
            if (actual != null)
              TextButton(
                key: const ValueKey('contacto-quitar'),
                onPressed: () => Navigator.of(c).pop('quitar'),
                child: const Text(TextosHabitosBici.quitarContacto),
              ),
            TextButton(
              onPressed: () => Navigator.of(c).pop(null),
              child: const Text(TextosHabitosBici.cancelar),
            ),
            FilledButton(
              key: const ValueKey('contacto-guardar'),
              onPressed: () {
                final nuevo = ContactoLocal(
                  nombre: nombre.text.trim(),
                  telefono: tel.text.trim(),
                  mensaje: msg.text.trim().isEmpty ? null : msg.text.trim(),
                );
                if (!nuevo.valido) {
                  setS(() => error = TextosHabitosBici.contactoInvalido);
                  return;
                }
                Navigator.of(c).pop('guardar');
              },
              child: const Text(ui.TextosBici.guardar),
            ),
          ],
        ),
      ),
    );
    final nuevo = ContactoLocal(
      nombre: nombre.text.trim(),
      telefono: tel.text.trim(),
      mensaje: msg.text.trim().isEmpty ? null : msg.text.trim(),
    );
    if (res == null || !context.mounted) return;
    try {
      if (res == 'quitar') {
        await u.quitarContacto();
      } else {
        await u.guardarContacto(nuevo);
      }
    } on Exception {
      if (context.mounted) {
        avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      }
      return;
    }
    if (context.mounted) ref.read(versionBiciProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final equipo = ref.watch(tipoEquipoAvisosProvider);
    final soloTextos = biciSoloTextosEn(DestinoBici.seguridad, equipo);
    final contacto = soloTextos
        ? null
        : ref.watch(lecturaUbicacionProvider).value?.contacto;
    final plan = ref.watch(planSalidaProvider).value;
    final emergencias =
        plan?.reglas.numeroEmergencias ?? const dom.ReglasBicicleta().numeroEmergencias;
    Future<void> intento(Future<bool> Function() abrir) async {
      final ok = await abrir();
      if (!ok && context.mounted) {
        avisarBici(context, ui.TextosBici.noSePudoAbrir);
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ui.TarjetaSeguridad(
          consejos: consejosDeSeguridad(),
          contactoEnEsteEquipo: !soloTextos,
          contactoTexto: contacto?.nombre,
          mensajeRegresoTexto: contacto == null || plan == null
              ? null
              : (contacto.mensaje != null && contacto.mensaje!.trim().isNotEmpty
                    ? contacto.mensaje
                    : dom.MensajesBici.avisoRegreso(
                        plan.inicioMin,
                        plan.regresoMin,
                      )),
          alLlamar: contacto == null
              ? null
              : () => intento(
                  () => ref.read(contactoDeEmergenciaProvider).llamar(contacto),
                ),
          alAvisarRegreso: contacto == null || plan == null
              ? null
              : () => intento(
                  () => ref
                      .read(contactoDeEmergenciaProvider)
                      .avisarMiHoraDeRegreso(
                        contacto,
                        salidaMin: plan.inicioMin,
                        regresoMin: plan.regresoMin,
                      ),
                ),
          alAgregarContacto: soloTextos
              ? null
              : () => _editarContacto(context, ref, contacto),
        ),
        SizedBox(height: v.espacio * 1.5),
        if (soloTextos)
          const Text(TextosHabitosBici.soloTextos)
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('bici-llamar-emergencias'),
                onPressed: () => intento(
                  () => ref
                      .read(contactoDeEmergenciaProvider)
                      .llamarAEmergencias(emergencias),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(ui.zonaTactilBici, 56),
                ),
                icon: const Icon(Icons.call, size: 20),
                label: Text('${TextosHabitosBici.llamarAEmergencias} ($emergencias)'),
              ),
              if (contacto != null)
                OutlinedButton.icon(
                  key: const ValueKey('contacto-editar'),
                  onPressed: () => _editarContacto(context, ref, contacto),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  label: const Text(ui.TextosBici.cambiar),
                ),
            ],
          ),
          SizedBox(height: v.espacio),
          const Text(ui.TextosBici.nadaSeEnviaSolo),
        ],
        SizedBox(height: v.espacio * 1.5),
        const ui.TarjetaContenidoEnRevisionBici(),
      ],
    );
  }
}
