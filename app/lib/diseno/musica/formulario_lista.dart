/// El formulario de **agregar o editar una lista** de música (M2): nombre,
/// enlace pegado y las actividades para las que sirve (varias; la primera es
/// la principal).
///
/// La validación es honesta y sin culpa: si el enlace no es de un servicio de
/// música dice **«Pega aquí solo listas de música: Spotify, Amazon Music…»** y
/// no guarda nada. Cada error lleva icono y palabras, nunca solo color. Los
/// controles miden 48 dp o más y funciona con letra al doble.
///
/// Es el **contenido** de una hoja: se coloca dentro de [HojaMusica] (ver
/// `mostrarHojaMusica`) o de una pantalla completa en la laptop.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../superficies.dart';
import '../valores_diseno.dart';
import 'piezas_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// Quita las actividades repetidas conservando el orden.
List<ActividadMusicaVista> _sinRepetidas(List<ActividadMusicaVista> l) {
  final vistas = <ActividadMusicaVista>[];
  for (final a in l) {
    if (!vistas.contains(a)) vistas.add(a);
  }
  return vistas;
}

/// El formulario de una lista.
class FormularioListaMusica extends StatefulWidget {
  const FormularioListaMusica({
    super.key,
    this.edicion = false,
    this.nombreInicial = '',
    this.enlaceInicial = '',
    this.actividadesIniciales = const [],
    this.validarEnlace,
    this.servicioDeEnlace,
    this.errorAlGuardar,
    this.guardando = false,
    this.sinConexion = false,
    this.validarDesdeElInicio = false,
    this.alGuardar,
    this.alCancelar,
  });

  /// Editando una lista que ya existe (cambia el título).
  final bool edicion;
  final String nombreInicial;
  final String enlaceInicial;

  /// Actividades preseleccionadas (por ejemplo, la del botón que llevó aquí);
  /// la primera es la principal.
  final List<ActividadMusicaVista> actividadesIniciales;

  /// Valida el enlace con las reglas del dominio y devuelve el mensaje de
  /// error, o `null` si es válido. Sin él solo se revisa que parezca un enlace
  /// `https`. Se llama mientras la persona escribe (con el texto ya recortado).
  final String? Function(String enlace)? validarEnlace;

  /// El servicio que sale del enlace válido («Spotify»); `null` si no lo
  /// conoce. Solo se muestra.
  final String? Function(String enlace)? servicioDeEnlace;

  /// Un error al guardar que no es de un campo («Ya tienes 20 listas para
  /// esto; quita una.»).
  final String? errorAlGuardar;

  /// Se está guardando: el botón se apaga y lo dice.
  final bool guardando;

  /// Sin señal: avisa que se guarda en este equipo y se sube después.
  final bool sinConexion;

  /// Muestra desde el primer cuadro lo que falta (nombre, enlace, actividades),
  /// como al volver a editar una lista que ya tenía un problema.
  final bool validarDesdeElInicio;

  /// La persona tocó *Guardar* y todo es válido.
  final ValueChanged<DatosListaMusica>? alGuardar;
  final VoidCallback? alCancelar;

  @override
  State<FormularioListaMusica> createState() => _EstadoFormularioListaMusica();
}

class _EstadoFormularioListaMusica extends State<FormularioListaMusica> {
  late final TextEditingController _nombre;
  late final TextEditingController _enlace;
  late List<ActividadMusicaVista> _actividades;
  late bool _enlaceTocado;
  late bool _intentoGuardar;

  @override
  void initState() {
    super.initState();
    _nombre = TextEditingController(text: widget.nombreInicial);
    _enlace = TextEditingController(text: widget.enlaceInicial);
    _actividades = _sinRepetidas(widget.actividadesIniciales);
    _enlaceTocado = widget.enlaceInicial.isNotEmpty;
    _intentoGuardar = widget.validarDesdeElInicio;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _enlace.dispose();
    super.dispose();
  }

  String? get _errorNombre => _intentoGuardar && _nombre.text.trim().isEmpty
      ? TextosMusica.errorNombreVacio
      : null;

  String? get _errorEnlace {
    final t = _enlace.text.trim();
    if (t.isEmpty) {
      return _intentoGuardar ? TextosMusica.errorEnlaceVacio : null;
    }
    if (!_enlaceTocado && !_intentoGuardar) return null;
    final validar = widget.validarEnlace;
    if (validar != null) return validar(t);
    final parece =
        t.startsWith('https://') &&
        !t.contains(RegExp(r'\s')) &&
        t.length >= 10;
    return parece ? null : TextosMusica.soloListasDeMusica;
  }

