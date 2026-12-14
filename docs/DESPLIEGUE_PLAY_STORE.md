# Instalar y actualizar el teléfono con Google Play (prueba interna)

> Guía para el dueño. Objetivo: que la app del teléfono se actualice sola desde Google Play, sin cables ni `flutter install`. Todo lo de Play Console lo verifiqué solo de memoria: los nombres de menús pueden haber cambiado. **No sé cuánto tarda Google en procesar cada subida ni si cobra algo más allá del registro que ya pagaste; no lo doy por seguro.**

**Datos fijos:** identificador de la app (`applicationId`): `mx.segundocerebro.gravity`. Debe ser exactamente ese.

## ADVERTENCIAS (léelas antes de empezar)

1. **La app de Play lleva otra firma que la que tienes instalada.** Android no deja instalar una encima de la otra: hay que **desinstalar la actual**. Desinstalar borra los datos locales: **se pierden solo los datos que no estén sincronizados** (lo que sigue en la cola o solo vive en el equipo). **ANTES:** abre la app, espera a que la cola sin conexión quede vacía y sincronizada (sin pendientes ni «Por revisar»), con señal. Si queda algo en la cola y desinstalas, **se pierde**. Los datos ya sincronizados vuelven al iniciar sesión.
2. **Las migraciones de Supabase se siguen aplicando a mano**, con `docs/DESPLIEGUE_NUBE.md`, **antes** de instalar la versión de la app que las necesite. Play no toca tu base. La última migración que existe hoy es `20261176000000_alimentacion_unidades_manojo_bolsa_rollo.sql` (vienen en camino la `20261177` y la `20261178`; todavía no existen: no las esperes ni las des por aplicadas hasta que se entreguen).
3. **Cuentas nuevas de Play:** *no verificado*, pero puede que Google exija una prueba cerrada (con cierto número de probadores durante cierto tiempo) antes de dejarte pasar a producción. No lo necesitas para la prueba interna. Revisa los requisitos vigentes en tu Play Console.
4. **Windows no usa Play.** La laptop sigue por su camino actual (`flutter build windows --release`, ver `docs/DESPLIEGUE_NUBE.md`).
5. **Nunca compartas la llave de subida, sus contraseñas ni su base64 en el chat ni en git.** Guárdala tú (gestor de contraseñas y una copia aparte). Si la pierdes, Play permite pedir un restablecimiento de la llave de subida (no verificado el trámite exacto), pero evítalo.

## Paso 1. Crear la app en Play Console

1. Entra a Play Console con tu cuenta de desarrollador y elige *Crear app*.
2. Nombre: el que quieras ver. Idioma: español. Tipo: *App*. Gratuita.
3. Acepta las declaraciones. El `applicationId` no se escribe aquí: se fija con el primer .aab (paso 6) y debe ser `mx.segundocerebro.gravity`.
4. Completa lo mínimo que te pida el panel para la prueba interna (ficha básica, política de privacidad si la exige, clasificación de contenido, seguridad de datos). Pide cosas distintas según la cuenta; sigue el panel.

## Paso 2. Activar Play App Signing

En *Configuración › Integridad de la app* (o al subir el primer paquete) acepta **Play App Signing**. Google guarda la llave de firma final; tú firmas con una **llave de subida**.

## Paso 3. Generar la llave de subida (en tu laptop, no en el chat)

En una terminal, en una carpeta fuera del repositorio (por ejemplo `C:\llaves`):

```
keytool -genkeypair -v -keystore subida-gravity.jks -alias subida -keyalg RSA -keysize 2048 -validity 10000
```

Te pide dos contraseñas (del almacén y de la llave) y tus datos. Anótalas en tu gestor de contraseñas. **Guarda `subida-gravity.jks` y haz una copia en otro lugar.** Si `keytool` no se reconoce, usa el que trae Android Studio (`<carpeta de Android Studio>\jbr\bin\keytool.exe`).

## Paso 4. Convertir la llave a base64 y cargar los 4 secretos en GitHub

1. PowerShell:
   ```
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\llaves\subida-gravity.jks")) | Set-Clipboard
   ```
   (En Linux o Mac: `base64 -w0 subida-gravity.jks`.) Queda en el portapapeles.
2. En GitHub: el repositorio › *Settings › Secrets and variables › Actions › New repository secret*. Crea estos cuatro:
   - `ANDROID_KEYSTORE_BASE64`: pega el portapapeles.
   - `ANDROID_KEYSTORE_PASSWORD`: la contraseña del almacén.
   - `ANDROID_KEY_ALIAS`: `subida` (o el alias que usaste).
   - `ANDROID_KEY_PASSWORD`: la contraseña de la llave.
3. Vacía el portapapeles al terminar.

Si falta cualquiera, el trabajo `android-play` del flujo se omite sin fallar y el resto sigue igual.

## Paso 5. Generar el .aab

El trabajo `android-play` de `.github/workflows/construir.yml` corre solo con un push a `main`, o a mano: *Actions › Construir app › Run workflow* (elige la rama que quieras empaquetar). Compila `flutter build appbundle --release` con un número de versión que crece en cada ejecución (`--build-number` = número de ejecución), así Play siempre acepta la siguiente. Al terminar, descarga el artifact `gravity-android-play-aab` (es un .zip con `app-release.aab`).

Nota: el flujo pasa `SUPABASE_URL` y `SUPABASE_ANON_KEY` (llave publicable, nunca `service_role`) con `--dart-define` si cargas esos dos secretos de GitHub (ver `docs/DESPLIEGUE_OBTAINIUM.md`, paso 0). Sin ellos la app arranca en modo demostración.

