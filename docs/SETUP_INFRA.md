# Puesta en marcha de la infraestructura

Checklist para levantar El Vestuario en cuentas nuevas. **Todo se hace a mano**, en este orden. Los valores entre `< >` son placeholders.

> **Nunca** linkear, pushear ni deployar contra el proyecto Supabase de Uncas. Uncas es otro producto en producción. Todos los comandos de esta guía apuntan solo al proyecto nuevo de El Vestuario.

Índice:

1. [Supabase: proyecto y schema](#1-supabase-proyecto-y-schema)
2. [Supabase: datos de configuración y buckets](#2-supabase-datos-de-configuración-y-buckets)
3. [Supabase: Auth](#3-supabase-auth)
4. [Edge Functions](#4-edge-functions)
5. [Secrets y variables de entorno](#5-secrets-y-variables-de-entorno)
6. [Jobs de pg_cron](#6-jobs-de-pg_cron)
7. [EAS](#7-eas)
8. [Firebase (push Android)](#8-firebase-push-android)
9. [Apple y Google Play](#9-apple-y-google-play)
10. [Vercel](#10-vercel)
11. [Resend](#11-resend)
12. [Mercado Pago](#12-mercado-pago)
13. [Prueba final](#13-prueba-final)

---

## 1. Supabase: proyecto y schema

- [ ] Crear un proyecto Supabase nuevo para El Vestuario. Anotar el `<nuevo-ref>`.
  - El plan Free permite **2 proyectos activos por owner**. Si la cuenta ya tiene dos, pausar uno o usar otra organización.
  - En plan Free el proyecto se **pausa tras 7 días sin actividad** y no tiene backups automáticos. Respaldar con `node scripts/backup-supabase.mjs` (pide `SUPABASE_DB_URL` y `BACKUP_DIR`).
- [ ] En Database › Extensions, habilitar `pg_cron` y `pg_net`. El baseline crea `pg_net` (`IF NOT EXISTS`) pero no `pg_cron`.
- [ ] Aplicar el baseline. Una de dos:
  - CLI, linkeando **solo** el proyecto nuevo:

    ```bash
    supabase link --project-ref <nuevo-ref>
    supabase db push
    ```

    Antes de `db push`, confirmar con `supabase projects list` (o mirando `supabase/.temp/project-ref`) que el link apunta a `<nuevo-ref>`.
  - SQL Editor: pegar y correr `supabase/migrations/00000000000000_baseline.sql`. Es un archivo grande (~625 KB): si el editor lo rechaza, usar la CLI.
- [ ] Verificar: 73 tablas en `public`, todas con RLS, y 8 buckets en Storage.

## 2. Supabase: datos de configuración y buckets

El baseline es solo schema. `supabase/seed.sql` corre únicamente en local. En cloud hay que insertar a mano, con valores neutros del club:

- [ ] `gimnasio_config`: una fila (`id = 1`).
- [ ] `division_automatica_config`: una fila (`id = true`, `activa = false` hasta configurarla).
- [ ] `tenis_config`: una fila (`id = true`) con `alias_pago` y los cuatro precios (`precio_socio_single`, `precio_socio_dobles`, `precio_nosocio_single`, `precio_nosocio_dobles`). Los defaults del baseline no son del club nuevo: cargar los reales.
- [ ] `tenis_canchas`: una fila por cancha (`nombre`, `orden`). Solo si se usa el módulo de tenis.
- [ ] `tenis_horarios`: una fila por día (`dia_semana` 1 = lunes … 7 = domingo, `hora_desde`, `hora_hasta`). Solo si se usa tenis.
- [ ] `categorias_socio`: al menos una categoría (`socios.categoria_id` es `NOT NULL`). Algunas reglas SQL buscan por nombre: `Vitalicio` y `Becado <Deporte>` quedan exentas de deuda y `Becado %` cuenta como servicio deportivo.
- [ ] `servicios_opcionales`: catálogo del club. Los nombres importan: `Rugby` / `Hockey` asignan división automática; `%gimnasio%` y `%pileta%` habilitan el acceso al gimnasio y a la pileta.
- [ ] `divisiones`: las del club. Solo admin las crea o edita.
- [ ] Revisar que existan los 8 buckets: `beneficios`, `comprobantes`, `fichajes`, `legales`, `noticias-imagenes`, `protocolos`, `socios-fotos`, `tenis-comprobantes`. Si falta alguno, copiar el bloque de buckets de `supabase/seed.sql`.
- [ ] Crear el primer usuario admin (Auth › Users) y su fila en `profiles` con `rol = 'admin'` y `roles = ARRAY['admin']`.

Como referencia de formato se puede usar `supabase/seed.sql`, sin sus usuarios demo ni su contraseña local.

## 3. Supabase: Auth

- [ ] Authentication › URL Configuration:
  - Site URL: `https://<club-domain>`.
  - Redirect URLs: `elvestuario://**` y `https://<club-domain>/reset-password`. Para el dev build, el mismo esquema.
- [ ] SMTP propio con Resend (Authentication › SMTP): host `smtp.resend.com`, usuario `resend`, contraseña = API key de Resend, remitente del dominio verificado (sección 11). Sin SMTP propio, Supabase limita mucho el envío de mails.
- [ ] Rate limits (Authentication › Rate Limits): revisar inicios de sesión y altas. Muchos socios entran desde la misma red del club; un límite bajo bloquea logins legítimos.
- [ ] Confirmar que el flujo de recupero usa la plantilla con link a la app o a `/reset-password`.

## 4. Edge Functions

`verify_jwt` no está declarado en `supabase/config.toml`: depende del flag al deployar. Deploy:

```bash
supabase functions deploy <nombre>                  # JWT activo
supabase functions deploy <nombre> --no-verify-jwt  # las marcadas abajo
```

| Función | `--no-verify-jwt` | Invocada por cron | Quién la llama |
|---|---|---|---|
| `actualizar-mi-mail` | no | no | app (usuario logueado) |
| `admin-socios` | no | no | app / web Secretaría |
| `admin-usuarios` | no | no | web Subcomisión / admin |
| `aviso-inactividad-gimnasio` | **sí** | sí | pg_cron (módulo gimnasio) |
| `gimnasio-turnos` | no | no | app (turnero) |
| `gimnasio-turnos-admin` | no | no | app / web (gestión del gimnasio) |
| `gimnasio-turnos-fijos` | **sí** | sí | pg_cron (módulo gimnasio) |
| `importar-deuda` | no | no | web Secretaría. El código dice "verify_jwt ACTIVO"; `docs/SCRUB_REPORT.md` §9.2 la lista con `--no-verify-jwt`: a verificar, se recomienda JWT activo |
| `importar-servicios` | no | no | web Secretaría (valida el JWT en el código) |
| `importar-socios` | no | no | web Secretaría (valida el JWT en el código) |
| `login-dni` | **sí** | no | app y web, antes de tener sesión |
| `notifications` | no | no | app / web (push de noticias, calendario, etc.) |
| `recordatorio-debito` | **sí** | sí | pg_cron |
| `recordatorio-deuda` | **sí** | sí | pg_cron |
| `recordatorio-eventos` | **sí** | sí | pg_cron |
| `registro-tutor` | **sí** | no | app, sin sesión (alta de tutor) |
| `socios-pagos` | **sí** | no | webhook de Mercado Pago (ver sección 12) |
| `socios-qr` | no | no | app (carnet y escaneo) |
| `tenis-cron` | **sí** | sí | pg_cron (módulo tenis) |
| `tenis-gestion` | no | no | app (gestora y canchero de tenis) |
| `tenis-invitados` | **sí** | no | web pública `/tenis/reservar` |

- [ ] Deployar todas las funciones de la tabla.
- [ ] Recomendado: declarar `[functions.<nombre>] verify_jwt = false` en `supabase/config.toml` para no depender de acordarse del flag.

## 5. Secrets y variables de entorno

Dónde se carga cada una:

- **Supabase**: `supabase secrets set NOMBRE=valor` o Dashboard › Edge Functions › Secrets.
- **EAS**: variables del proyecto en EAS, en `preview` **y** en `production` (y `development` si se usa).
- **Vercel**: Settings › Environment Variables del proyecto web.
- **Local**: `app/.env.local`, `web/.env.local` o el entorno del shell (nunca al repo).

| Variable | Dónde se carga | Para qué |
|---|---|---|
| `SUPABASE_URL` | Supabase (la inyecta sola) / local para scripts | URL del proyecto en Edge Functions y scripts |
| `SUPABASE_ANON_KEY` | Supabase (la inyecta sola) | Cliente con el JWT del usuario (`login-dni`, `tenis-gestion`) |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase (la inyecta sola) / local para scripts | Cliente admin. Nunca en app ni web |
| `CRON_SECRET` | Supabase | Valida el header `x-cron-secret` de los jobs de pg_cron. Es el mismo valor que se pone en la sección 6 |
| `RESEND_API_KEY` | Supabase | Envío de mails (Resend) |
| `CLUB_EMAIL_FROM` | Supabase | Remitente de los mails (dominio verificado en Resend) |
| `SITE_URL` | Supabase | URL pública del sitio (links de mails, CORS de `tenis-invitados`). Sin ella cae a `http://localhost:3000` |
| `TENIS_HMAC_KEY` | Supabase | Firma de los tokens de confirmación de reservas de tenis |
| `RECUPERO_HMAC_KEY` | Supabase | HMAC del límite de intentos de recupero de contraseña. Opcional (si falta usa la service role); recomendado |
| `FEATURE_LESIONES` | Supabase (opcional) | `true` prende el push de lesiones. Sin cargar = apagado |
| `MERCADOPAGO_ACCESS_TOKEN` | Supabase | **No cargar** hasta el rediseño de Mercado Pago (sección 12) |
| `AWS_ACCESS_KEY_ID` | — | **No cargar**: Rekognition eliminado |
| `AWS_SECRET_ACCESS_KEY` | — | **No cargar**: Rekognition eliminado |
| `AWS_REGION` | — | **No cargar**: Rekognition eliminado |
| `EXPO_PUBLIC_SUPABASE_URL` | EAS (`preview` y `production`) / `app/.env.local` | URL de Supabase en la app |
| `EXPO_PUBLIC_SUPABASE_ANON_KEY` | EAS (`preview` y `production`) / `app/.env.local` | Clave anon o publishable en la app |
| `EXPO_PUBLIC_SITE_URL` | EAS (`preview` y `production`) / `app/.env.local` | URL del sitio (eliminar cuenta, legales, recupero) |
| `APP_VARIANT` | `app/eas.json` (perfil `development`) | `development` → nombre "El Vestuario (Dev)" y bundle `app.elvestuario.dev`. No cargar a mano |
| `GOOGLE_SERVICES_JSON` | EAS, variable de tipo **archivo** (`preview` y `production`) | Path al `google-services.json` en el build (sección 8) |
| `NEXT_PUBLIC_SUPABASE_URL` | Vercel / `web/.env.local` | URL de Supabase en la web y base de las Edge Functions |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Vercel / `web/.env.local` | Clave anon o publishable en la web |
| `NEXT_PUBLIC_SITE_URL` | Vercel / `web/.env.local` | URL pública del sitio |
| `SUPABASE_DB_URL` | Local (shell) | Connection string para `scripts/backup-supabase.mjs` |
| `BACKUP_DIR` | Local (shell) | Carpeta de destino de los backups (fuera del repo) |
| `TZ` | Local (tests) | Zona horaria fija para algunos `.check.ts` |

- [ ] Cargar los secrets de Supabase.
- [ ] Cargar las variables de EAS en `preview` **y** `production`.
- [ ] Cargar las variables de Vercel.

## 6. Jobs de pg_cron

Ninguna migración registra jobs: se crean a mano en el SQL Editor del proyecto nuevo, después de deployar las funciones y cargar `CRON_SECRET`.

| Job | Schedule (UTC) | Qué invoca | Header `x-cron-secret` |
|---|---|---|---|
| `recordatorio-debito-automatico` | `0 10 * * *` (diario) | `recordatorio-debito` | sí |
| `aviso-inactividad-gimnasio` | `0 13 * * 1` (lunes) | `aviso-inactividad-gimnasio` | sí |
| `gimnasio-turnos-fijos` | `*/15 * * * *` | `gimnasio-turnos-fijos` | sí |
| `recordatorio-deuda-mensual` | `0 13 22 * *` (día 22) | `recordatorio-deuda` | sí |
| `recordatorio-eventos` | `*/5 * * * *` | `recordatorio-eventos` | sí |
| `tenis-cron` | `*/5 * * * *` | `tenis-cron` | sí |
| `pase-de-temporada` | `5 3 1 1 *` (1 de enero) | `SELECT public.pase_de_temporada();` (SQL local) | no |

> **No registrar `cobro-mensual-socios`**: el débito con tarjeta se eliminó.

Registrar solo los jobs de los módulos que el club usa (gimnasio y tenis son opcionales).

Plantilla para los jobs HTTP:

```sql
select cron.schedule(
  '<job>',
  '<schedule>',
  $$
  select net.http_post(
    url     := 'https://<project-ref>.supabase.co/functions/v1/<funcion>',
    headers := jsonb_build_object(
      'Content-Type',  'application/json',
      'x-cron-secret', '<CRON_SECRET>'
    ),
    body    := '{}'::jsonb
  );
  $$
);
```

Job SQL:

```sql
select cron.schedule('pase-de-temporada', '5 3 1 1 *', $$select public.pase_de_temporada();$$);
```

- [ ] Registrar los jobs.
- [ ] Verificar con `select jobname, schedule from cron.job;` y, tras la primera corrida, `select * from cron.job_run_details order by start_time desc limit 20;`.
- [ ] Alternativa recomendada: guardar la URL y el secret en Supabase Vault y leerlos desde el job, en vez de pegarlos en texto plano.

## 7. EAS

- [ ] Desde `app/`: `eas init`. Crea el proyecto en la cuenta nueva y escribe `extra.eas.projectId` y `owner` en `app/app.config.js` (hoy no están, a propósito).
- [ ] Si se usa EAS Update: `eas update:configure` para regenerar `updates.url`.
- [ ] Cargar las variables de la sección 5 en `preview` **y** `production`.
- [ ] Antes de cada `eas build --profile production` para iOS: `npm run version:bump` desde `app/`.
- [ ] `app/eas.json` › `production.ios.credentialsSource` es `local`: hace falta un `credentials.json` local con el certificado y el perfil, o cambiarlo a `remote` para que EAS los gestione. A decidir.

## 8. Firebase (push Android)

- [ ] Crear un proyecto Firebase.
- [ ] Registrar dos apps Android: `app.elvestuario` y `app.elvestuario.dev`. Sin la `.dev`, el dev build no recibe push.
- [ ] Descargar el `google-services.json` (con las dos apps) y subirlo a EAS como variable de tipo archivo `GOOGLE_SERVICES_JSON` en `preview` y `production`. `app/app.config.js` lo lee en `android.googleServicesFile`; en local cae a `app/google-services.json` (está en `.gitignore`).
- [ ] Firebase › Cuentas de servicio › generar clave privada (JSON).
- [ ] En EAS › Credentials › Android › **Google Service Account** (FCM V1), subir ese JSON. No usar "FCM (Legacy)".

## 9. Apple y Google Play

Apple:

- [ ] Crear el App ID `app.elvestuario` (y `app.elvestuario.dev` si se distribuye el dev build).
- [ ] Crear la app en App Store Connect. Anotar el `ascAppId`.
- [ ] Crear una API key de App Store Connect (Users and Access › Integrations) para `eas submit`.
- [ ] Recordar: `eas submit` no agrega el build a los grupos de TestFlight; se hace a mano.

Google Play:

- [ ] Crear la app en Play Console con el package `app.elvestuario`.
- [ ] Crear una cuenta de servicio de Google Cloud con acceso a Play Console y descargar su JSON.
- [ ] Cuenta de desarrollador nueva: Closed Testing con **12 testers durante 14 días** antes de poder pasar a Producción.
- [ ] El primer `.aab` se sube a mano; después puede usarse `eas submit`.

Después de las dos:

- [ ] Volver a crear la sección `submit` de `app/eas.json` (fue eliminada) con `ascAppId`, la API key de Apple y el path al JSON de la cuenta de servicio de Google (fuera del repo).

## 10. Vercel

- [ ] Crear el proyecto desde el repo, con **Root Directory = `web`**. `web/vercel.json` ya fija `next build --webpack`.
- [ ] Cargar `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` y `NEXT_PUBLIC_SITE_URL` con visibilidad de configuración (no "sensitive"), para que el build las vea.
- [ ] Agregar el dominio `<club-domain>` y configurar el DNS.
- [ ] Revisar que respondan `/soporte`, `/privacidad`, `/eliminar-cuenta` y `/reset-password` (las fichas de las tiendas apuntan a las tres primeras).

## 11. Resend

- [ ] Agregar y verificar el dominio de envío (registros DNS SPF y DKIM).
- [ ] Crear una API key → `RESEND_API_KEY` en Supabase.
- [ ] Definir el remitente → `CLUB_EMAIL_FROM` en Supabase (por ejemplo `El Vestuario <no-reply@<club-domain>>`).
- [ ] Usar la misma key en el SMTP de Auth (sección 3).

## 12. Mercado Pago

- [ ] **Pendiente de rediseño** (plan Gestión). `socios-pagos` conserva solo `checkout` y `webhook`; el débito con tarjeta se eliminó.
- [ ] Antes de salir a producción, el webhook tiene que validar la firma `x-signature` de Mercado Pago. Hoy no la valida, y la función se deploya con `--no-verify-jwt`.
- [ ] Hasta entonces, no cargar `MERCADOPAGO_ACCESS_TOKEN`.

## 13. Prueba final

En un teléfono con el build de `preview`, y en la web:

- [ ] Login por DNI (`login-dni`) y por mail.
- [ ] Recupero de contraseña: llega el mail (Resend) y el link abre la app o `/reset-password`.
- [ ] Carnet QR del socio y escaneo desde un lector (Gimnasio, Canchero o Pileta): estado correcto para un socio al día y uno con deuda.
- [ ] Push: publicar una noticia y confirmar que llega en Android e iOS. Revisar los tickets de Expo en los logs de `notifications`.
- [ ] Cron: tras unos minutos, `cron.job_run_details` muestra corridas exitosas de `recordatorio-eventos` y `tenis-cron` (si están registrados), y sus logs no tienen 401.
- [ ] Paneles web: login en Subcomisión, Secretaría, Gimnasio (accesos), Buffet y Beneficios, cada uno con un usuario de ese rol.
- [ ] Tenis (si se usa): reserva de un socio y reserva de invitado desde `/tenis/reservar` con el mail de confirmación.
