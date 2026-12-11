# Prueba de piso del dictado sin conexión (V0) en tu Galaxy A52

Para qué sirve: confirmar que el micrófono de «Registrar por voz» entiende español de México **sin red** y que nada sale del teléfono. Hasta que tú la apruebes, el micrófono de los APK firmados sigue apagado.

Qué NO prueba: dinero real. El APK de depuración arranca en modo demostración (hogar de ejemplo), así que puedes dictar libremente.

## Antes de empezar

1. **Versión de Android.** Ajustes › Acerca del teléfono › Información de software › Versión de Android. Debe ser **13 o mayor**. Si es menor, el micrófono no abre (así está diseñado) y la prueba termina aquí: avísame.
2. **Modelo de dictado sin conexión.** Ajustes › Administración general › Idioma › Teclado en pantalla › Dictado por voz de Google (el nombre exacto cambia según el teléfono; si no lo encuentras, dime qué ves) › Reconocimiento de voz sin conexión › **Español (México)** › instalar.
3. **APK de prueba.** En GitHub: Actions › la última ejecución de «Construir app» › Artifacts › `gravity-android-demo` (es el APK de depuración, con el dictado encendido solo para esta prueba). Tiene el mismo `applicationId` que tu app: **no puede convivir** con ella ni se instala encima si la firma es distinta (el APK de depuración va firmado con otra llave). Para probar, **desinstala antes** la app real (se pierden los datos locales no sincronizados: deja la cola vacía y con señal antes) o usa un teléfono de prueba. No lo mezcles con tus datos reales: abre la demostración.

## Pasos (unos 30 minutos)

1. Activa **modo avión** y apaga el Wi‑Fi.
2. Abre la app › (+) de Finanzas › **Registrar por voz**.
3. Toca el micrófono. Concede el permiso. Anota qué pasa:
   - Si dice «sin modelo»: instala el modelo (paso 2 de arriba) y compara los pasos reales con los que escribe la app. Si difieren, dime cuáles son.
   - Si escucha: sigue.
4. **40 frases.** Di frases como: «cien pesos de gasolina», «mil quinientos de renta con la tarjeta», «doscientos cincuenta en tortillas y ochenta en pan», «quince de refresco» (y «cincuenta»), «doscientos y medio». Por cada una anota: ¿la entendió completa?, ¿monto correcto?, ¿categoría y cuenta correctas? Al final cuenta aciertos. **No me pases cifras de tus gastos reales; con frases inventadas basta.**
5. **Tres frases seguidas** sin tocar nada: anota si suena un «bip», si se pierde una frase entre escuchas y si se detiene tras unos 60 segundos de silencio.
6. Confirma que **nada se guarda solo**: siempre hay que tocar Guardar. Con aviso amarillo basta un toque; monto atípico, duplicado y desde $100,000 piden dos.
7. Repite con la **red encendida**: debe comportarse igual (la app nunca debe usar red para dictar). Si cambia de comportamiento, avísame.
8. Niega el permiso de micrófono: debe decir «No tengo permiso» con pasos y dejarte escribir la frase.
9. Con letra al máximo, prueba los cuatro estilos de día y de noche y, si usas TalkBack, que lea cada tarjeta.

## Qué me cuentas (sin cifras reales)

- Versión de Android y si se instaló el modelo sin conexión.
- Porcentaje aproximado de aciertos de las 40 frases y los errores típicos (por ejemplo «quince» por «cincuenta»).
- Si hubo «bip», cortes o frases perdidas.
- Cualquier mensaje de error que veas, tal cual.
- Si algo se comportó distinto con red.

## Si sale bien

Tú decides si encendemos el micrófono en las versiones firmadas (cambio pequeño). Si no sale bien (modelo ausente, errores de red o pocos aciertos), el plan B es reconocimiento local propio con `sherpa_onnx` y un paquete de micrófono, que requiere tu aprobación aparte.
