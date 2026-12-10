/// Ajustes › Apariencia (DISENO_UX_UI, sección 13 y flujo F9): estilo,
/// claro/oscuro con horario editable y, aparte, el estilo por módulo
/// ([PantallaEstiloPorModulo]), con vista previa del estilo de día y de noche.
/// Todo cambia al instante, sin reiniciar.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../almacen_apariencia.dart';
import '../componentes/cuadricula_bento.dart';
import '../componentes/etiqueta_panel.dart';
import '../esmerilado.dart';
import '../componentes/indicador_conexion.dart';
import '../componentes/monto_ocultable.dart';
import '../componentes/semaforo.dart';
import '../componentes/tarjeta_modulo.dart';
import '../modo_claro_oscuro.dart';
import '../solar.dart';
import '../tema.dart';
import 'pantalla_estilo_por_modulo.dart';
import '../proveedores.dart';
import '../valores_diseno.dart';

class SeccionApariencia extends ConsumerWidget {
  const SeccionApariencia({super.key});

  static const _modos = {
    ModoClaroOscuro.automaticoSolar: 'Amanecer y atardecer',
    ModoClaroOscuro.automaticoPorHora: 'Horario fijo',
    ModoClaroOscuro.sistema: 'Del sistema',
    ModoClaroOscuro.claro: 'Siempre claro',
    ModoClaroOscuro.oscuro: 'Siempre oscuro',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final estilos = ref.watch(estilosDisponiblesProvider);
    final estilo = ref.watch(estiloProvider);
    final preferencia = ref.watch(preferenciaClaroOscuroProvider);
    final esHogar = ref.watch(claveAparienciaProvider) == claveHogar;
    final titulo = SizedBox(height: e * 3);
    final altoContraste = ref.watch(altoContrasteProvider);
    final ahora = ref.watch(horaActualProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tu apariencia se guarda solo para ti; la tablet de la casa tiene '
          'la suya.',
          key: const ValueKey('apariencia-por-persona'),
          style: v.lectura(tamano: 13, color: v.textoTenue),
        ),
        titulo,
        const EtiquetaPanel('Estilo'),
        SizedBox(height: e),
        Wrap(
          spacing: e,
          runSpacing: e,
          children: [
            for (final opcion in estilos)
              ChoiceChip(
                key: ValueKey('estilo-${opcion.id}'),
                label: Text(opcion.nombre),
                selected: opcion.id == estilo.id,
                onSelected: (_) =>
                    ref.read(estiloProvider.notifier).elegir(opcion),
              ),
          ],
        ),
        if (estilo.descripcion.isNotEmpty) ...[
          SizedBox(height: e),
          Text(
            estilo.descripcion,
            style: v.lectura(tamano: 14, color: v.textoTenue),
          ),
        ],
        // Si el vidrio se apagó solo por rendimiento, se dice y se puede probar
        // de nuevo (D27).
        ListenableBuilder(
          listenable: GestorEsmerilado.instancia,
          builder: (context, _) => GestorEsmerilado.instancia.apagadoAutomatico
              ? Padding(
                  padding: EdgeInsets.only(top: e * 1.5),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: e,
                    runSpacing: e,
                    children: [
                      Text(
                        'El esmerilado se apagó porque la app iba lenta.',
                        key: const ValueKey('esmerilado-apagado'),
                        style: v.lectura(tamano: 13, color: v.textoTenue),
                      ),
                      OutlinedButton(
                        key: const ValueKey('esmerilado-reactivar'),
                        onPressed: GestorEsmerilado.instancia.reactivar,
                        child: const Text('Volver a probar'),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        titulo,
        const EtiquetaPanel('Claro / oscuro'),
        SizedBox(height: e),
        Wrap(
          spacing: e,
          runSpacing: e,
          children: [
            for (final MapEntry(key: modo, value: nombre) in _modos.entries)
              ChoiceChip(
                key: ValueKey('modo-${modo.name}'),
                label: Text(nombre),
                selected: preferencia.modo == modo,
                onSelected: (_) => ref
                    .read(preferenciaClaroOscuroProvider.notifier)
                    .cambiarModo(modo),
              ),
          ],
        ),
        if (preferencia.modo == ModoClaroOscuro.automaticoSolar) ...[
          SizedBox(height: e * 1.5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Lugar', style: v.lectura()),
              DropdownButton<LugarSolar>(
                key: const ValueKey('lugar-solar'),
                value: preferencia.lugar,
                isExpanded: true,
                underline: const SizedBox(),
                onChanged: (lugar) {
                  if (lugar == null) return;
                  ref
                      .read(preferenciaClaroOscuroProvider.notifier)
                      .cambiarLugar(lugar);
                },
                items: [
                  for (final lugar in lugaresSolares)
                    DropdownMenuItem(value: lugar, child: Text(lugar.nombre)),
                ],
              ),
            ],
          ),
          SizedBox(height: e),
          _TextoSol(sol: solDelDia(ahora, preferencia.lugar)),
        ],
        if (preferencia.modo == ModoClaroOscuro.automaticoPorHora) ...[
          SizedBox(height: e * 1.5),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: e,
            runSpacing: e,
            children: [
              Text('Claro de', style: v.lectura()),
              _BotonHora(
                key: const ValueKey('horario-inicio'),
                hora: preferencia.horario.inicio,
                alElegir: (t) => ref
                    .read(preferenciaClaroOscuroProvider.notifier)
                    .cambiarHorario(preferencia.horario.copyWith(inicio: t)),
              ),
              Text('a', style: v.lectura()),
              _BotonHora(
                key: const ValueKey('horario-fin'),
                hora: preferencia.horario.fin,
                alElegir: (t) => ref
                    .read(preferenciaClaroOscuroProvider.notifier)
                    .cambiarHorario(preferencia.horario.copyWith(fin: t)),
              ),
            ],
          ),
        ],
        titulo,
        SwitchListTile(
          key: const ValueKey('alto-contraste'),
          contentPadding: EdgeInsets.zero,
          title: Text('Alto contraste', style: v.lectura()),
          subtitle: Text(
            'Texto y estados a 7:1 en cualquier estilo, sin adornos.',
            style: v.lectura(tamano: 13, color: v.textoTenue),
          ),
          value: altoContraste,
          onChanged: (activo) =>
              ref.read(altoContrasteProvider.notifier).fijar(activo),
        ),
        titulo,
        // La tablet pública de la casa tiene su propio estilo: no muestra el
        // estilo por módulo.
        if (!esHogar) ...[
          const EtiquetaPanel('Estilo por módulo'),
          SizedBox(height: e),
          ListTile(
            key: const ValueKey('abrir-estilo-por-modulo'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Personalidad y estilo de cada módulo',
              style: v.lectura(),
            ),
            subtitle: Text(
              'Automática, igual al estilo o otro estilo solo para un módulo.',
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
            trailing: Icon(Icons.chevron_right, color: v.textoTenue),
            onTap: () => PantallaEstiloPorModulo.abrir(context),
          ),
        ],
        titulo,
        const EtiquetaPanel('Vista previa · día y noche'),
        SizedBox(height: e),
        const _VistaPreviaDiaNoche(),
      ],
    );
  }
}

/// "Amanecer 06:32 · Atardecer 18:10", con texto además del color.
class _TextoSol extends StatelessWidget {
  const _TextoSol({required this.sol});