  String? get _errorActividades => _intentoGuardar && _actividades.isEmpty
      ? TextosMusica.errorActividades
      : null;

  void _guardar() {
    setState(() => _intentoGuardar = true);
    if (_errorNombre != null ||
        _errorEnlace != null ||
        _errorActividades != null) {
      return;
    }
    widget.alGuardar?.call(
      DatosListaMusica(
        nombre: _nombre.text.trim(),
        enlace: _enlace.text.trim(),
        actividades: List.unmodifiable(_actividades),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final w = widget;
    final errorNombre = _errorNombre;
    final errorEnlace = _errorEnlace;
    final errorActividades = _errorActividades;
    final enlaceTexto = _enlace.text.trim();
    final servicio = errorEnlace == null && enlaceTexto.isNotEmpty
        ? w.servicioDeEnlace?.call(enlaceTexto)
        : null;
    final puedeGuardar = !w.guardando && w.alGuardar != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            w.edicion ? TextosMusica.editarTitulo : TextosMusica.agregarTitulo,
            style: v.titulo(tamano: 20),
          ),
        ),
        SizedBox(height: e * 2),
        TextField(
          key: const ValueKey('musica-nombre'),
          controller: _nombre,
          enabled: !w.guardando,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: TextosMusica.campoNombre,
          ),
        ),
        if (errorNombre != null)
          MensajeErrorMusica(texto: errorNombre)
        else ...[
          SizedBox(height: e * 0.75),
          Text(
            TextosMusica.ayudaNombre,
            style: v.lectura(tamano: 13.5, color: v.textoTenue),
          ),
        ],
        SizedBox(height: e * 2),
        TextField(
          key: const ValueKey('musica-enlace'),
          controller: _enlace,
          enabled: !w.guardando,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [LengthLimitingTextInputFormatter(300)],
          onChanged: (_) => setState(() => _enlaceTocado = true),
          decoration: const InputDecoration(
            labelText: TextosMusica.campoEnlace,
            hintText: 'https://',
          ),
        ),
        if (errorEnlace != null)
          MensajeErrorMusica(texto: errorEnlace)
        else ...[
          SizedBox(height: e * 0.75),
          Text(
            TextosMusica.ayudaEnlace,
            style: v.lectura(tamano: 13.5, color: v.textoTenue),
          ),
          if (servicio != null) ...[
            SizedBox(height: e),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                container: true,
                label: FrasesMusica.servicio(servicio),
                excludeSemantics: true,
                child: MarcaMusica(
                  texto: FrasesMusica.servicio(servicio),
                  icono: Icons.check_circle_outline,
                  color: v.exito,
                  enfasis: true,
                ),
              ),
            ),
          ],
        ],
        SizedBox(height: e * 2.5),
        Text(TextosMusica.actividadesEtiqueta, style: v.etiquetaPanel()),
        SizedBox(height: e * 0.75),
        Text(
          TextosMusica.ayudaActividades,
          style: v.lectura(tamano: 13.5, color: v.textoTenue),
        ),
        SizedBox(height: e),
        SelectorActividadesMusica(
          seleccionadas: _actividades,
          habilitado: !w.guardando,
          alCambiar: (l) => setState(() => _actividades = l),
        ),
        if (errorActividades != null)
          MensajeErrorMusica(texto: errorActividades),
        if (w.errorAlGuardar != null) ...[
          SizedBox(height: e * 1.5),
          MensajeErrorMusica(texto: w.errorAlGuardar!),
        ],
        if (w.sinConexion) ...[
          SizedBox(height: e * 1.5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.cloud_off_outlined,
                  size: 18,
                  color: v.textoTenue,
                ),
              ),
              SizedBox(width: e),
              Expanded(
                child: Text(
                  TextosMusica.guardadoSinConexion,
                  style: v.lectura(tamano: 13.5, color: v.texto),
                ),
              ),
            ],
          ),
        ],
        SizedBox(height: e * 2.5),
        FilledButton(
          key: const ValueKey('musica-guardar'),
          onPressed: puedeGuardar ? _guardar : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(altoAccionMusica),
          ),
          child: Text(
            w.guardando ? TextosMusica.guardando : TextosMusica.guardar,
          ),
        ),
        if (w.alCancelar != null) ...[
          SizedBox(height: e),
          OutlinedButton(
            key: const ValueKey('musica-cancelar'),
            onPressed: w.guardando ? null : w.alCancelar,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionMusica),
            ),
            child: const Text(TextosMusica.cancelar),
          ),
        ],
      ],
    );
  }
}

