/// M4 · **Ajustes de la música** (Fase 8, M5; spec `fase-8-musica.md` 6.1 y 7):
/// lo que Música guarda y lo que **nunca** guarda, dicho en palabras. Por ahora
/// no hay preferencias que cambiar aquí (la preferencia local de mostrar el botón
/// por módulo la pone la plataforma).
library;

import 'package:flutter/material.dart';

import '../../../../app/musica/proveedores_musica.dart';
import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/tema_modulo.dart';
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/contratos/roles.dart';

/// Textos fijos de los Ajustes de la música (sin culpa, sin `!`).
abstract final class TextosAjustesMusica {
  static const queSeGuarda = 'Qué se guarda';
  static const queSeGuardaDetalle =
      'Solo el nombre de cada lista, su enlace y para qué actividades la usas. '
      'Se guardan en tu cuenta, que solo tú ves, y en este equipo.';
  static const queNoSeGuarda = 'Qué no se guarda';
  static const queNoSeGuardaDetalle =
      'Qué escuchas, cuándo o cuántas veces; tu cuenta de la app de música; '
      'ningún nombre de canción ni de artista. GRAVITY no reproduce música: abre '
      'tu lista en tu app de música cuando tú tocas Abrir.';
  static const queNoSeEnvia = 'Qué no sale de aquí';
  static const queNoSeEnviaDetalle =
      'Nada de música se envía a la inteligencia artificial ni a las bocinas de '
      'la casa.';

  static const todos = [
    queSeGuarda,
    queSeGuardaDetalle,
    queNoSeGuarda,
    queNoSeGuardaDetalle,
    queNoSeEnvia,
    queNoSeEnviaDetalle,
  ];
}

class PantallaAjustesMusica extends StatelessWidget {
  const PantallaAjustesMusica({super.key});

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    Widget bloque(String titulo, String detalle) => Padding(
      padding: EdgeInsets.only(bottom: v.espacio * 2.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(titulo, style: v.titulo(tamano: 18)),
          ),
          SizedBox(height: v.espacio),
          Text(detalle, style: v.lectura(tamano: 15, color: v.texto)),
        ],
      ),
    );
    return TemaModulo(
      modulo: Modulo.habitos,
      child: MarcoPantalla(
        titulo: DestinoMusica.ajustes.titulo,
        rutaAnterior: RutasMusica.lista,
        cuerpo: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                bloque(
                  TextosAjustesMusica.queSeGuarda,
                  TextosAjustesMusica.queSeGuardaDetalle,
                ),
                bloque(
                  TextosAjustesMusica.queNoSeGuarda,
                  TextosAjustesMusica.queNoSeGuardaDetalle,
                ),
                bloque(
                  TextosAjustesMusica.queNoSeEnvia,
                  TextosAjustesMusica.queNoSeEnviaDetalle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