  final SolDelDia sol;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Text(
      'Hoy: amanecer ${sol.textoAmanecer} · atardecer ${sol.textoAtardecer}',
      key: const ValueKey('texto-sol'),
      style: v.lectura(tamano: 13, color: v.textoTenue),
    );
  }
}

class _BotonHora extends StatelessWidget {
  const _BotonHora({super.key, required this.hora, required this.alElegir});

  final TimeOfDay hora;
  final ValueChanged<TimeOfDay> alElegir;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final texto =
        '${hora.hour.toString().padLeft(2, '0')}:${hora.minute.toString().padLeft(2, '0')}';
    return OutlinedButton(
      onPressed: () async {
        final elegida = await showTimePicker(
          context: context,
          initialTime: hora,
          builder: (context, hijo) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: hijo!,
          ),
        );
        if (elegida != null) alElegir(elegida);
      },
      child: Text(texto, style: v.numero(tamano: 15)),
    );
  }
}

class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia();

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final finanzas = TarjetaModulo(
      titulo: 'Finanzas · semana',
      accion: const Semaforo(estado: EstadoSemaforo.verde),
      child: Row(
        children: [
          Text('Quedan', style: v.lectura(tamano: 14, color: v.textoTenue)),
          SizedBox(width: v.espacio),
          Expanded(
            child: MontoOcultable(
              centavos: 123450,
              deEjemplo: true,
              estilo: v.numero(
                tamano: 20,
                peso: FontWeight.w600,
                color: v.acento,
              ),
            ),
          ),
        ],
      ),
    );
    // Con un estilo de cuadrícula, la vista previa muestra tres teselas.
    if (!v.cuadricula) return finanzas;
    return CuadriculaBento(
      teselas: [
        TeselaBento(columnas: 4, child: finanzas),
        TeselaBento(
          child: TarjetaModulo(
            titulo: 'Hábitos',
            child: Text('3 de 5 hoy', style: v.lectura(tamano: 16)),
          ),
        ),
        TeselaBento(
          child: TarjetaModulo(
            titulo: 'Conexión',
            child: const IndicadorConexion(estado: EstadoConexion.enLinea),
          ),
        ),
      ],
    );
  }
}