## Paso 6. Crear la pista de prueba interna y subir el primer .aab

1. Play Console › *Pruebas › Prueba interna › Crear versión nueva*.
2. Sube `app-release.aab`. Verifica que el `applicationId` sea `mx.segundocerebro.gravity`.
3. Notas de la versión en español, guardar y *Revisar versión › Iniciar lanzamiento en prueba interna*.
4. En la pestaña *Probadores*: crea una lista y agrega por correo (los de Google) a quienes instalarán: tú y quien use la tablet. Guarda y copia el **enlace de participación**.

## Paso 7. Instalar desde el enlace de prueba

1. **Antes (ver ADVERTENCIA 1):** con la app actual abierta y con señal, cola vacía. Luego desinstálala.
2. En el teléfono, con la cuenta de Google que agregaste, abre el enlace de participación, acepta ser probador e instala desde Play. Puede tardar en aparecer; si no, espera y reintenta (plazo no verificado).
3. Abre la app e inicia sesión. Haz la prueba de humo de `docs/DESPLIEGUE_NUBE.md`.

## Cómo llegan las actualizaciones después

1. (Si la versión necesita migraciones: aplícalas primero, ver `docs/DESPLIEGUE_NUBE.md`.)
2. Nuevo .aab con el paso 5 (el número de versión sube solo).
3. Play Console › Prueba interna › *Crear versión nueva* › sube el .aab › lanzar.
4. Los probadores reciben la actualización por Play como cualquier app (automática si tienen activadas las actualizaciones automáticas; si no, desde la ficha de la app en Play). Tardanza no verificada.
5. El primer número de versión (`1.0.0+1` en `app/pubspec.yaml`) lo reemplaza `--build-number`; si quieres cambiar el nombre visible de la versión, edita la parte `1.0.0`.

## Si algo falla

- **Play rechaza el .aab por firma o por número de versión:** copia el mensaje (sin secretos) y pásaselo al arquitecto.
- **El trabajo `android-play` aparece omitido:** faltan secretos o el evento no fue push a `main` ni ejecución manual.
- **Compilar localmente con llave:** crea `app/android/key.properties` (ignorado por git) con `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. Sin ese archivo, `release` firma con la llave de depuración y **no sirve para Play**.

## Cuando Play me verifique

> Mientras Play no te verifique, el teléfono se actualiza por GitHub Releases + Obtainium (`docs/DESPLIEGUE_OBTAINIUM.md`). Esta sección es el camino para pasarte a Play sin sobresaltos. **Todo lo de Play Console de aquí está escrito de memoria y NO está verificado.** No doy plazos ni costos de Play.

1. Sigue los pasos 1 a 7 de arriba (la llave de subida y los 4 secretos son los mismos que ya usa el APK de Releases).
2. **Opción a evaluar, NO verificada:** al crear la app, Play Console podría dejarte elegir la llave de firma de la app, incluida la opción de **subir una llave existente** (por ejemplo exportar/subir un Java keystore). Si existe y la usas con la **misma llave** con la que firmas el APK de Releases, la firma sería idéntica y Obtainium y Play no chocarían: podrías pasar de una fuente a la otra sin desinstalar. **Confirma en la pantalla de Play (Configuración › Integridad de la app) que esa opción existe y qué exige, antes de decidir.** Ojo: si Play pide la llave de firma completa (no solo de subida) y la subes, esa llave deja de ser solo tuya; evalúalo.
3. **Si no existe o no la eliges:** Play firmará con su propia llave, la firma será distinta a la del APK de Releases y **cambiar de fuente puede exigir desinstalar** (con las mismas precauciones: cola sin conexión vacía antes).
4. Cambia de fuente en un solo momento: instala desde Play, comprueba, y quita el repositorio de Obtainium para que no ofrezca actualizaciones cruzadas.
5. Las migraciones de Supabase siguen siendo a mano, base primero y app después.


## Declaración de seguridad de datos y permisos (micrófono)

- El APK/.aab **de release** ya **no declara `RECORD_AUDIO`**: solo lo declara el manifiesto de depuración (`app/android/app/src/debug/AndroidManifest.xml`), porque el micrófono de release está apagado hasta que el dueño apruebe la prueba de piso V0 (el plugin `speech_to_text` no lo declara por su cuenta; se verificó en su manifiesto). Aun así, en Play Console responde la declaración de datos con lo que la app **puede** hacer cuando V0 se apruebe, y revisa el manifiesto fusionado del .aab (Play Console › Cobertura de dispositivos / Permisos) antes de enviar.
- Al aprobar V0 hay que **volver a declarar** `RECORD_AUDIO` en `app/android/app/src/main/AndroidManifest.xml` (y quitar la guarda de depuración del dictado); si no, el dictado fallaría en release.

## Protección de los secretos del CI (paso del dueño)

El flujo `construir.yml` solo corre `android-play` y `release-apk` en `main` y pasa cada secreto únicamente al paso que lo usa; las acciones de terceros van fijadas por SHA. Falta **un paso tuyo**: en GitHub › Settings › Environments, crea el Environment **`produccion`**, restringido a la rama `main` (Deployment branches), con revisores si quieres; mueve ahí los 6 secretos (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`) y avisa para agregar `environment: produccion` a esos dos trabajos. No está activado: en repositorios privados sin plan de pago los Environments pueden no estar disponibles, y activarlo antes de que existan los secretos ahí rompería la compilación firmada. `release-apk` además exige `SUPABASE_URL` y `SUPABASE_ANON_KEY`: sin ellos no publica un APK de demostración.
