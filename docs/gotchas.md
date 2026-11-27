# Gotchas técnicos

Lecciones que siguen vigentes en El Vestuario. Cada una tiene **Síntoma**, **Causa** y **Qué hacer**. Cuando el arreglo vive en el código, se indica dónde.

Índice:

- [Auth y sesión](#auth-y-sesión)
- [Datos y PostgREST](#datos-y-postgrest)
- [Push](#push)
- [Build, EAS y tiendas](#build-eas-y-tiendas)
- [Assets y permisos nativos](#assets-y-permisos-nativos)
- [Seguridad en la base](#seguridad-en-la-base)
- [Web (Vercel)](#web-vercel)
- [Aprendido en la Fase 2](#aprendido-en-la-fase-2)

---

## Auth y sesión

### `onAuthStateChange` nunca `async` ni con `await` de una query

- **Síntoma**: la app queda colgada en la splash o una query no vuelve nunca después de un login o de un refresh del token.
- **Causa**: GoTrue corre el callback de `supabase.auth.onAuthStateChange` bajo un lock exclusivo. Cualquier llamada a Supabase dentro del callback (`.from()`, `.auth.*`) espera ese mismo lock y se bloquea para siempre. Es un comportamiento conocido de supabase-js.
- **Qué hacer**: el callback es síncrono y solo actualiza el store. Las queries se disparan con `setTimeout(() => { ... }, 0)`, que corre cuando el lock ya se liberó. Ver `app/app/_layout.tsx` (listener de sesión, carga del perfil dentro del `setTimeout`).

### React Navigation v7 + New Architecture: el layout raíz siempre renderiza

- **Síntoma**: re-suscripciones en loop, pantallas que parpadean o navegación que se desmonta al arrancar.
- **Causa**: con React Navigation v7 y la New Architecture (`newArchEnabled: true` en `app/app.config.js`), devolver `null` desde el layout raíz desmonta el navegador, y `useRootNavigationState()` en la raíz provoca suscripciones repetidas.
- **Qué hacer**: nunca `return null` en el layout raíz ni usar `useRootNavigationState()`. Siempre se renderiza `<Slot />` y la splash tapa la UI hasta que todo resuelve. Para saber si el layout está montado se usa un flag `mounted` simple. Ver `app/app/_layout.tsx`.

### La splash espera fuentes, sesión, rol y términos, con tope

- **Síntoma**: pantalla negra infinita si Supabase no responde, o un flash de la pantalla equivocada si la splash se oculta antes de tiempo.
- **Causa**: el destino inicial depende de las fuentes, la sesión, el rol, la aceptación de términos y otros estados (acceso restringido, mail sintético, recupero de contraseña).
- **Qué hacer**: `SplashScreen.preventAutoHideAsync()` al cargar y `hideAsync()` recién cuando todo resolvió. Además, un temporizador de seguridad de 8 s oculta la splash igual (en el peor caso cae al login). Ver `app/app/_layout.tsx`.

### TOTP y biometría se borran en `signOut()`

- **Síntoma**: en un teléfono compartido (grupos familiares), el siguiente usuario ve el carnet o entra con las credenciales del anterior.
- **Causa**: el secreto TOTP del carnet y las credenciales de biometría quedan guardados en SecureStore.
- **Qué hacer**:
  - El secreto TOTP se guarda con una clave por usuario o socio (`totp_secret_<id>`, función `totpSecretKey` en `app/hooks/useCarnet.ts`). Un tutor cachea uno por cada menor.
  - Las credenciales de biometría usan claves fijas (`biometria_email`, `biometria_password` en `app/hooks/useLogin.ts`): hay un solo juego por dispositivo, no uno por usuario.
  - `signOut()` borra las credenciales de biometría, el TOTP del usuario y los de sus menores. Ver `app/hooks/useSignOut.ts`. Todo cierre de sesión de la UI tiene que pasar por ese hook.

---

## Datos y PostgREST

### PostgREST devuelve como máximo 1000 filas

- **Síntoma**: listados, informes o exportaciones que se cortan en 1000 filas sin ningún error.
- **Causa**: `max_rows = 1000` (ver `supabase/config.toml`, y es el valor por defecto en cloud). Sin `.range()`, PostgREST trunca la respuesta.
- **Qué hacer**: usar `selectAllRows`, que pagina con `.range()`. Está en `app/lib/supabase.ts` y en `web/lib/supabase.ts`.

### `.in()` con miles de ids rompe la URL

- **Síntoma**: error HTTP (URL demasiado larga) o respuesta vacía cuando se filtra por muchos ids.
- **Causa**: `.in('col', ids)` viaja en la query string del GET.
- **Qué hacer**: partir los ids en lotes de 100. Ejemplos: `PUSH_TOKENS_IN_CHUNK_SIZE` en `supabase/functions/notifications/index.ts`, `ID_CHUNK_SIZE` en `supabase/functions/gimnasio-turnos-admin/index.ts` y `supabase/functions/gimnasio-turnos-fijos/index.ts`.

---

## Push

### Expo Push: endpoint, lotes de 100 y revisar la respuesta

- **Síntoma**: los push no llegan y no hay errores en los logs.
- **Causa**: Expo responde 200 aunque fallen mensajes puntuales. El detalle está en cada ticket del array `data` (`DeviceNotRegistered`, `InvalidCredentials`, etc.). Además, Expo acepta como máximo 100 mensajes por pedido.
- **Qué hacer**: enviar a `https://exp.host/--/api/v2/push/send` en lotes de 100 y revisar el `status` de cada ticket. Ver `EXPO_PUSH_URL` y `EXPO_PUSH_CHUNK_SIZE` en `supabase/functions/notifications/index.ts` y en `supabase/functions/gimnasio-turnos-admin/index.ts`.

### El dev build no recibe push si su package no está en Firebase

- **Síntoma**: el build de producción recibe push y el dev build no.
- **Causa**: el dev build usa otro package (`app.elvestuario.dev`, según `APP_VARIANT` en `app/app.config.js`). FCM solo entrega a apps registradas en el proyecto de Firebase.
- **Qué hacer**: registrar los dos packages (`app.elvestuario` y `app.elvestuario.dev`) en el mismo proyecto de Firebase y usar un `google-services.json` que los incluya a los dos.

### FCM V1 en EAS va en "Google Service Account"

- **Síntoma**: los tickets de Expo vuelven con `InvalidCredentials` en Android.
- **Causa**: la clave de FCM V1 se cargó en el campo "FCM (Legacy)" de las credenciales de EAS.
- **Qué hacer**: subir el JSON de la cuenta de servicio de Firebase en EAS › Credentials › Android › "Google Service Account" (FCM V1).

---

## Build, EAS y tiendas

### Las env vars de EAS son por entorno

- **Síntoma**: el build de `preview` arranca sin URL de Supabase, o funciona en `preview` y falla en `production`.
- **Causa**: las variables de EAS se cargan por entorno (`development`, `preview`, `production`). Una variable cargada solo en uno no existe en los otros.
- **Qué hacer**: cargar cada variable en `preview` **y** en `production` (y en `development` si se usa). Ver `docs/SETUP_INFRA.md`.

### `eas submit` en iOS no agrega el build a los grupos de TestFlight

- **Síntoma**: el build está subido y procesado, pero ningún tester lo ve.
- **Causa**: `eas submit` solo sube el binario a App Store Connect.
- **Qué hacer**: agregarlo a mano en App Store Connect › TestFlight › grupo › Builds › "+".

### Una versión aprobada en App Store cierra el "tren"

- **Síntoma**: App Store Connect rechaza el build nuevo porque la versión ya fue aprobada o publicada.
- **Causa**: una vez aprobada, una `version` (por ejemplo `1.0.9`) no acepta más builds. `eas.json` autoincrementa el número de build (`autoIncrement`, `appVersionSource: remote`), pero no la `version`.
- **Qué hacer**: antes de cada `eas build --profile production` para iOS, correr `npm run version:bump` desde `app/` (`app/scripts/bump-version.mjs`). Las OTA están atadas a la versión nativa (`runtimeVersion.policy = 'appVersion'`): subir la versión deja a los clientes viejos sin las OTA nuevas.

### Cuentas nuevas de Google Play: Closed Testing antes de Producción

- **Síntoma**: Play Console no deja pasar la app al track de Producción.
- **Causa**: las cuentas de desarrollador nuevas tienen que pasar por Closed Testing con al menos 12 testers durante 14 días seguidos.
- **Qué hacer**: planificar ese plazo antes del lanzamiento. Ver `docs/SETUP_INFRA.md`.

---

## Assets y permisos nativos

### iOS no reduce las imágenes locales: un asset enorme cuelga el teléfono

- **Síntoma**: el iPhone se congela o la app se cierra sola al abrir una pantalla con el logo.
- **Causa**: iOS decodifica las imágenes empaquetadas en tamaño completo, sin reducirlas. Un logo viejo de 17286×21895 px agotaba la memoria y el sistema mataba la app (jetsam).
- **Qué hacer**: ningún asset empaquetado puede pasar de 2048 px por lado ni de 1 MB. Revisar cada imagen nueva en `app/assets/` antes de commitear.

### `cameraPermission: false` en `expo-image-picker` rompe la cámara en Android

- **Síntoma**: el escáner QR no tiene permiso de cámara en Android, aunque `expo-camera` lo declara.
- **Causa**: en Android, el plugin de `expo-image-picker` interpreta `cameraPermission: false` como "bloquear este permiso en toda la app" y agrega `tools:node="remove"` al `CAMERA` del manifest. En iOS solo omite el texto de Info.plist.
- **Qué hacer**: no poner `cameraPermission: false` en ese plugin. Además, `expo-camera` va antes de `expo-image-picker` en `plugins` (los mods de Info.plist se aplican en orden inverso). Ver `app/app.config.js`. Para verificar un build: `bundletool dump manifest --bundle=<archivo>.aab` y buscar `android.permission.CAMERA`.

---

## Seguridad en la base

### Triggers anti-escalada en `profiles`, `cuotas` y `socios`

- **Síntoma**: un `UPDATE` desde la app o la web falla con "No autorizado…" aunque la RLS lo permita.
- **Causa**: triggers `BEFORE UPDATE` limitan qué columnas puede cambiar cada rol, para que nadie se dé roles, cambie montos o edite datos del padrón:
  - `guard_profiles_role_update` → `guard_profile_role_update()` en `profiles`;
  - `guard_cuotas_update` → `guard_cuota_update()` en `cuotas`;
  - `guard_socios_update`, `guard_socios_nombre_padron_update` y `guard_socios_sexo_update` en `socios`.

  Además, `impedir_borrar_profile_de_socio` impide borrar un profile que tiene socio. Todos están en `supabase/migrations/00000000000000_baseline.sql`.
- **Qué hacer**: las Edge Functions que usan `service_role` quedan exentas: no hay `auth.uid()`, y el guard sale con `RETURN NEW`. Las escrituras privilegiadas van por una Edge Function, no por el cliente. Cuidado: el SQL Editor también corre sin `auth.uid()`, así que tampoco lo frenan los guards.

---

## Web (Vercel)

### Root Directory y `NEXT_PUBLIC_*`

- **Síntoma**: el deploy no encuentra `package.json`, o el build no ve las variables públicas.
- **Causa**: el panel Next.js vive en `web/` dentro del monorepo. Las `NEXT_PUBLIC_*` se incrustan en el bundle en tiempo de build.
- **Qué hacer**: Root Directory = `web`. Cargar las `NEXT_PUBLIC_*` con visibilidad de configuración (no "sensitive"), así el build las puede leer. `web/vercel.json` fija `next build --webpack`.

---

## Aprendido en la Fase 2

### Un `supabase db dump` crudo amplía los permisos

- **Síntoma**: después de aplicar el baseline, `anon` y `authenticated` tienen permisos en tablas y funciones que las migraciones originales revocaban (`tenis_*`, `recupero_intentos`, `recordatorio_eventos_envios`).
- **Causa**: Supabase da `ALL` por default privileges a cada objeto nuevo de `public`. `pg_dump` emite los GRANT que existen, pero no los REVOKE relativos a esos defaults.
- **Qué hacer**: el baseline empieza con `ALTER DEFAULT PRIVILEGES … REVOKE` y los restaura al final. Si se regenera, mantener ese bloque. Ver el header de `supabase/migrations/00000000000000_baseline.sql`.

### El dump por defecto omite el schema `storage`

- **Síntoma**: proyecto nuevo sin buckets, o con buckets sin policies (las subidas fallan con 403).
- **Causa**: `supabase db dump` no incluye `storage`.
- **Qué hacer**: los 8 buckets y las policies de `storage.objects` están escritos a mano al final del baseline. Si se regenera, volver a agregarlos.

### Filas singleton y catálogos solo en el seed

- **Síntoma**: en un proyecto cloud nuevo fallan el gimnasio, la división automática o tenis, y no se pueden dar de alta socios.
- **Causa**: el baseline es solo schema. `gimnasio_config`, `division_automatica_config`, `tenis_config`, las canchas, `tenis_horarios` y los catálogos (`categorias_socio`, `servicios_opcionales`) solo están en `supabase/seed.sql`, que no corre en cloud. `socios.categoria_id` es `NOT NULL`.
- **Qué hacer**: insertarlas a mano en cada proyecto nuevo. Ver `docs/SETUP_INFRA.md`.

### Un trigger plpgsql que usa una columna borrada falla al ejecutarse, no al crearse

- **Síntoma**: el baseline se aplica sin errores y después un `UPDATE` revienta con "record has no field…".
- **Causa**: plpgsql no valida el cuerpo contra el schema al crear la función (además, el dump usa `check_function_bodies = false`).
- **Qué hacer**: al borrar una columna, buscarla en los cuerpos de las funciones (`rg` sobre el baseline) y probar el trigger con un `UPDATE` real. Pasó con las columnas de tarjeta y `guard_socio_update()`.

### `unaccent` y `btree_gist` viven en `public`

- **Síntoma**: "function unaccent(text) does not exist" si se mueven las extensiones a `extensions`.
- **Causa**: las RPC llaman `unaccent(...)` sin calificar, con `search_path = public`.
- **Qué hacer**: dejarlas en `public` (decisión #12). Si se mueven, calificar todas las llamadas. Al aplicar el baseline aparece un WARNING 01007 en los GRANT a sus funciones: es inocuo.

### El ícono de notificación de Android tiene que ser blanco sobre transparente

- **Síntoma**: en Android, la notificación muestra un cuadrado gris o blanco.
- **Causa**: Android usa solo el canal alfa del ícono de notificación.
- **Qué hacer**: usar una silueta blanca sobre fondo transparente. Ver `app/assets/images/notification-icon.png` y el plugin `expo-notifications` en `app/app.config.js`.

### Los `.check.ts` fijan colores del tema

- **Síntoma**: cambiar la paleta rompe checks que no parecen relacionados.
- **Causa**: `app/lib/tokens.check.ts`, `app/lib/contraste.check.ts` y `web/lib/contraste.check.ts` comparan contra valores hex fijos.
- **Qué hacer**: al cambiar `app/constants/theme.ts` o `web/app/globals.css`, actualizar esos checks y correrlos con `npx tsx`.

### `gitleaks --no-git` no lee `.gitignore`

- **Síntoma**: gitleaks escanea `node_modules`, `.next`, etc., y tira miles de falsos positivos.
- **Causa**: en modo `--no-git` no hay índice de git.
- **Qué hacer**: `gitleaks detect --no-git --config .gitleaks.toml`. El allowlist de carpetas está en `.gitleaks.toml`.

### Git Bash convierte los paths de Windows

- **Síntoma**: un argumento que empieza con `/` (por ejemplo `/functions/v1/...` o un path dentro de un contenedor) llega convertido a `C:/Program Files/Git/...`.
- **Causa**: MSYS convierte automáticamente los argumentos con forma de path.
- **Qué hacer**: anteponer `MSYS_NO_PATHCONV=1` al comando.

### Supabase local en los puertos 563xx

- **Síntoma**: `supabase start` falla porque el puerto ya está en uso.
- **Causa**: otros stacks locales de Supabase usan los puertos por defecto o el rango 553xx.
- **Qué hacer**: `supabase/config.toml` usa 563xx (API 56321, DB 56322, Studio 56323, Inbucket 56324). No volver a los puertos por defecto.

### `supabase/tests/*.sql` todavía apuntan a migraciones borradas

- **Síntoma**: los tests SQL fallan al cargar.
- **Causa**: son scripts psql planos (no pgTAP) que hacen `\ir ../migrations/<archivo>` sobre las 116 migraciones de origen, que se consolidaron en el baseline.
- **Qué hacer**: pendiente reescribirlos para que carguen el baseline. Hasta entonces no corren. `supabase/tests/reservas_tenis.sql` además espera el alias de tenis del club de origen.