/// El estilo elegido, de día y de noche, uno junto al otro (o uno debajo del
/// otro en pantallas angostas), sea cual sea la hora o el modo actual. Cada
/// mitad lleva el tema completo de esa versión (con el alto contraste global si
/// está activo) y nunca esmerila: es una muestra, no gasta batería.
class _VistaPreviaDiaNoche extends ConsumerWidget {
  const _VistaPreviaDiaNoche();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final estilo = ref.watch(estiloProvider);
    final densidad = ref.watch(densidadBaseProvider);
    final alto = ref.watch(altoContrasteProvider);

    Widget mitad(Brightness brillo, String etiqueta, Key clave) {
      final tema = temaPara(
        estilo: estilo,
        brillo: brillo,
        densidadBase: densidad,
        altoContrasteGlobal: alto,
        esmerilar: false,
      );
      return Column(
        key: clave,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(etiqueta, style: v.lectura(tamano: 13, color: v.textoTenue)),
          SizedBox(height: v.espacio),
          Theme(
            data: tema,
            child: const _MarcoVistaPrevia(child: _VistaPrevia()),
          ),
        ],
      );
    }

    final dia = mitad(
      Brightness.light,
      'Día',
      const ValueKey('vista-previa-dia'),
    );
    final noche = mitad(
      Brightness.dark,
      'Noche',
      const ValueKey('vista-previa-noche'),
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 640) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: dia),
              SizedBox(width: v.espacio * 2),
              Expanded(child: noche),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dia,
            SizedBox(height: v.espacio * 2),
            noche,
          ],
        );
      },
    );
  }
}

/// El fondo de una versión del estilo (liso o degradado) con su borde.
class _MarcoVistaPrevia extends StatelessWidget {
  const _MarcoVistaPrevia({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final fin = v.fondoFin;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fin == null ? v.fondo : null,
        gradient: fin == null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [v.fondo, fin],
              ),
        borderRadius: BorderRadius.circular(v.radioMediano),
        border: Border.all(color: v.borde, width: v.grosorBorde),
      ),
      child: Padding(padding: EdgeInsets.all(v.espacio * 1.5), child: child),
    );
  }
}