/// El selector **múltiple** de actividades: diez opciones de 48 dp o más con
/// marca de verificación, borde grueso y la palabra «marcado» para el lector
/// (nunca solo color). Debajo, las elegidas **en orden**: la primera es la
/// principal y las demás ofrecen *Hacer principal*.
class SelectorActividadesMusica extends StatelessWidget {
  const SelectorActividadesMusica({
    super.key,
    required this.seleccionadas,
    required this.alCambiar,
    this.habilitado = true,
  });

  /// Las elegidas, en orden de elección; la primera es la principal.
  final List<ActividadMusicaVista> seleccionadas;

  /// Recibe la nueva lista, en orden, al elegir, quitar o cambiar la
  /// principal.
  final ValueChanged<List<ActividadMusicaVista>> alCambiar;
  final bool habilitado;

  void _alternar(ActividadMusicaVista a) {
    final nueva = [...seleccionadas];
    if (!nueva.remove(a)) nueva.add(a);
    alCambiar(nueva);
  }

  void _hacerPrincipal(ActividadMusicaVista a) {
    alCambiar([a, ...seleccionadas.where((x) => x != a)]);
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: e,
          runSpacing: e,
          children: [
            for (final a in ActividadMusicaVista.values)
              _OpcionActividad(
                actividad: a,
                seleccionada: seleccionadas.contains(a),
                alTocar: habilitado ? () => _alternar(a) : null,
              ),
          ],
        ),
        if (seleccionadas.isNotEmpty) ...[
          SizedBox(height: e * 2),
          Text(TextosMusica.elegidasEtiqueta, style: v.etiquetaPanel()),
          SizedBox(height: e),
          for (var i = 0; i < seleccionadas.length; i++) ...[
            if (i > 0) SizedBox(height: e * 0.5),
            Wrap(
              spacing: e,
              runSpacing: e * 0.5,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EtiquetaActividadMusica(
                  actividad: seleccionadas[i],
                  principal: i == 0,
                ),
                if (i > 0)
                  Semantics(
                    button: true,
                    enabled: habilitado,
                    onTap: habilitado
                        ? () => _hacerPrincipal(seleccionadas[i])
                        : null,
                    label: FrasesMusica.hacerPrincipalA(seleccionadas[i].texto),
                    excludeSemantics: true,
                    child: TextButton(
                      key: ValueKey('musica-principal-${seleccionadas[i].id}'),
                      onPressed: habilitado
                          ? () => _hacerPrincipal(seleccionadas[i])
                          : null,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          zonaTactilMusica,
                          zonaTactilMusica,
                        ),
                      ),
                      child: const Text(TextosMusica.hacerPrincipal),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _OpcionActividad extends StatelessWidget {
  const _OpcionActividad({
    required this.actividad,
    required this.seleccionada,
    required this.alTocar,
  });

  final ActividadMusicaVista actividad;
  final bool seleccionada;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(v.radioMediano),
      side: BorderSide(
        color: seleccionada ? v.acento : v.borde,
        width: v.grosorBorde + (seleccionada ? 1 : 0),
      ),
    );
    return Semantics(
      button: true,
      checked: seleccionada,
      enabled: alTocar != null,
      onTap: alTocar,
      label: actividad.texto,
      excludeSemantics: true,
      child: Material(
        color: seleccionada ? v.chipSeleccionado : v.panel,
        shape: forma,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: zonaTactilMusica,
              minWidth: zonaTactilMusica,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: e * 1.5,
                vertical: e * 0.75,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    seleccionada ? Icons.check : actividad.icono,
                    size: 18,
                    color: seleccionada ? v.acento : v.textoTenue,
                  ),
                  SizedBox(width: e * 0.5),
                  Flexible(
                    child: Text(
                      actividad.texto,
                      style: v.lectura(
                        tamano: 14.5,
                        peso: seleccionada ? FontWeight.w700 : FontWeight.w500,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
