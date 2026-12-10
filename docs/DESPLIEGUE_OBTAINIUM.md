# Actualizar el teléfono con GitHub Releases + Obtainium

> Guía para el dueño. Sirve mientras Google Play no te haya verificado. Cuando te verifique, mira «Cuando Play me verifique» en `docs/DESPLIEGUE_PLAY_STORE.md`. Windows sigue por su camino actual (`docs/DESPLIEGUE_NUBE.md`).

**Qué es Obtainium:** una app de Android que vigila un repositorio de GitHub y te avisa (o instala) cuando sale un APK nuevo en sus Releases. Aquí el repositorio es privado, por eso necesita un token de solo lectura.

## ADVERTENCIAS (léelas antes)

1. **La primera instalación desde Release puede exigir desinstalar la versión actual** si cambia la firma (Android no instala una encima de otra con firma distinta). Desinstalar borra los datos locales. **ANTES:** abre la app con señal y espera a que la **cola sin conexión esté vacía** y sincronizada (sin pendientes ni «Por revisar»). Lo que quede en la cola se pierde.
2. **Migraciones de Supabase:** se aplican a mano con `docs/DESPLIEGUE_NUBE.md` **antes** de instalar una versión que las necesite. Base primero, app después.
3. **Nunca compartas en el chat** el token de GitHub, la llave de firma ni sus contraseñas. Guárdalos tú.

## Paso 0. Cargar los secretos en GitHub (una sola vez)

Repositorio › *Settings › Secrets and variables › Actions › New repository secret*. Nombres exactos:

| Secreto | Qué es |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | llave de firma en base64 |
| `ANDROID_KEYSTORE_PASSWORD` | contraseña del almacén |
| `ANDROID_KEY_ALIAS` | alias (p. ej. `subida`) |
| `ANDROID_KEY_PASSWORD` | contraseña de la llave |
| `SUPABASE_URL` | URL del proyecto Supabase |
| `SUPABASE_ANON_KEY` | clave **publicable** (nunca `service_role`) |

La llave y los 4 primeros se generan como en los pasos 3 y 4 de `docs/DESPLIEGUE_PLAY_STORE.md`. **Guarda el `.jks` y una copia: sin esa llave no podrás publicar actualizaciones que se instalen encima.** Sin los 4 de firma no se publica Release; sin los 2 de Supabase la app sale en modo demostración.

## Paso 1. Generar un Release

Al fusionar a `main` el flujo corre solo. O a mano: *Actions › Construir app › Run workflow*. Al terminar aparece en *Releases* una entrada `v1.0.0+<número>` con `gravity-android.apk`. (No se publica nada en Play.)

## Paso 2. Instalar Obtainium

En el teléfono, descarga Obtainium desde su página oficial en GitHub (busca «ImranR98/Obtainium») o desde F-Droid, y permite instalar apps de esa fuente cuando Android lo pida.

## Paso 3. Token de GitHub de solo lectura

1. GitHub › tu foto › *Settings › Developer settings › Personal access tokens › Fine-grained tokens › Generate new token*.
2. *Repository access:* **Only select repositories** y elige solo este repositorio.
3. *Permissions › Repository permissions › Contents:* **Read-only**. Nada más.
4. Pon una caducidad y genera. Copia el token a tu gestor de contraseñas. **No lo pegues en el chat.**

## Paso 4. Agregar el repositorio en Obtainium

1. *Agregar app* › pega la URL del repositorio en GitHub.
2. En las opciones de la fuente (GitHub) pega el token en *Token de acceso personal*.
3. Si el nombre del APK pide filtro, usa `gravity-android.apk`.
4. Hazlo con la advertencia 1 cumplida (cola vacía, desinstalada la versión anterior si Android lo exige). Instala.
5. Abre la app, inicia sesión y haz la prueba de humo de `docs/DESPLIEGUE_NUBE.md`.

## Cómo llega cada actualización

1. (Si la versión necesita migraciones: aplícalas primero.)
2. Fusionas a `main` (o ejecutas el flujo a mano): se publica un Release nuevo.
3. Obtainium lo detecta al revisar (según su configuración) y te ofrece instalarlo. Confirma en Android.
4. Ya instalada, la app se actualiza encima y conserva sus datos (misma firma).

## Si algo falla

- **No hay Release:** faltan los 4 secretos de firma o el evento no fue push a `main` ni ejecución manual. Mira el trabajo `android-play`.
- **Android dice que la app no se puede instalar sobre la existente:** firma distinta; cumple la advertencia 1 y desinstala.
- **Obtainium no ve el repositorio:** revisa el token (caducidad, solo este repositorio, Contents lectura).
