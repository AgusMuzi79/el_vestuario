# SCRUB_REPORT — El Vestuario

Inventario de limpieza de la copia de `AgusMuzi79/rugby_app_gestion` @ `c35ef389c25c02aef036a6f55c0b57dfeb9674ab` (2026-11-27).

- Fase 1: solo lectura. No se modificó ningún archivo del repo y no hubo conexión a Supabase cloud.
- Los valores sensibles (claves, mails personales, números de socio) aparecen enmascarados o solo se indica que existen.
- Acciones propuestas: **cambiar**, **parametrizar por club** (pasa a `CLUB_CONFIG`), **borrar**, **dejar**. Cuando hay duda, la propuesta es *dejar* y se anota para que decida el dueño del producto.

## 0. Resumen ejecutivo

| Tema | Hallazgo | Propuesta |
|---|---|---|
| Archivos sensibles trackeados | Ninguno (`*.p8`, `google-services.json`, `.env*`, keystores, `data/`, planillas) | — |
| Secretos en texto | `.claude/context/stack.md:30,34`: anon JWT y publishable key del proyecto cloud de Uncas (públicas por diseño) | Borrar |
| PII | `.claude/context/historial.md:337`: 4 mails personales. `app/constants/carnetBadge.ts`: 18 números de socio reales (badge "J") | Borrar |
| Riesgo activo | `socios-pagos` → acción `associate-card` recibe PAN + CVV en el body (`supabase/functions/socios-pagos/index.ts:75-78, 416-431`) | Borrar |
| Identidad app | `com.uncas.rugbyapp(.dev)`, slug `uncas-rugby-app`, scheme `uncasrugby`, EAS projectId/updates.url, `submit.production.ios` con ids de Apple | Cambiar a `app.elvestuario`, sacar EAS ids y `submit` |
| Supabase ref | `tlexvbattnzpmdftjsao`: 28 ocurrencias en 26 archivos (10 scripts, 7 migraciones con crons comentados, docs) | Borrar/parametrizar |
| Dominio | `uncasapp.com` hardcodeado en 9 archivos de código (deep links, CORS, mails). No existe `SITE_URL` | Parametrizar (env `SITE_URL` + `CLUB_CONFIG`) |
| Mail sintético | `@uncas.local` en ~20 archivos, 3 constantes duplicadas | Parametrizar (una sola constante) |
| Texto "Uncas" | app 57 líneas / web 39 / functions 65 / migraciones 3 / scripts 12 (sin contar Markdown). `PanelSidebar` lo parte en `UN`+`CAS` | Parametrizar `CLUB_CONFIG.nombre` |
| Deportes | `rugby/hockey/tenis` en CHECK de `divisiones.deporte` y `profiles.deporte` y listas fijas | Parametrizar (lista en config; CHECK se revisa en multi-tenant) |
| Regla `exento` | Por nombre de categoría (`Vitalicio`, `Becado %`) en SQL, migración `20261011000000` L.172 | Dejar y anotar (se resuelve en multi-tenant con flag en categoría) |
| Badge "J" | `app/constants/carnetBadge.ts` + `carnet.tsx` L.18, 178-183, 619-628 | Borrar |
| Imágenes | Ninguna > 1 MB. Solo 4 capturas de tablet (2160×3840) superan 2048 px. `logo.png` 1617×2048 | Reemplazar por placeholders "EV" |
| Tema | Mobile centralizado en `app/constants/theme.ts`, pero sin modo claro (`isDark: true` fijo), 158 hex sueltos en 48 archivos; web en `@theme` de `globals.css` | Tema neutro provisorio con estructura claro/oscuro |
| `fontSize` sueltos | 984 en app | Anotar: conviene escala tipográfica central |
| NUVIX | Parsers atados al formato Crystal Reports de Uncas | Dejar como integración opcional por club |
| MP débito con tarjeta | Acciones dentro de `socios-pagos` (no son funciones aparte); nadie las invoca | Borrar tarjeta; rescatar preferencia + webhook + dedupe |
| Rekognition | Rama `validate-photo` en `admin-socios`, descartada en 2026-09 | Borrar la rama |
| Comprobantes viejos | Ya borrados; `declarar-comprobante` devuelve 410. El flujo de tenis (bucket `tenis-comprobantes`) es la mejor base para Gestión | Borrar el 410; dejar tenis como base |
| Migraciones | 116: 90 schema, 18 mixtas, 7 data/fix Uncas, 1 seed. 8 crons, todos comentados | Baseline schema-only + seed demo |
| Tests SQL | `supabase/tests` son scripts psql, no pgTAP | Dejar y anotar |

## 0.1 Decisiones que necesito de vos

Marcá OK / cambio en cada una. Lo que no marques queda como "dejar".

1. **Borrar secretos y PII de docs**: claves de `stack.md`, mails de `historial.md`, cuenta demo y `testfreeze@…` en `openspec/changes/importador-mensual-socios/design.md`.
2. **Docs heredados** (`CLAUDE.md`, `.claude/context/*.md`, `prd.md`, `README.md`): propuesta borrar `.claude/context/historial.md` y reemplazar el resto en la Fase 3. ¿Los borro en la Fase 2 o los dejo hasta reescribirlos?
3. **`openspec/`** (8 specs, 2 changes activos, 2 archivados): ¿se conservan como referencia o se vacía para arrancar limpio?
4. **`odd/`** (tareas ODD de Uncas): propuesta borrar.
5. **Mercado Pago tarjeta**: borrar `associate-card`, `remove-card`, `charge-card`, `cobro-mensual` y el cron `cobro-mensual-socios`. ¿Las columnas `mp_card_*` también salen del baseline?
6. **Rekognition**: borrar la rama `validate-photo` con AWS y la dependencia.
7. **Scripts de una sola vez**: borrar los `.mjs` de import/backfill/reconciliación; dejar `backup-supabase.mjs` (parametrizado) y mover `combinar-deuda-nuvix.mjs` a la integración NUVIX.
8. **Módulos fuera del checklist**: **tenis** (17 tablas, 6 migraciones, 3 funciones) y **gimnasio** (turnos, turnos fijos, aviso de inactividad). Propuesta: dejarlos y mapearlos como módulos opcionales. ¿Te parece o alguno es puramente de Uncas?
9. **Código muerto**: `lib/database.types.ts` (raíz), `StripeBackground.tsx`, `useSolicitudBaja.ts`, `UNCAS.png`/`UNCAS.svg`, íconos del template de Expo y SVGs de `web/public`. Propuesta: borrar todo menos `useSolicitudBaja.ts` (flujo dormido, dejar y anotar).
10. **Regla `exento` por nombre de categoría**: propuesta dejarla en esta etapa (Fase 2 no cambia lógica) y resolverla en multi-tenant.
11. **Migraciones mixtas con datos reales**: precios de `20260805000001` L.92-123, socio `0012` en `20260821000001` L.41, backfill rugby en `20260914000000` L.480-482. El baseline schema-only ya los deja afuera; confirmo que tampoco van al seed.
12. **Extensiones `unaccent` y `btree_gist` en `public`**: propuesta dejarlas así en el baseline (moverlas rompe funciones) y anotarlo.

---

## 1. Identificadores y cuentas

### 1.1 Identidad de la app (Expo / EAS / tiendas)

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| app/app.config.js | 5 | `name`: `'Uncas (Dev)'` / `'Uncas Rugby App'` | cambiar: nombre de la marca nueva (El Vestuario) |
| app/app.config.js | 6 | `slug: 'uncas-rugby-app'` | cambiar: debe coincidir con el proyecto EAS nuevo |
| app/app.config.js | 7 | `scheme: 'uncasrugby'` (deep link) | cambiar: esquema nuevo, por ejemplo `elvestuario`; repercute en socios-pagos, recupero-password y en los tests de linkAuth |
| app/app.config.js | 23 | iOS `bundleIdentifier`: `com.uncas.rugbyapp(.dev)` | cambiar: bundle id propio de El Vestuario |
| app/app.config.js | 41 | Android `package`: `com.uncas.rugbyapp(.dev)` | cambiar: package propio |
| app/app.config.js | 45 | `googleServicesFile` leído de `GOOGLE_SERVICES_JSON` o del local `./google-services.json` (el archivo no está en el repo; está en `app/.gitignore`) | dejar el mecanismo y generar un `google-services.json` nuevo para el package nuevo (FCM) |
| app/app.config.js | 55-57 | `runtimeVersion.policy: 'appVersion'` (no contiene id) | dejar |
| app/app.config.js | 59 | `updates.url: https://u.expo.dev/d363d962-…` (id del proyecto EAS de Uncas) | cambiar: URL del proyecto EAS nuevo |
| app/app.config.js | 110 | `extra.eas.projectId: 'd363d962-…'` | cambiar (o borrar y dejar que `eas init` lo regenere) |
| app/app.config.js | — | No hay campo `owner` | parametrizar: agregar el `owner` de la cuenta Expo nueva |
| app/app.config.js | 75, 82, 103 | Textos de permisos (cámara, galería, Face ID) que dicen "Uncas usa…" | cambiar: marca neutra/nueva |
| app/app.config.js | 8 | `version: '1.0.9'` (versión del binario de Uncas) | cambiar: reiniciar en 1.0.0 |
| app/eas.json | 31-40 | `submit.production.ios`: claves `ascApiKeyPath` (`./AuthKey_Q67C….p8`), `ascApiKeyId` (`Q67C…`), `ascApiKeyIssuerId` (`fb43b2cf-…`), `appleTeamId` (`YV3K…`), `ascAppId` (`6801…`) | cambiar: todos pertenecen a la cuenta Apple y a la app de Uncas. Borrar los valores y cargar los de la cuenta nueva. El `.p8` no está en el repo |
| app/eas.json | — | No hay bloque `submit.production.android` (sin ruta de cuenta de servicio de Play) | dejar; agregarlo cuando exista la cuenta de Play nueva |
| app/eas.json | 4, 27 | `appVersionSource: remote` y `credentialsSource: local` | dejar; revisar con la cuenta nueva |
| scripts/package.json | 2 | `"name": "uncas-scripts"` | cambiar |
| .claude/context/estado-expo.md, .claude/context/historial.md, .claude/context/stack.md, README.md | varias | Docs con los bundle ids, scheme, projectId `d363d962-…`, AuthKey `Q67C…`, proyecto Vercel personal `agusmuzi79-4892s/…` y equipo `uncas-rugby-club` | borrar o reescribir: es historia de Uncas |

### 1.2 Supabase (ref `tlexvbattnzpmdftjsao` y URLs `*.supabase.co`)

28 ocurrencias en 26 archivos. No hay otros refs reales; los `x.supabase.co`, `xxx.supabase.co` y `xxxxx.supabase.co` son placeholders de tests y skills.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| scripts/aplicar-mails-recuperables.mjs | 15 | `SUPABASE_URL` hardcodeada, sin fallback a env | parametrizar: leer `process.env.SUPABASE_URL` y que sea obligatoria |
| scripts/backfill-totp-secrets.mjs | 10 | Ídem, hardcodeada | parametrizar |
| scripts/mail-directorio-familiar.mjs | 15 | Ídem, hardcodeada | parametrizar (o borrar el script: es un envío puntual de Uncas) |
| scripts/auditar-dni-vs-carga.mjs | 20 | `process.env.SUPABASE_URL \|\| 'https://tlexvb….supabase.co'` | cambiar: quitar el fallback a Uncas |
| scripts/import-socios-masivo.mjs | 36 | Ídem, con fallback | cambiar |
| scripts/comparar-padron-servicios.mjs | 31 | Ídem, con fallback | cambiar |
| scripts/import-jugadores-hockey.mjs | 56 | Ídem, con fallback | cambiar |
| scripts/push-recordatorio-foto.mjs | 23 | Ídem, con fallback | cambiar |
| scripts/reconciliar-servicios-socios.mjs | 38 | Ídem, con fallback | cambiar |
| scripts/resetear-password-a-dni.mjs | 26 | Ídem, con fallback | cambiar |
| supabase/migrations/20260609000002_mp_card_fields.sql | 41 | URL de la función en un bloque `cron.schedule` comentado | cambiar: placeholder `https://<PROJECT_REF>.supabase.co` (ver §9.3) |
| supabase/migrations/20260826000000_debito_automatico_recordatorio.sql | 45 | Ídem | cambiar |
| supabase/migrations/20261003000002_aviso_inactividad_gimnasio.sql | 31 | Ídem | cambiar |
| supabase/migrations/20261007000000_gimnasio_turnos_fijos_auto.sql | 579 | Ídem | cambiar |
| supabase/migrations/20261011000001_recordatorios_deuda_envios.sql | 70 | Ídem | cambiar |
| supabase/migrations/20261026000000_recordatorio_eventos.sql | 228 | Ídem | cambiar |
| supabase/migrations/20261112000000_reservas_tenis.sql | 2775 | Ídem | cambiar |
| README.md | 349, 353 | Ejemplo de `.env.local` con la URL real | cambiar: placeholder |
| .claude/context/stack.md | 18, 19, 29, 33 | Ref, URL, nombre `uncas_rugby_app`, org `mudqyy…` y mails de los owners | borrar o reescribir |
| CLAUDE.md | 39 | Ref, org `mudqyy…` y mail de la cuenta de la org | cambiar |
| .claude/context/historial.md (205), .claude/context/estado-web.md (7), .claude/context/reglas-negocio.md (47) | — | Menciones del ref | borrar o reescribir |
| openspec/changes/importador-deuda-nuvix/tasks.md (13, 28), openspec/changes/archive/2026-08-05-actualizar-servicios-socios/tasks.md (3) | — | Bitácora de deploys sobre el ref de Uncas | borrar o dejar como historial archivado |
| supabase/config.toml | 5 | `project_id = "rugby_app_gestion"` (id del stack local, no es el ref cloud) | cambiar: por ejemplo `el_vestuario` |
| odd/auditorias/2026-10-26/*.md (5 archivos), odd/tasks/manager-eventos-viaje-tercer-tiempo.md, README.md, CLAUDE.md | — | `rugby_app_gestion` (nombre del contenedor o de la carpeta) | borrar o dejar como historial |

### 1.3 Vercel y dominios

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| README.md | 291 | `https://web-chi-nine-26.vercel.app` (proyecto Vercel personal viejo) | borrar |
| CLAUDE.md | 151 | Pendiente: dar de baja `web-chi-nine-26.vercel.app` | borrar (no aplica a El Vestuario) |
| .claude/context/historial.md | 52, 163, 539, 546, 547, 642 | `web-chi-nine-26.vercel.app`, `rugby-app-gestion.vercel.app`, equipo `uncas-rugby-club` | borrar o reescribir |
| app/components/shared/SobreScreen.tsx | 24 | `URL_ELIMINAR_CUENTA = 'https://uncasapp.com/eliminar-cuenta'` | parametrizar: base URL de la web por env o config |
| app/hooks/useSobre.ts | 132 | `redirectTo: 'https://uncasapp.com/reset-password'` | parametrizar |
| app/lib/rolMovil.ts | 19 | Texto "Entrá desde uncasapp.com." | parametrizar (dominio y marca) |
| supabase/functions/_shared/recupero-password.ts | 26 | `REDIRECT_RECUPERO = 'https://uncasapp.com/reset-password'` | parametrizar: `Deno.env.get('SITE_URL')` o equivalente |
| supabase/functions/_shared/recupero-password.check.ts | 76 | Test que fija esa URL | cambiar junto con el código |
| supabase/functions/_shared/tenisReglas.ts | 319 | `URL_CONFIRMAR = 'https://uncasapp.com/tenis/confirmar'` | parametrizar por club (URL pública o subdominio del club) |
| supabase/functions/_shared/tenisReglas.check.ts | 273 | Test de esa URL | cambiar |
| supabase/functions/tenis-invitados/index.ts | 3, 36, 93, 96-98, 105 | CORS fijo a `https://uncasapp.com`, `https://www.uncasapp.com` y `localhost:3000` | parametrizar: lista de orígenes por env (multi-club) |
| supabase/functions/tenis-gestion/index.ts | 279 | Texto de mail con `uncasapp.com/tenis/reservar` | parametrizar |
| supabase/functions/tenis-cron/index.ts | 227 | Ídem | parametrizar |
| CLAUDE.md (7 ocurrencias), .claude/context/*.md, odd/tasks/{auditoria-ux-socio,web-reset-password,rol-beneficios,reservas-tenis}.md, odd/auditorias/2026-10-26/web-subcomision.md | — | Menciones de `uncasapp.com` en docs | borrar o reescribir |
| web/vercel.json | 1-4 | Solo `buildCommand` y `framework`, sin dominios | dejar |

No aparecen otros dominios `*.vercel.app` ni dominios propios. Los hosts restantes (`exp.host`, `api.resend.com`, `api.mercadopago.com`, `wa.me`, `instagram.com`) son de terceros.

### 1.4 Mails del club, remitentes y Resend

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| web/app/eliminar-cuenta/page.tsx | 36-37 | `mailto:uncasrclub@gmail.com` | parametrizar: contacto del club o soporte de la plataforma |
| web/app/privacidad/page.tsx | 121 | `uncasrclub@gmail.com` | parametrizar |
| web/app/privacidad/page.tsx | 125 | WhatsApp del club `wa.me/<NUM>` con el número visible (`+54 9 249 …`) | parametrizar por club |
| web/app/soporte/page.tsx | 40-41, 46 | Mail y WhatsApp del club | parametrizar |
| app/app/(socio)/cuotas.tsx | 20, 24 | `ALIAS_CLUB = 'cuenta.uncas.rugby'` (alias bancario) y `WHATSAPP_SECRETARIA = '<NUM>'` | parametrizar por club (tabla de configuración del club) |
| README.md | 360 | `supabase secrets set CLUB_EMAIL_FROM=uncasrclub@gmail.com` | cambiar |
| .claude/context/historial.md | 64, 300, 588 | `CLUB_EMAIL_FROM` de Uncas, `no-reply@uncasapp.com`, mail personal | borrar |
| supabase/functions/_shared/email.ts | 7 | Comentario de ejemplo: `CLUB_EMAIL_FROM="UNCAS Rugby Club <no-reply@dominio-del-club.com>"` | cambiar: ejemplo neutro |
| supabase/functions/_shared/email.ts | 53, 59 | Header y footer HTML "UNCAS RUGBY CLUB" | parametrizar por club (nombre, color, logo) |
| scripts/mail-directorio-familiar.mjs | 52, 56, 137, 161 | Plantilla de mail de Uncas | borrar (script puntual de Uncas) |
| supabase/seed.sql | 23-100 (15 ocurrencias) | Usuarios seed `admin@`, `subco@`, `coordinador@`, `entrenador@` y `manager@uncas.club` | cambiar: dominio neutro, por ejemplo `@elvestuario.test` |
| web/app/login/page.tsx | 100 | Placeholder `nombre@uncas.club` | cambiar |

Resend: el dominio verificado `uncasapp.com` solo aparece en docs (`.claude/context/historial.md:170`, `odd/tasks/reservas-tenis.md:38`). En el código el remitente sale siempre del secret `CLUB_EMAIL_FROM`.

### 1.5 Dominio de mail sintético `@uncas.local`, cuenta demo y socio `0012`

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| supabase/functions/_shared/tutores.ts | 11-17 | Genera y detecta `socio-{n}@uncas.local` | parametrizar: una sola constante de dominio sintético (por ejemplo `@<club>.local` o `@elvestuario.local`) |
| supabase/functions/_shared/recupero-password.ts | 5, 11 | `DOMINIO_SINTETICO = '@uncas.local'` | parametrizar (unificar con tutores.ts) |
| supabase/functions/_shared/parse-padron-socios.ts | 142, 174 | Arma mails sintéticos | parametrizar |
| supabase/functions/_shared/tenisReglas.ts | 1031-1036 | `mailDestino` descarta `@uncas.local` | parametrizar |
| supabase/functions/importar-socios/index.ts | 434-435, 619 | Ídem | parametrizar |
| supabase/functions/actualizar-mi-mail/index.ts | 3, 43 | Ídem | parametrizar |
| supabase/functions/recordatorio-debito/index.ts | 137 | Ídem | parametrizar |
| supabase/functions/login-dni/index.ts, supabase/functions/registro-tutor/index.ts | 4, 21 / 15 | Comentarios | cambiar |
| app/hooks/useMailSintetico.ts | 7, 44 | Detección en la app | parametrizar |
| scripts/mail-directorio-familiar.mjs (103, 153), scripts/aplicar-mails-recuperables.mjs (3, 63), scripts/resetear-password-a-dni.mjs (6) | — | Ídem en scripts | parametrizar o borrar |
| supabase/migrations/20260828000000_login_por_dni.sql | 4 | Comentario | dejar (migración histórica) o cambiar el comentario |
| supabase/functions/_shared/recupero-password.check.ts (43-51, 104), supabase/functions/_shared/tenisReglas.check.ts (589-590) | — | Tests | cambiar junto con la constante |
| supabase/migrations/20260821000001_importador_socios.sql | 39, 41 | `ADD COLUMN excluir_de_import` + `UPDATE socios SET excluir_de_import = true WHERE numero_socio = '0012'` | cambiar: la columna se queda, pero el UPDATE con el socio demo de Uncas no corresponde en una base nueva (es inocuo si no existe). Moverlo a seed o borrarlo |
| supabase/functions/importar-socios/index.ts (185, 194), supabase/functions/importar-servicios/index.ts (164, 179), app/lib/database.types.ts (2144, 2175, 2206) | — | Uso de `excluir_de_import` | dejar (feature genérica) |
| openspec/changes/importador-mensual-socios/design.md | 30, 119-124 | Documenta la cuenta demo `demo@uncas.local` / `99999999` / `0012` y una cuenta de prueba `testfreeze@…` | borrar o reescribir: credenciales de review de Uncas |
| openspec/changes/importador-mensual-socios/tasks.md | 7, 14 | Ídem | borrar o reescribir |
| .claude/context/historial.md | 346, 426 | Cuenta demo para App Review | borrar |
| supabase/tests/reservas_tenis.sql (484-485), supabase/functions/_shared/recupero-password.check.ts (102) | — | `'99999999'` como "DNI desconocido" en tests | dejar (dato de prueba genérico) |

### 1.6 Otros identificadores `uncas`

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| supabase/functions/socios-pagos/index.ts | 185-187 | `back_urls` de Mercado Pago: `uncasrugby://pago-exitoso\|fallido\|pendiente` | cambiar o parametrizar: esquema nuevo, derivado de config |
| supabase/functions/_shared/recupero-password.ts | 23 | Comentario sobre el deep link viejo `uncasrugby://reset-password` | cambiar |
| app/lib/linkAuth.check.ts | 18-94 (16 ocurrencias) | Tests con `uncasrugby://…` | cambiar: usar el esquema nuevo o un esquema genérico |
| web/lib/tenis.ts (35), app/lib/tenis.ts (83), supabase/functions/_shared/tenisReglas.ts (48) | — | `alias_pago: 'uncas.tenis.macro'` por defecto (alias bancario de tenis) | parametrizar por club (ya existe en la tabla de config de tenis) |
| supabase/migrations/20261112000000_reservas_tenis.sql | 82 | `alias_pago … default 'uncas.tenis.macro'` | cambiar: default vacío o placeholder |
| supabase/tests/reservas_tenis.sql (250, 579), supabase/functions/_shared/tenisReglas.check.ts (94) | — | Tests del alias | cambiar junto con el default |
| scripts/backup-supabase.mjs | 11, 36 | Carpeta `~/backups-uncas` | cambiar: por ejemplo `~/backups-el-vestuario` |
| CLAUDE.md y odd/tasks/*.md (varios) | — | Referencias a `backups-uncas` | cambiar o borrar |
| supabase/functions/_shared/parse-padron-servicios.ts (8), supabase/functions/_shared/parse-padron-servicios.check.ts (37) | — | Encabezado del padrón NUVIX `"CLUB UNCAS"` | parametrizar: el parser no debería depender del nombre del club |
| supabase/migrations/20260821000000_gimnasio_variantes_padron_servicios.sql | 3 | Comentario `padronserviciossocios_uncas.xls` | dejar (comentario histórico) |
| AsyncStorage y SecureStore | — | Claves `biometria_email`, `biometria_password`, `rugby_offline_queue`, `rugby_offline_queue_no_enviadas`, `terminos_aceptados:<uid>`, `@perfil_foto_<uid>` | dejar: no contienen "uncas". El prefijo `rugby_` es opcional de cambiar |
| Buckets de Storage | — | `noticias-imagenes`, `protocolos`, `socios-fotos`, `beneficios`, `legales`, `tenis-comprobantes`, etc. | dejar: genéricos. En multi-club conviene prefijar las rutas por `club_id` |

Branding visible (no son identificadores, pero conviene inventariarlo para otro bloque): textos "UNCAS RUGBY CLUB · EST. 1836" y "UNCAS RUGBY APP · V1.0" en `app/app/(auth)/*.tsx` (login, registro, registro-tutor, registrar-mail, reset-password, forgot-password, terminos, acceso-restringido), `app/components/shared/Header.tsx:59-60`, `app/app/(socio)/carnet.tsx:122`, `app/app/(tutor)/sobre.tsx:147`, `app/components/shared/SobreScreen.tsx:274`, `app/hooks/useLogin.ts:150`. En web: metadata en `web/app/layout.tsx:18-19`, `web/app/(*)/layout.tsx` (5 layouts), `web/app/{login,reset-password,privacidad,soporte,eliminar-cuenta,tenis}/…`. Asuntos y cuerpos de mail con "UNCAS" en `supabase/functions/{admin-usuarios,importar-socios,recordatorio-debito,registro-tutor,tenis-invitados,tenis-gestion,tenis-cron}`. Acción: parametrizar por club.

### ⚠️ Secretos encontrados

- `.claude/context/stack.md:30`: JWT `EXPO_PUBLIC_SUPABASE_ANON_KEY=eyJhbGc…***` del proyecto cloud de Uncas. El claim `role` decodificado es `anon` (no es service_role).
- `.claude/context/stack.md:34`: `NEXT_PUBLIC_SUPABASE_ANON_KEY=sb_publishable_nrd…***` del proyecto cloud de Uncas.
- `.claude/context/stack.md:42, 46`: claves anon y publishable del stack local (`eyJhbG…***`, `sb_publishable_ACJ…***`), que son los valores por defecto de `supabase start`.
- Severidad: baja. Son claves públicas por diseño, pero apuntan a la base de producción de Uncas. Acción: **borrar** de los docs de El Vestuario.
- No se encontraron `service_role`, `re_…` (Resend), `APP_USR-`/`TEST-` (Mercado Pago), `AKIA…` (AWS), `sbp_…`, claves privadas PEM ni tokens de GitHub. Los `ExponentPushToken[` que aparecen son literales de validación de formato en el código, no tokens reales.
- En `app/eas.json` no hay secretos en sí, pero sí ids de la cuenta Apple de Uncas (key id, issuer, team y app id). Se cambian según §1.1.

### PII de terceros detectada (no son secretos)

- `.claude/context/historial.md:337`: 4 direcciones de mail personales de personas reales, no enmascaradas en el archivo. Acción: **borrar**.
- `CLAUDE.md:39, 143`, `.claude/context/stack.md:18`, `.claude/context/historial.md:539, 588, 603-604`: mail personal del dev y mail de la org NoisyDev. Acción: borrar o cambiar según la política del proyecto nuevo.
- WhatsApp del club en `web/app/privacidad/page.tsx:125`, `web/app/soporte/page.tsx:46` y `app/app/(socio)/cuotas.tsx:24`. Acción: parametrizar por club.

---


## 2. Datos del club escritos en el código

### 2.1 Datos de pago (alias, CBU, banco)

No se encontraron CBU, CVU, CUIT ni números de cuenta. Solo hay alias.

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| app/app/(socio)/cuotas.tsx | 20, 170, 212 | `ALIAS_CLUB = 'cuenta.uncas.rugby'`: alias de la cuota social, se copia al portapapeles y se muestra | parametrizar por club. Es dato de cobro de cada club | `pagos.aliasCuota` |
| app/lib/tenis.ts | 83 | `alias_pago: 'uncas.tenis.macro'` (default de la config de tenis) | parametrizar por club. Ya existe `tenis_config.alias_pago` en la base: el default debería quedar vacío | no; vive en la base (`tenis_config`) |
| web/lib/tenis.ts | 35 | mismo default `uncas.tenis.macro` | parametrizar por club (mismo motivo) | no; base |
| supabase/functions/_shared/tenisReglas.ts | 48 | mismo default | parametrizar por club | no; base |
| supabase/functions/_shared/tenisReglas.check.ts | 94 | test que fija el default | cambiar junto con el default | — |
| supabase/migrations/20261112000000_reservas_tenis.sql | 82 | `default 'uncas.tenis.macro'` de la columna `alias_pago` | cambiar en una migración nueva (no editar la histórica): default `null` o `''` | — |
| web/app/tenis/_components/Confirmar.tsx | 104 | usa `CONFIG_DEFAULT.alias_pago` como fallback | dejar. Se corrige cambiando el default | — |

### 2.2 WhatsApp, mails y teléfonos del club

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| app/app/(socio)/cuotas.tsx | 24, 49, 58 | `WHATSAPP_SECRETARIA = '5492494522888'` para mandar comprobantes | parametrizar por club | `contacto.whatsappSecretaria` |
| web/app/soporte/page.tsx | 46 | `https://wa.me/5492494522888` | parametrizar por club | `contacto.whatsappSecretaria` |
| web/app/privacidad/page.tsx | 125 | `wa.me/5492494522888` y el número formateado `+54 9 249 452-2888` | parametrizar por club (el texto legal pasa a ser plantilla) | `contacto.whatsappSecretaria`, `contacto.whatsappLegible` |
| web/app/soporte/page.tsx | 40–41 | mail `uncasrclub@gmail.com` | parametrizar por club | `contacto.email` |
| web/app/privacidad/page.tsx | 121 | mismo mail | parametrizar por club | `contacto.email` |
| web/app/eliminar-cuenta/page.tsx | 36–37 | mismo mail | parametrizar por club | `contacto.email` |
| app/lib/beneficios.ts | 111–127 | `urlWhatsapp()` arma `wa.me/549…`: supone celulares argentinos | dejar. Es lógica genérica; documentar que asume Argentina (`pais` podría pasar a config más adelante) | opcional `pais` |
| app/lib/beneficios.check.ts | 172–196 | números de ejemplo en tests | dejar. Son ficticios | — |

### 2.3 Dominios, deep links e identificadores de la app

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| app/app.config.js | 5–7 | `name 'Uncas Rugby App'`, `slug 'uncas-rugby-app'`, `scheme 'uncasrugby'` | cambiar a la marca El Vestuario (una sola app multi-club, no un build por club) | no; marca de producto |
| app/app.config.js | 23, 41 | `bundleIdentifier` / `package` `com.uncas.rugbyapp(.dev)` | cambiar (nuevo bundle ID del SaaS) | no |
| app/app.config.js | 75, 82, 103 | textos de permisos "Uncas usa la cámara / galería / Face ID" | cambiar a "El Vestuario usa…" | no |
| app/components/shared/SobreScreen.tsx | 24 | `URL_ELIMINAR_CUENTA = 'https://uncasapp.com/eliminar-cuenta'` | cambiar al dominio del SaaS | `urls.base` (del producto) |
| app/hooks/useSobre.ts | 132 | `redirectTo: 'https://uncasapp.com/reset-password'` | cambiar | `urls.base` |
| app/lib/rolMovil.ts | 19 | "Entrá desde uncasapp.com." | cambiar | `urls.base` |
| supabase/functions/_shared/recupero-password.ts | 23, 26 | `REDIRECT_RECUPERO = 'https://uncasapp.com/reset-password'` | cambiar; mover a variable de entorno (`APP_BASE_URL`) | env de la función |
| supabase/functions/_shared/tenisReglas.ts | 319 | `URL_CONFIRMAR = 'https://uncasapp.com/tenis/confirmar'` | cambiar; env + slug del club en la ruta | env |
| supabase/functions/tenis-invitados/index.ts | 3, 36, 93, 96–97, 105 | CORS fijo a `uncasapp.com` / `www.uncasapp.com` | cambiar; lista de orígenes por env | env |
| supabase/functions/tenis-cron/index.ts | 227 | texto de mail con `uncasapp.com/tenis/reservar` | cambiar | env |
| supabase/functions/tenis-gestion/index.ts | 279 | ídem | cambiar | env |
| supabase/functions/socios-pagos/index.ts | 185–187 | back_urls de Mercado Pago `uncasrugby://pago-…` | cambiar al nuevo scheme | no; scheme del producto |
| app/lib/linkAuth.check.ts | 18–94 (16 líneas) | tests con `uncasrugby://` | cambiar junto con el scheme | — |
| supabase/functions/_shared/recupero-password.check.ts | 43–104 (6 líneas) | tests con `@uncas.local` y la URL | cambiar junto con el código | — |
| supabase/functions/_shared/tenisReglas.check.ts | 273, 589–590 | tests con URL y dominio sintético | cambiar | — |

### 2.4 Dominio de mail sintético `@uncas.local`

Es lógica, no texto: el importador asigna `socio-{numero}@uncas.local` a quien no tiene mail y varias funciones lo detectan para no mandarle nada. En multi-club debe ser un único dominio del producto (p. ej. `@sinmail.elvestuario.local`) en **una sola constante compartida**, más una migración de datos.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| supabase/functions/_shared/tutores.ts | 11–17 | `esMailSintetico` y `mailSintetico()` | cambiar; dejar como única fuente |
| supabase/functions/_shared/recupero-password.ts | 5, 11 | `DOMINIO_SINTETICO = '@uncas.local'` (duplica lo anterior) | cambiar; importar de `tutores.ts` |
| supabase/functions/_shared/parse-padron-socios.ts | 142, 174 | genera el mail sintético | cambiar |
| supabase/functions/_shared/tenisReglas.ts | 1031–1036 | `mailDestino` lo descarta | cambiar |
| supabase/functions/importar-socios/index.ts | 434–435, 619 | genera / descarta | cambiar |
| supabase/functions/recordatorio-debito/index.ts | 137 | descarta | cambiar |
| supabase/functions/actualizar-mi-mail/index.ts | 3, 43 | rechaza ese dominio | cambiar |
| supabase/functions/login-dni/index.ts | 4, 21 | comentarios | cambiar |
| supabase/functions/registro-tutor/index.ts | 15 | comentario | cambiar |
| app/hooks/useMailSintetico.ts | 7, 44 | detecta `@uncas.local` en el cliente | cambiar; compartir la constante |
| scripts/mail-directorio-familiar.mjs | 103, 153 | ídem | cambiar o borrar (script de una sola vez) |
| scripts/aplicar-mails-recuperables.mjs | 3, 63 | ídem | borrar (script de migración puntual de Uncas) |
| scripts/resetear-password-a-dni.mjs | 6 | comentario | borrar o cambiar |
| supabase/migrations/20260828000000_login_por_dni.sql | 4 | comentario | dejar (histórico) |
| supabase/seed.sql | 23–55 (15 líneas) | usuarios de prueba `*@uncas.club` | cambiar a un dominio de ejemplo |
| web/app/login/page.tsx | 100 | placeholder `nombre@uncas.club` | cambiar a `nombre@club.com` |

### 2.5 Textos "Uncas", "UNCAS", "Uncas Rugby", "Ingresá a Uncas Rugby", "La Bitácora"

**Conteo de líneas con `uncas` (sin distinguir mayúsculas), excluyendo Markdown:**

| Carpeta | Líneas | Archivos |
|---|---|---|
| app/ | 57 | 20 |
| web/ | 39 (+2 con el logotipo partido `UN`/`CAS`) | 14 (+1) |
| supabase/functions | 65 | 19 |
| supabase/migrations | 3 | 3 |
| supabase/seed.sql y supabase/tests | 15 + 2 | 2 |
| scripts/ | 12 (+2 en package-lock.json) | 5 (+1) |
| lib/ | 0 | 0 |
| Markdown (solo conteo, no se lista) | 80 | 21 |

"La Bitácora": **0 coincidencias** en código y en Markdown. "EST. 1836" aparece en 10 pantallas (año de fundación del club: dato del club).

**Archivos de código (no incluye los ya listados en 2.3 y 2.4):**

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| app/app/(auth)/login.tsx | 64, 68, 192 | "UNCAS RUGBY CLUB · EST. 1836", "Uncas Rugby App", pie "UNCAS RUGBY APP · V1.0" | parametrizar por club (nombre del club y año) + cambiar (nombre de app a El Vestuario; versión desde `expo-constants`) | `nombre`, `nombreCorto`, `fundacion` |
| app/app/(auth)/forgot-password.tsx | 50, 53, 150 | mismo bloque de encabezado y pie | ídem; conviene extraer un componente `AuthHeader` | ídem |
| app/app/(auth)/reset-password.tsx | 48, 49, 145 | ídem | ídem | ídem |
| app/app/(auth)/registro.tsx | 115, 116, 217 | ídem | ídem | ídem |
| app/app/(auth)/registrar-mail.tsx | 45, 105 | ídem | ídem | ídem |
| app/app/(auth)/registro-tutor.tsx | 141, 393 | ídem | ídem | ídem |
| app/app/(auth)/terminos.tsx | 61, 122 | ídem | ídem | ídem |
| app/app/(auth)/acceso-restringido.tsx | 35, 60 | ídem | ídem | ídem |
| app/components/shared/Header.tsx | 59–60 | "UNCAS RUGBY CLUB" / "Uncas Rugby App" junto al logo | parametrizar por club | `nombre` |
| app/app/(socio)/carnet.tsx | 122 | "UNCAS RUGBY CLUB" en el carnet físico | parametrizar por club | `nombre` |
| app/components/shared/SobreScreen.tsx | 274 | pie "UNCAS RUGBY APP · V1.0" | cambiar (marca de producto + versión real) | no |
| app/app/(tutor)/sobre.tsx | 147 | ídem | cambiar | no |
| app/hooks/useLogin.ts | 150 | `promptMessage: 'Ingresá a Uncas Rugby'` (biometría) | cambiar a "Ingresá a El Vestuario" o parametrizar con el nombre del club | `nombreCorto` |
| app/lib/tenis.ts | 83 | ver 2.1 | — | — |
| web/app/layout.tsx | 18–19 | metadata "Uncas Rugby — Panel" | parametrizar por club / cambiar | `nombre` |
| web/app/(secretaria)/layout.tsx | 6–7 | plantilla de título "… · Uncas Rugby" | parametrizar por club | `nombre` |
| web/app/(subcomision)/layout.tsx | 6–7 | ídem | ídem | ídem |
| web/app/(buffet)/layout.tsx | 6–7 | ídem | ídem | ídem |
| web/app/(beneficios)/layout.tsx | 6–7 | ídem | ídem | ídem |
| web/app/(porteria)/layout.tsx | 6–7 | ídem | ídem | ídem |
| web/app/tenis/layout.tsx | 6, 7, 18 | título, descripción y pie "Club Uncas · Canchas de tenis" | parametrizar por club | `nombre` |
| web/app/login/page.tsx | 76, 79, 100 | encabezado, título y placeholder | parametrizar por club / cambiar | `nombre`, `fundacion` |
| web/app/reset-password/page.tsx | 141, 144 | ídem | ídem | ídem |
| web/app/soporte/page.tsx | 4, 5, 29 | metadata y subtítulo | parametrizar por club | `nombre` |
| web/app/privacidad/page.tsx | 4, 5, 36, 41, 116 | texto legal con el responsable del tratamiento | parametrizar por club. El responsable legal cambia por club y el SaaS pasa a ser encargado: requiere revisión legal | `nombre`, `razonSocial` |
| web/app/eliminar-cuenta/page.tsx | 4, 5, 30 | metadata y subtítulo | parametrizar por club | `nombre` |
| web/components/PanelSidebar.tsx | 61, 91 | logotipo de texto `UN` + `CAS` en dos colores (no aparece buscando "uncas") | cambiar por logotipo del producto o nombre del club | `nombreCorto` |
| web/lib/tenis.ts | 398 | mensaje "reservá desde la app de UNCAS" | parametrizar por club | `nombreCorto` |
| web/lib/beneficios.check.ts | 60 | dato de prueba "Café Uncas" | cambiar (ficticio genérico) | — |
| supabase/functions/_shared/email.ts | 7, 53, 59 | encabezado y pie de todos los mails "UNCAS RUGBY CLUB", "UNCAS Rugby Club · Gestión Operativa" | parametrizar por club (se recibe el club en la llamada) | `nombre` |
| supabase/functions/admin-usuarios/index.ts | 248, 257, 264 | mail de bienvenida "buscá UNCAS Rugby en la tienda" | cambiar (la tienda tendrá El Vestuario) + nombre del club | `nombre` |
| supabase/functions/registro-tutor/index.ts | 198, 201 | asunto y cuerpo del código de verificación | parametrizar por club | `nombre` |
| supabase/functions/recordatorio-debito/index.ts | 144 | asunto | parametrizar por club | `nombre` |
| supabase/functions/importar-socios/index.ts | 629, 633 | mail de baja | parametrizar por club | `nombre` |
| supabase/functions/tenis-invitados/index.ts | 368 | asunto "— UNCAS" | parametrizar por club | `nombreCorto` |
| supabase/functions/tenis-cron/index.ts | 225, 267 | asuntos | parametrizar por club | `nombreCorto` |
| supabase/functions/tenis-gestion/index.ts | 183, 188, 202, 276, 371 | asuntos "— UNCAS" / "Tenis UNCAS" | parametrizar por club | `nombreCorto` |
| supabase/functions/_shared/tenisReglas.ts | 1025 | cuerpo de mail "en la app de UNCAS" | parametrizar por club | `nombreCorto` |
| supabase/functions/_shared/parse-padron-servicios.ts | 8 | comentario: encabezado del xls "CLUB UNCAS" | dejar el comentario genérico; revisar que el parser no exija ese texto | — |
| supabase/functions/_shared/parse-padron-servicios.check.ts | 37 | fixture con "CLUB UNCAS" | cambiar (ficticio) | — |
| supabase/functions/_shared/parse-padron-socios.ts | 142, 174 | ver 2.4 | — | — |
| supabase/migrations/20260821000000_gimnasio_variantes_padron_servicios.sql | 3 | comentario con nombre de archivo `padronserviciossocios_uncas.xls` | dejar (histórico) | — |
| supabase/migrations/20261112000000_reservas_tenis.sql | 82 | ver 2.1 | — | — |
| supabase/tests/reservas_tenis.sql | 2 líneas | datos de prueba | cambiar | — |
| scripts/mail-directorio-familiar.mjs | 52, 56, 137, 161 | mail puntual con marca Uncas | borrar (script de una sola vez para Uncas) | — |
| scripts/backup-supabase.mjs | 11, 36 | carpeta `~/backups-uncas` | cambiar (nombre por proyecto/club) | — |
| scripts/package.json | 2 | `"name": "uncas-scripts"` | cambiar | — |

### 2.6 Deportes fijos `rugby` / `hockey` / `tenis` usados como lógica

Hoy los tres deportes son un enum de hecho repetido en base, funciones, app y web. Para multi-club: tabla `deportes` (o `club_deportes`) por club y FK en lugar de `CHECK`.

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| supabase/migrations/20260616000000_multrol_y_calendario.sql | 54–55 | `divisiones.deporte` `CHECK (deporte IN ('rugby','hockey','tenis'))` default `'rugby'` | parametrizar por club (migración nueva: tabla de deportes + FK) | `deportes[]` (o tabla) |
| supabase/migrations/20260914000000_subcomision_deporte.sql | 26–27, 44, 119–135 | `profiles.deporte` con el mismo CHECK; `tiene_acceso_deporte()` en RLS | parametrizar por club | tabla |
| supabase/migrations/20261014000000_division_automatica_por_servicio.sql | 66–78 | mapea el servicio llamado 'Rugby'/'Hockey' a deporte por nombre | parametrizar por club (servicio → deporte por FK, no por nombre) | tabla |
| supabase/migrations/20261024000000_agenda_exige_servicio.sql | 12 | 'Rugby'/'Rugby Inclusivo' habilitan rugby, etc. | parametrizar por club | tabla |
| supabase/migrations/20261025000000_agenda_becados.sql / 20261026000000_recordatorio_eventos.sql | 62–68 / 78–84 | `so.nombre ILIKE '%' \|\| deporte \|\| '%'` y `cs.nombre ILIKE 'becado%'` | parametrizar por club (ver 2.7) | tabla |
| supabase/migrations/2026111…–2026120… (tenis, 6 migraciones) | varias | módulo de reservas de tenis completo | parametrizar por club (módulo activable: `modulos.tenis`) | `modulos.tenis` |
| supabase/migrations/20260609000000_servicios_opcionales.sql, 20260714000000_…, 20260729000000_…, 20260805000001_… | varias | semillas de servicios 'Rugby', 'Hockey', 'Tenis', 'Carnet Tenis', '… Inclusivo' | dejar las históricas; no sembrar en el esquema multi-club | — |
| supabase/functions/admin-usuarios/index.ts | 16–24 | `type Deporte` y `DEPORTES_VALIDOS` | parametrizar por club | `deportes` |
| supabase/functions/_shared/parse-padron-servicios.ts | 43–58 | mapeo de conceptos NUVIX ('RUGBY INCLUSIVO', 'GYM BECADO'…) | parametrizar por club (el mapeo de padrón depende del sistema contable de cada club) | `importador.mapeoServicios` |
| supabase/functions/socios-qr/servicio-por-rol.ts | 6–36 | qué servicio habilita cada rol (incl. 'Cliente Gimnasio') | parametrizar por club | tabla |
| supabase/functions/tenis-gestion, tenis-invitados, tenis-cron, _shared/tenisReglas.ts (32 archivos de functions/migrations mencionan tenis) | — | módulo tenis | parametrizar por club (feature flag por club) | `modulos.tenis` |
| app/app/(socio)/noticias.tsx | 20–26, 82 | filtro de noticias fijo RUGBY/HOCKEY/TENIS | parametrizar por club (filtros desde `deportes`) | `deportes` |
| app/app/(socio)/calendario.tsx | 43–45, 74–76 | filtros y mapa deporte → ícono | parametrizar por club (ícono como atributo del deporte) | `deportes[].icono` |
| app/components/shared/UsuariosScreen.tsx | 47–51 | labels y orden de deportes | parametrizar por club | `deportes` |
| app/lib/noticiaSubcomision.ts | 17 | `DEPORTES_NOTICIA` | parametrizar por club | `deportes` |
| app/lib/agenda.ts | 60–200 | opción de reserva 'tenis' / 'gimnasio' | parametrizar por club (módulos activos) | `modulos` |
| app/hooks/useCalendario.ts, useCalendarioSocio.ts, useUsuarios.ts, components/shared/ReservarAgenda.tsx, components/socio/AgendaEventos.tsx, components/tenis/* (23 archivos), app/(porteria)/_layout.tsx, app/(porteria)/tenis.tsx, app/(subcomision)/_layout.tsx, app/(secretaria)/noticias.tsx, app/(coordinador)/calendario.tsx | varias | literales de deporte y pestañas de tenis | parametrizar por club | `deportes`, `modulos.tenis` |
| web/lib/noticiaSubcomision.ts | 18 | `DEPORTES_NOTICIA` (duplicado del de app) | parametrizar por club | `deportes` |
| web/app/(secretaria)/secretaria/noticias/page.tsx | 30, 302 | `DEPORTES` fijo | parametrizar por club | `deportes` |
| web/app/(subcomision)/divisiones/page.tsx | 9 líneas | alta/edición de divisiones por deporte | parametrizar por club | `deportes` |
| web/app/(subcomision)/usuarios/page.tsx | 7 líneas | asignar deporte a usuarios | parametrizar por club | `deportes` |
| web/lib/serviciosCatalogo.ts | 16–17 | servicios bloqueados por nombre ('Rugby Inclusivo', 'Hockey Inclusivo'…) | parametrizar por club (flag `sistema` en la fila, no lista de nombres) | — |
| web/app/tenis/* | — | página pública de reservas de tenis | parametrizar por club (ruta con slug del club) | `modulos.tenis` |

### 2.7 Nombres de categoría usados en lógica

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| supabase/migrations/20260804000002_fix_semaforo_exento_categoria.sql | 101 | semáforo: `IN ('Vitalicio','Becado Rugby','Becado Hockey','Becado Tenis') THEN 'exento'` | parametrizar por club: columna `categorias_socio.exenta boolean` y usarla en la función (migración nueva) | no; flag en la tabla |
| supabase/migrations/20261011000000_deuda_debito_antes_del_22.sql | 172 | misma lista (versión vigente de la función) | ídem; también el "día 22" del débito es regla del club | `cobranza.diaDebito` |
| supabase/migrations/20260804000000_importador_deuda_nuvix.sql / 20260804000001_… | 214 / 110 | versión anterior: exento = `monto_mensual = 0` | dejar (histórico, ya reemplazado) | — |
| supabase/migrations/20260714000000_precios_reales_categorias_servicios.sql | 14–24 | siembra 'Dependiente Grupo Familiar', 'Vitalicio', 'Becado …' con precios | dejar (histórico); en el SaaS las categorías las carga cada club | — |
| supabase/migrations/20260805000001_reconciliacion_servicios_socios.sql | 122–123 | precios por nombre ('Activo Mayor', 'Titular de Grupo') | dejar (histórico) | — |
| supabase/migrations/20261025000000_agenda_becados.sql | 43, 62–68 | 'Cliente Gimnasio' por nombre; becados por `ILIKE 'becado%'` + deporte en el nombre | parametrizar por club (FK categoría → deporte, flag `es_beca`) | flags en tabla |
| supabase/migrations/20261026000000_recordatorio_eventos.sql | 78–84, 120–125 | ídem | ídem | ídem |
| supabase/functions/_shared/parse-padron-socios.ts | 36–50 | mapa de categorías del padrón NUVIX → nombre en base ('DEPENDIENTES GRUPO' → 'Dependiente Grupo Familiar', 'VITALICIO', 'BECADO RUGBY/HOCKEY/TENNIS'…) | parametrizar por club (mapeo de importador configurable) | `importador.mapeoCategorias` |
| supabase/functions/aviso-inactividad-gimnasio/index.ts | 22, 47–48 | `SERVICIOS_GRATIS`, `CATEGORIA_EXCLUIDA = 'Cliente Gimnasio'` | parametrizar por club (flags) | flags en tabla |
| supabase/functions/gimnasio-turnos/index.ts | 166–172 | `categoriaNombre === 'Cliente Gimnasio'` | parametrizar por club | flag en tabla |
| supabase/functions/socios-qr/index.ts / servicio-por-rol.ts | 293–299 / 15, 36 | gimnasio por nombre de servicio y categoría 'Cliente Gimnasio' | parametrizar por club | flag en tabla |
| supabase/functions/importar-socios/index.ts | 290 | concepto 'CLIENTE GYM' | parametrizar por club (mapeo) | `importador` |
| app/constants/roles.ts | 38 | label del rol `cliente_gimnasio` | dejar (es label de rol, no de categoría) | — |
| scripts/reconciliar-servicios-socios.mjs, comparar-padron-servicios.mjs | 90, 273–277 / 45–50 | reconciliación puntual de Uncas con categorías y servicios por nombre | borrar (scripts de una sola vez de Uncas) | — |

En app y web no hay lógica de exentos por nombre: la UI solo lee `socios.semaforo` (`web/app/(secretaria)/secretaria/deudas/page.tsx` 33–45, filtro `'exento'`). Dejar.

### 2.8 Fichaje UAR y categoría de división por nombre

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| supabase/migrations/20260729000000_carga_masiva_prep.sql | 7, 20 | columna `jugadores.fichado_temporada_actual` (según padrón UAR) | dejar la columna, renombrar conceptualmente a "fichaje federativo"; la federación (UAR, AAHockey…) pasa a ser dato del club/deporte | `deportes[].federacion` |
| supabase/migrations/20261013000001_pase_temporada_y_mover_jugador.sql | 71–82 | arrastra/resetea el fichaje al pasar de temporada | dejar | — |
| supabase/migrations/20261014000000_division_automatica_por_servicio.sql | 3–104, 327 | asignación automática de división por servicio 'Rugby'/'Hockey' + edad + rama; "Mayores" / "Intermedia y Primera Damas" en comentarios | parametrizar por club (ya usa `edad_min/edad_max` y `recibe_adultos`; falta quitar el mapeo por nombre de servicio) | tabla |
| supabase/migrations/20260506000000_init_schema.sql | 37 | `divisiones.categoria CHECK in ('infantil','juvenil','superior','femenino','mixed')` | dejar o ampliar; es genérico, aunque mezcla edad y rama | — |
| supabase/migrations/20260512000001_protocolos_seed.sql | 25 | protocolo de conmoción "según UAR" | parametrizar por club/deporte (semilla por deporte) | — |
| scripts/import-socios-masivo.mjs | 1, 18, 75–95, 139–178, 331 | mapeo por nombre de división (`/Femenino/`, `/Inclusivo/`, `/^Mayores/`, `/^M(\d+)/` → infantil ≤12, juvenil ≤18, superior) y `ult_fichaje_uar` → `fichado_temporada_actual` | borrar (import inicial de Uncas); si se reutiliza, mover al importador con mapeo configurable | — |
| app/app/(entrenador)/lesiones.tsx | 259 | pestaña "PROTOCOLOS UAR" | parametrizar por club (texto según federación del deporte) | `deportes[].federacion` |
| web/lib/validacionDivision.check.ts | 15–32 | fixture 'Mayores' | dejar (test) | — |

Nota: `app/lib/fichajes.ts` y `app/hooks/useFichajes.ts` son "fichajes" del manager (otro concepto); no leen `fichado_temporada_actual`.

### 2.9 Badge "J" del carnet físico (borrar)

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| app/constants/carnetBadge.ts | 1–8 | `SOCIOS_BADGE_J`: `Set` con 18 números de socio escritos en el código (guiño interno, "sin efecto funcional"). No hay columna ni flag en la base: el dato es esta lista | borrar el archivo completo (además expone números de socio reales) |
| app/app/(socio)/carnet.tsx | 18 | `import { SOCIOS_BADGE_J } from '@/constants/carnetBadge'` | borrar |
| app/app/(socio)/carnet.tsx | 175–183 | render condicional `SOCIOS_BADGE_J.has(data.numero_socio)` → `<View style={tm.badgeJ}><Text>J</Text>` en la esquina inferior derecha del carnet | borrar (incluido el comentario de 175–177) |
| app/app/(socio)/carnet.tsx | 619–628 | estilos `badgeJ` y `badgeJText` | borrar |

No aparece en web ni en supabase.

### 2.10 Uso del logo del club

| Archivo | Línea | Qué es | Acción propuesta | CLUB_CONFIG |
|---|---|---|---|---|
| app/app/(socio)/carnet.tsx | 7, 168, 615–618 | `LOGO = require('@/assets/images/logo.png')` como marca de agua (28×28, opacidad 0.35) en el carnet | parametrizar por club (logo remoto del club desde Storage, cacheado; con fallback) | `logoUrl` |
| app/app/(auth)/login.tsx | 54–57, 214–218 | logo en el login | cambiar por logo del producto (antes de login no se sabe el club) | no |
| app/components/shared/Header.tsx | 54–55, 80 | logo en el header | parametrizar por club | `logoUrl` |
| app/app.config.js | 10, 14, 16, 34, 95–96 | `icon`, `splash.image`, ícono de Android y de notificaciones = `logo.png`; splash `#15110A`; color de notificación `#F5B41C` | cambiar (assets del producto; el splash no puede ser por club) | no |
| app/app.config.js | 26, 36, 48 | `icon-ios-1024.png`, `adaptive-icon.png`, `favicon.png` | cambiar | no |
| web/components/PanelSidebar.tsx | 61, 91 | logotipo de texto UN/CAS (no hay imagen de logo en web) | cambiar | `nombreCorto` / `logoUrl` |
| web/app/icon.png, web/app/favicon.ico | — | ícono de la pestaña (convención de Next, sin referencia en código) | cambiar | no |

Propuesta de `CLUB_CONFIG` (mínimo): `nombre`, `nombreCorto`, `razonSocial`, `fundacion`, `logoUrl`, `contacto.{email, whatsappSecretaria, whatsappLegible}`, `pagos.aliasCuota`, `cobranza.diaDebito`, `deportes[] {clave, label, icono, federacion}`, `modulos.{tenis, gimnasio, beneficios, buffet}`, `importador.{mapeoCategorias, mapeoServicios}`. Las URLs, el scheme y el dominio sintético son del producto (env), no del club.

---

## 3. Marca

### 3.1 Imágenes

Medidas leídas del encabezado PNG/JPEG/ICO.

| Archivo | px (ancho×alto) | KB | Uso | Acción |
|---|---|---|---|---|
| app/assets/images/logo.png | 1617×2048 | 683 | ícono general y de Android, splash, ícono de notificaciones (app.config.js), login, Header, carnet | cambiar. Ya está en el límite de 2048 px de lado; el nuevo logo debería ser ≤1024 px y < 200 KB, y no usarse como splash a tamaño completo |
| app/assets/images/UNCAS.png | 644×815 | 159 | sin referencias en código | borrar |
| app/assets/images/UNCAS.svg | viewBox 4148×5255 | 66 | sin referencias en código; SVG con más de 70 clases de color (trazado de un escudo) | borrar. Si se reutilizara, ojo: rasterizado a escala nativa supera 2048 px |
| app/assets/adaptive-icon.png | 1024×1024 | 168 | `android.adaptiveIcon.foregroundImage` | cambiar |
| app/assets/images/icon-ios-1024.png | 1024×1024 | 341 | `ios.icon` (sin canal alfa) | cambiar |
| app/assets/images/icon-store-512.png | 512×512 | 97 | ficha de Play Store (referido en comentario) | cambiar |
| app/assets/images/feature-graphic-1024x500.jpg | 1024×500 | 94 | gráfico destacado de Play Store | cambiar |
| app/assets/icon.png | 1024×1024 | 22 | sin referencias (plantilla de Expo) | borrar |
| app/assets/splash-icon.png | 1024×1024 | 17 | sin referencias (plantilla de Expo; el splash usa logo.png) | borrar o reutilizar como splash del producto |
| app/assets/favicon.png | 48×48 | 1 | `web.favicon` de Expo | cambiar |
| app/assets/images/tablet-7in-{login,carnet,cuotas,noticias}.jpg (4) | 1440×2560 | 237–254 c/u | capturas de Play Store, tablet 7" | borrar (muestran la marca y probablemente datos del club); rehacer con El Vestuario |
| app/assets/images/tablet-10in-{login,carnet,cuotas,noticias}.jpg (4) | 2160×3840 | 405–430 c/u | capturas de Play Store, tablet 10" | borrar y rehacer. **Superan 2048 px** (3840 de alto); es correcto para la tienda, pero no deben estar en `assets/` si no se usan en la app (inflan el repo, no el bundle salvo que se requieran) |
| web/app/icon.png | 512×512 | 109 | ícono de pestaña (Next) | cambiar |
| web/app/favicon.ico | 16, 32, 48, 64 | 12 | favicon (Next) | cambiar |
| web/public/{file,globe,next,vercel,window}.svg | — | < 2 c/u | plantilla de create-next-app, sin uso | borrar |

No hay capturas de teléfono ni de iPad en el repo (solo tablet 7" y 10"). Ninguna imagen supera 1 MB. Única imagen > 2048 px de lado: las 4 capturas de tablet 10"; `logo.png` está justo en 2048. El logo de 17286×21895 mencionado no está en el repo (ya fue reemplazado).

### 3.2 Paleta

Ocurrencias (líneas) de la paleta de marca, en app, web, supabase y scripts:

| Color | Total líneas / archivos | Detalle por archivo |
|---|---|---|
| `#15110A` (papel/fondo) | 36 / 16 | app/constants/theme.ts 11, app/lib/tokens.check.ts 5, scripts/mail-directorio-familiar.mjs 5, app/app.config.js 2, supabase/functions/_shared/email.ts 2, y 1 en: web/app/globals.css, app/app/_layout.tsx, app/app/(porteria)/tenis.tsx, app/app/(porteria)/scanner.tsx, app/app/(subcomision)/salir.tsx, app/app/(entrenador)/salir.tsx, app/app/(coordinador)/salir.tsx, app/app/(manager)/salir.tsx, app/components/shared/StripeBackground.tsx, app/lib/contraste.check.ts, supabase/functions/tenis-invitados/index.ts |
| `#1C1710` (card) | 5 / 4 | app/lib/tokens.check.ts 2, web/app/globals.css 1, app/constants/theme.ts 1, app/lib/contraste.check.ts 1 |
| `#0B0905` (dark) | 1 / 1 | web/app/globals.css 1 |
| `#F5B41C` (oro) | 11 / 9 | app/lib/tokens.check.ts 3, y 1 en: app/constants/theme.ts, web/app/globals.css, app/app.config.js, app/app/(tutor)/sobre.tsx, app/app/(admin)/sistema.tsx, supabase/functions/_shared/email.ts, supabase/functions/tenis-invitados/index.ts, scripts/mail-directorio-familiar.mjs |
| `#F3EFE4` (tinta/texto) | 7 / 3 | app/lib/tokens.check.ts 4, app/constants/theme.ts 2, web/app/globals.css 1 |
| `#8E8574` (muted/gris) | 9 / 7 | app/app/(secretaria)/noticias.tsx 2, app/lib/tokens.check.ts 2, y 1 en: app/constants/theme.ts, web/app/globals.css, app/app/(admin)/sistema.tsx, supabase/functions/_shared/email.ts, scripts/mail-directorio-familiar.mjs |

Acción: cambiar los usos fuera de `theme.ts` / `globals.css` por tokens; los mails (`email.ts`, `tenis-invitados`) necesitan su propio set de tokens del producto.

**Otros hex escritos a mano fuera de los archivos de tema:**

- app (`app/app`, `components`, `hooks`, `lib`, sin `*.check.ts`): **158 ocurrencias en 48 archivos**, más 12 `rgba(`. Los que más tienen: components/shared/UsuariosScreen.tsx 13, app/(entrenador)/lesiones.tsx 11, components/shared/AsistenciaScreen.tsx 10, app/(subcomision)/protocolos.tsx 8; con 5: components/ui/DatePickerField.tsx, app/(manager)/diario.tsx, app/(manager)/cobranzas.tsx, app/(auth)/registro-tutor.tsx, app/(auth)/login.tsx, app/(admin)/comunicados.tsx. Además `theme.ts` tiene paletas fijas de tenis (`tenis`, `calorTenis`), que son del módulo y no de marca.
- web (`app`, `components`, `lib` .ts/.tsx): 42 ocurrencias de hex en 8 archivos (porteria/turnos, porteria/accesos, secretaria/socios-import + seccion-servicios, secretaria/deuda, secretaria/socios, secretaria/deudas, y lib/contraste.check.ts); 29 valores arbitrarios de Tailwind `[#…]`; `globals.css` usa además `#191309` para las rayas.

### 3.3 Tipografías

| Archivo | Línea | Qué es | Acción |
|---|---|---|---|
| app/package.json | 16–18 | `@expo-google-fonts/barlow`, `barlow-semi-condensed`, `jetbrains-mono` | dejar hasta definir Pizarra |
| app/app/_layout.tsx | 6–17, 39–47 | `useFonts` carga Barlow 400/600/700/900, Barlow Semi Condensed 400/600/700 y JetBrains Mono 400 | dejar; cuando Pizarra defina fuentes se cambia acá y en `theme.ts` |
| app/constants/theme.ts | 60–65 | `fonts = { titulo: Barlow_900Black, cuerpo: Barlow_400Regular, label: BarlowSemiCondensed_600SemiBold, mono: JetBrainsMono_400Regular }` | dejar como punto único. 968 referencias `fonts.*` en app y 0 `fontFamily` literales: está bien centralizado. Barlow 600/700 y Semi Condensed 400/700 se cargan pero no tienen alias en `fonts` |
| web/app/layout.tsx | 2–11 | `next/font/google`: `Barlow` y `Barlow_Semi_Condensed` en variables CSS | dejar |
| web/app/globals.css | 21–22 | `--font-playfair: var(--font-barlow-var)` y `--font-lora: var(--font-barlow-semi-var)`: nombres heredados de una tipografía anterior | cambiar a nombres semánticos (`--font-titulo`, `--font-cuerpo`); hoy hay 64 usos de `font-playfair` y 671 de `font-lora` en web |
| web | — | JetBrains Mono no se carga en web; hay 1 uso de `font-mono` (fuente del sistema) | dejar o alinear con Pizarra |

### 3.4 `StripeBackground` y rayas de fondo

| Archivo | Línea | Qué es | Acción |
|---|---|---|---|
| app/components/shared/StripeBackground.tsx | 1–24 | SVG con patrón de rayas a 45° (`#15110A` / `#191309`, 17 px) | borrar. No se importa en ningún lado (código muerto) |
| web/app/globals.css | 25–32 | `body` y `.bg-papel` con `repeating-linear-gradient(135deg, papel 0 17px, #191309 17px 34px)` | cambiar. Es un rasgo de la marca Uncas; Pizarra define el fondo. `#191309` no es token |

### 3.5 Dónde vive el tema y qué tan centralizado está

- **Móvil:** `app/constants/theme.ts` es la fuente única de valores (`colors`, `fonts`, paletas de tenis). `app/contexts/ThemeContext.tsx` deriva `THEME_COLORS` (+ `acento = oro`) y expone `useTheme()` con `isDark: true` fijo. `app/lib/tokens.check.ts` y `contraste.check.ts` validan valores y contrastes.
- **Uso:** de 133 archivos `.tsx` en `app/app` y `app/components`, 87 (≈65 %) importan `constants/theme` o `useTheme`; solo 5 usan `useTheme()` (el resto importa `colors` estáticamente, lo que impide cambiar el tema en ejecución). 48 archivos (≈36 %) tienen además hex escritos a mano.
- **NativeWind:** `nativewind` y `tailwindcss` están en `app/package.json`, hay `app/tailwind.config.js` (con `extend: {}`) y `app/global.css`, pero hay **0 usos de `className`** en la app. Acción: borrar las dependencias y los archivos de configuración, o decidir adoptarlo para Pizarra; hoy son peso muerto.
- **Web:** tokens en `web/app/globals.css` vía `@theme` de Tailwind v4 (`--color-papel`, `--color-tinta`, `--color-oro`, `--color-oro-hondo`, `--color-dark`, `--color-gris`, `--color-gris-claro`, `--color-rojo`, `--color-card`, `--color-rojo-texto`, `--color-texto-2`, `--color-borde-control`). No hay `tailwind.config` en web. Los nombres son de marca (papel, tinta, oro) y no semánticos; en app ya conviven nombres semánticos (`fondo`, `card`, `texto`, `muted`). Las dos paletas están duplicadas a mano y no coinciden del todo (web `texto-2 #9D998F` vs app `textoSecundario #B8AD96`; web `borde-control #7A7060` sin equivalente).
- **Modo claro/oscuro:** no hay. La app es solo oscura (`isDark: true` constante, sin `useColorScheme`); la web también. La infraestructura del contexto existe, pero los 82 archivos que importan `colors` directo tendrían que pasar a `useTheme()`.
- **Dónde enchufar Pizarra:** un paquete de tokens compartido (JSON → `theme.ts` + `@theme` CSS) con nombres semánticos; en app, `ThemeProvider` con valor variable y migración de `colors` estático a `useTheme()`; en web, reemplazar los nombres de marca de `@theme` por semánticos.

### 3.6 Tamaños de letra sueltos

`fontSize:` en app (todo literal, no hay escala tipográfica central):

| Carpeta | Ocurrencias |
|---|---|
| app/app | 745 (socio 134, subcomision 118, manager 95, auth 83, entrenador 80, coordinador 69, secretaria 57, porteria 54, admin 27, tutor 16, cliente-gimnasio 12) |
| app/components | 238 |
| app/constants | 1 |
| app/hooks, app/lib | 0 |
| **Total app** | **984** |
| web | 0 `fontSize` inline; 16 tamaños arbitrarios `text-[Npx]` (el resto usa la escala de Tailwind) |

Se recomienda una escala tipográfica central en Pizarra (`type.display`, `type.titulo`, `type.cuerpo`, `type.label`…) con familia, tamaño, interlineado y tracking juntos.

### 3.7 Sonidos

| Archivo | KB | Uso | Acción |
|---|---|---|---|
| app/assets/sounds/ok.wav | 25 | `app/app/(porteria)/scanner.tsx` 101 | dejar (propio, no es marca) |
| app/assets/sounds/alerta.wav | 30 | `app/app/(porteria)/scanner.tsx` 103 | dejar |
| app/assets/sounds/aviso.wav | 33 | `app/app/(porteria)/scanner.tsx` 102 (no estaba en la lista pedida) | dejar |

---

### Notas

- `app/constants/carnetBadge.ts` contiene 18 números de socio reales en el código; además de borrar el badge, conviene revisar que no queden en el historial de git que se publique.
- "La Bitácora" no existe en el repo (0 coincidencias). Puede haber sido renombrada antes de la copia.
- `rg -c` cuenta líneas; algunos archivos tienen dos coincidencias en la misma línea.
- El logotipo web `UN`+`CAS` partido en dos `<span>` no aparece buscando "uncas": hay que buscar también fragmentos.
- Los textos legales (`web/app/privacidad`, `app/app/(auth)/terminos.tsx`) mencionan al club como responsable del tratamiento; en el SaaS cambia el rol legal (responsable vs. encargado). Requiere revisión legal, no solo parametrizar.
- Varios scripts de `scripts/` (reconciliar, comparar padrón, import masivo, mails recuperables, directorio familiar) son migraciones puntuales de Uncas que leen datos reales; se proponen borrar.
- Las migraciones históricas no se editan: los cambios (CHECK de deportes, lista de exentos, default de alias) van en migraciones nuevas, o se aplana el esquema en una migración base nueva para el SaaS.
- No se pudo usar `System.Drawing` (la herramienta lo bloqueó); las medidas se leyeron con un script de Node de solo lectura sobre los encabezados de los archivos.

## 4. Integraciones propias de Uncas

### 4.1 NUVIX (sistema de gestión externo del club)

Recomendación general: **no borrar**. Convertir NUVIX en una **integración opcional por club** (por ejemplo `integraciones/nuvix`), activable desde la configuración del club, detrás de una interfaz de importación genérica (padrón, deuda, servicios). En El Vestuario, NUVIX sería uno de varios adaptadores de "fuente de verdad externa" del plan Gestión. Un club sin sistema externo usaría la carga manual o por CSV genérico.

**Cómo está acoplado al formato de Uncas:**
- Los parsers dependen del **layout exacto de exportes Crystal Reports de NUVIX**: bandas, filas `Cta. Cte.:`, `Total General:`, `Servicio:`, `Casos:`, y posiciones de columna 0-indexed.
- Tienen **mapas fijos de categorías y conceptos de Uncas**: `CATEGORIA_MAP` (Activo Unquitas, Becado Rugby, etc.) y `MAPEO_CONCEPTOS` (GYM MAYOR, RUGBY CUOTA DEPORTIVA, HOCKEY…).
- La reconciliación se hace contra los nombres exactos de las filas en `categorias_socio` y `servicios_opcionales` de producción.
- La regla `Vendedor='VISA'` se usa para deducir el débito automático.
- El encabezado esperado del archivo incluye literalmente "CLUB UNCAS".
- La clave de match es `cod_cliente` NUVIX = `socios.numero_socio`.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `supabase/functions/_shared/parse-deuda-nuvix.ts` | 1-14 | Parser del reporte NUVIX `RPT_Vencimientos.rpt` (cuentas corrientes, Crystal Reports con bandas). Alimenta el semáforo de morosidad. | **parametrizar por club**: mover a un adaptador NUVIX opcional. Es la lógica de reconciliación más valiosa (valida contra el Total General del archivo). |
| `supabase/functions/_shared/parse-padron-socios.ts` | 1-6, 34-44 | Parser del "Padrón Extendido" NUVIX (tabla plana) con `CATEGORIA_MAP` de categorías Uncas y `pagaConTarjeta` por `Vendedor='VISA'`. | **parametrizar por club**: el mapa de categorías y la regla de forma de pago deben salir de la configuración del club. |
| `supabase/functions/_shared/parse-padron-servicios.ts` | 1-28, 40-45 | Parser y diff del "Padrón de Servicios por Socio/Frecuencia" NUVIX. Tiene `MAPEO_CONCEPTOS` fijo y semántica de espejo con tope de bajas masivas. | **parametrizar por club**: el mapeo de conceptos pasa a ser tabla por club. La semántica de espejo y el umbral de bajas son reutilizables. |
| `supabase/functions/_shared/importar-deuda-decision.ts`, `bajas-import.ts`, `nombre-padron.ts` | — | Helpers puros del flujo de importación: fecha de corte, `forzar`, umbral de bajas masivas, nombre del padrón. | **dejar** (genéricos), junto al adaptador. |
| `supabase/functions/importar-deuda/index.ts` | 1-27, 171 | Edge Function de importación de deuda. Llama a la RPC `importar_deuda_nuvix` (171). Roles: secretaria y admin. | **parametrizar por club**: agregar `club_id` y selección de adaptador. |
| `supabase/functions/importar-socios/index.ts` | 1-26 | Importador mensual del padrón (preview/confirmar; altas/bajas/reingresos con `auth.admin`; genera el secreto TOTP en el alta). | **parametrizar por club**: el flujo preview/confirmar y las bajas masivas son reutilizables para el onboarding de cualquier club. |
| `supabase/functions/importar-servicios/index.ts` | 1-25 | Importador del padrón de servicios (espejo de `socio_servicios`). | **parametrizar por club**. |
| `supabase/migrations/20260804000000_importador_deuda_nuvix.sql` | 126, 237-238 | Crea `importar_deuda_nuvix(jsonb)` (SECURITY DEFINER, solo `service_role`) y las tablas de importaciones y `comprobantes_deuda`. | **parametrizar por club**: renombrar a `importar_deuda(p_club_id, payload)`. Tener en cuenta que la versión vigente de la función es la última redefinición. |
| `supabase/migrations/20260804000001_fix_semaforo_incluye_pendiente.sql` | 26 | Redefine `importar_deuda_nuvix`. | **dejar** como historial. Consolidar en el baseline multi-club. |
| `supabase/migrations/20260804000002_fix_semaforo_exento_categoria.sql` | 19 | Redefine `importar_deuda_nuvix`. | Ídem. |
| `supabase/migrations/20261011000000_deuda_debito_antes_del_22.sql` | 45 | **Versión vigente** de `importar_deuda_nuvix`: reclasifica deuda según el débito antes del día 22, regla de Uncas. | **parametrizar por club**: el día de corte (22) debe ser configurable. |
| `web/app/(secretaria)/secretaria/deuda/page.tsx` | 1 (389 líneas) | Panel de importación de deuda: historial de `importaciones_deuda` y subida del .xls. | **parametrizar por club**: mostrar solo si la integración está activa. |
| `web/app/(secretaria)/secretaria/deudas/page.tsx` | 1, 17 | Listado de morosos por semáforo. Usa el nombre del padrón NUVIX. | **dejar** (núcleo del plan Gestión). Solo cambiar los textos "NUVIX". |
| `web/app/(secretaria)/secretaria/socios-import/page.tsx` + `seccion-servicios.tsx` | 1 | UI de importación del padrón y de los servicios (preview/confirmar). | **parametrizar por club**. |
| `web/app/(secretaria)/secretaria/debito-automatico/page.tsx` | 1 (214 líneas) | ABM de fechas en las que Secretaría pide al banco el débito automático. Alimenta `fechas_debito_automatico` y la Edge Function `recordatorio-debito`. | **parametrizar por club** (plan Gestión). No depende de NUVIX salvo el flag `cobro_con_tarjeta`, que sale del padrón. |
| `supabase/functions/recordatorio-debito/index.ts` | 1-12 | Cron que avisa por push y mail el día anterior al débito. Destinatarios: socios con `cobro_con_tarjeta`. | **parametrizar por club**. |
| `supabase/functions/recordatorio-deuda/index.ts` | 1-12 | Cron del día 22 que envía el push de cuotas pendientes según el último import NUVIX. | **parametrizar por club** (día configurable). |
| `app/lib/secretariaNuvix.ts`, `app/lib/deudaSocio.ts`, `app/lib/comprobanteEnviado.ts`, `app/hooks/useCuotas.ts` | — | Lado app de la deuda importada (textos y lógica "según NUVIX"). | **cambiar** los textos a "sistema de gestión del club" y **parametrizar** el nombre del sistema. |

### 4.2 Scripts (`scripts/`)

Hay un patrón común: **todos los `.mjs` que hablan con la base tienen hardcodeada la URL del proyecto Supabase de Uncas** (como valor por defecto o fijo), y varios leen archivos de `data/import/`. Esa carpeta **no existe** en este repo.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `scripts/import-socios-masivo.mjs` | 1-14, 34, 36 | Carga inicial única del padrón Uncas (NUVIX + UAR) desde `data/import/socios_activos_maestra.xlsx`. Password inicial = DNI. | **borrar**: reemplazado por `importar-socios`. El onboarding de El Vestuario debe ir por la Edge Function. |
| `scripts/backfill-totp-secrets.mjs` | 1-5, 10 | Backfill único de `socios_secrets` después de la carga masiva. URL del proyecto fija. | **borrar**: `importar-socios` ya genera el secreto en el alta. |
| `scripts/combinar-deuda-nuvix.mjs` | 1-14 | Une N exportes `RPT_Vencimientos` en uno solo (porque `importar-deuda` acepta un solo archivo por corte). | **parametrizar por club** (mover a la integración NUVIX), o **borrar** si `importar-deuda` pasa a aceptar varios archivos. |
| `scripts/reconciliar-servicios-socios.mjs` | 1-14, 38, 95-97 | Reconciliación única de categorías, servicios y precios contra CSV de Uncas (openspec `actualizar-servicios-socios`, archivado). | **borrar**. |
| `scripts/comparar-padron-servicios.mjs` | 1-14, 28, 31 | Reconciliación manual `socio_servicios` vs padrón NUVIX. | **borrar**: reemplazado por `importar-servicios` y el panel. |
| `scripts/aplicar-mails-recuperables.mjs` | 1-6, 15, 28, 63 | Aplica mails recuperados de la UAR a socios con mail sintético `@uncas.local`. | **borrar** (único de Uncas). |
| `scripts/auditar-dni-vs-carga.mjs` | 1-11, 20, 41 | Auditoría única de DNI vs el CSV de la carga masiva. Su encabezado nombra un caso real (apellido y número de socio). | **borrar** (contiene PII en comentario). |
| `scripts/resetear-password-a-dni.mjs` | 1-14, 22, 26 | Resetea la contraseña al DNI. `POR_DEFECTO` (22) trae **6 números de socio reales hardcodeados**. | **borrar** (PII; operación puntual). |
| `scripts/mail-directorio-familiar.mjs` | 1-10, 15, 103, 153 | Envío único de mail a titulares de grupo familiar con los logins del grupo. | **borrar**. |
| `scripts/push-recordatorio-foto.mjs` | 1-14, 23 | Push único "subí una foto con la cara". | **borrar**. Si se quiere, rehacerlo como comunicado desde el panel. |
| `scripts/import-jugadores-hockey.mjs` | 1-14, 48, 56 | Import único de planteles de hockey desde el Excel de las entrenadoras. | **borrar**. Un importador de jugadores genérico sería una feature del plan Club completo. |
| `scripts/cronograma-post-temporada-2026.sql` | 1-14 | Carga única de eventos del plantel superior de Uncas. | **borrar**. |
| `scripts/backup-supabase.mjs` | 1-14, 36 | Backup manual con `supabase db dump`. Destino `~/backups-uncas/`. | **parametrizar por club/proyecto**: ruta y nombre configurables. Es útil como herramienta operativa. |
| `scripts/package.json` | 2 | `"name": "uncas-scripts"`, dependencias `supabase-js` y `xlsx`. | **cambiar** el nombre, o **borrar** junto con los scripts si solo queda `backup-supabase`. |
| `scripts/package-lock.json` | — | Lock de las dependencias anteriores. | Sigue la suerte de `package.json`. |
| `app/scripts/bump-version.mjs` | — | Utilidad de versionado de la app (fuera de `scripts/`). | **dejar**. |

---

## 5. Código muerto o legacy

### 5.1 Mercado Pago: débito con tarjeta y checkout

Estado real:
- **No existen** Edge Functions separadas `associate-card`, `remove-card`, `charge-card` ni `cobro-mensual`. Son **acciones** dentro de `supabase/functions/socios-pagos/index.ts`.
- **No se usa el SDK `@mercadopago`**: todo es `fetch` directo contra `https://api.mercadopago.com`.
- **Nadie en `app/` ni en `web/` invoca `socios-pagos`.** Los únicos rastros son comentarios en `useCuotas.ts:117` y en `web/app/(secretaria)/secretaria/socios/page.tsx:160`.
- El club descartó Mercado Pago: la cuota hoy se paga por transferencia y el comprobante va por WhatsApp.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `supabase/functions/socios-pagos/index.ts` | 39-45, 616-700 | Acción `cobro-mensual` (cron con `x-cron-secret`): cobra la tarjeta guardada y reintenta con backoff de 1, 2 y 3 días (`mp_card_retries`). | **borrar**. |
| `supabase/functions/socios-pagos/index.ts` | 73-80, 405-615 | `associate-card`, `remove-card`, `charge-card`. Para staff devuelven 410 (75-77), pero **el rol `socio` todavía puede llamar `associate-card`**, que recibe número de tarjeta completo + CVV en el body (416-431) y tokeniza del lado servidor. Eso es alcance PCI SAQ D. | **borrar ya**: es una superficie de riesgo activa aunque nadie la use. |
| `supabase/functions/socios-pagos/index.ts` | 68-70, 83-85 | `manual` y `declarar-comprobante` responden 410. | **borrar**. |
| `supabase/functions/socios-pagos/index.ts` | 92-201 | `checkout`: crea una preferencia Checkout Pro con `external_reference = cuota_id` y `notification_url` hacia el webhook. Tiene hardcodeados los deep links `uncasrugby://` (185-187) y el título "Cuota … Socio …". | **dejar como referencia reutilizable** para el nuevo flujo MP. **Parametrizar** el access token por club (hoy es un secreto global `MERCADOPAGO_ACCESS_TOKEN`), el scheme y las back_urls. |
| `supabase/functions/socios-pagos/index.ts` | 205-264 | Webhook: consulta `/v1/payments/{id}`, filtra `approved` y deduplica por `pagos_socios.mp_payment_id` (UNIQUE, ver `20260601000000_socios_schema.sql:159`). | **reutilizable con cambios**. Hoy **no valida la firma `x-signature`** de MP. El update de la cuota y el insert del pago corren en `Promise.all` sin transacción. La idempotencia depende solo del UNIQUE. Para El Vestuario: validar la firma, hacerlo con una RPC transaccional y resolver el `club_id` (por cuenta MP o por `external_reference`). |
| `supabase/functions/socios-pagos/index.ts` | 266-310 | `resolverCuota` y `calcularMontoSocio` (categoría + servicios, el importe del vínculo pisa el de catálogo). | **dejar** (lógica de monto reutilizable para Gestión). |
| `supabase/functions/socios-pagos/index.ts` | 376-403 | `notificarSecretaria` (push directo a Expo). | **dejar** o unificar con `_shared/expoPush.ts`. |
| `supabase/migrations/20260609000002_mp_card_fields.sql` | 7-12, 31, 36-41 | Columnas `mp_customer_id`, `mp_card_id`, `mp_card_last_four`, `mp_card_brand`, `mp_card_retries`, `mp_card_retry_at`; `forma_pago` agrega `'tarjeta'`; cron `cobro-mensual-socios` **comentado, nunca registrado** (con la URL del proyecto hardcodeada). | **borrar** las columnas en una migración nueva. `mp_customer_id` puede volver si el flujo nuevo usa customers. |
| `supabase/migrations/20260731000001_lock_cuotas_socios_self_update.sql` | 94-99 | El trigger anti self-update referencia todas las columnas `mp_card_*`. | **cambiar** en la misma migración que elimine las columnas; si no, el trigger se rompe. |
| `app/lib/database.types.ts` | — | Tipos con columnas `mp_*` (15 apariciones). | Regenerar después de la limpieza. |
| `README.md` | 21, 56, 185, 250, 361 | Describe Checkout Pro y el débito con tarjeta como vigentes. | **cambiar**. |

**Qué conviene reutilizar para el nuevo Mercado Pago:**
1. La creación de la preferencia con `external_reference` a una entidad propia (`cuota_id`).
2. El webhook que reconsulta el pago contra la API antes de confiar en el payload.
3. La deduplicación por `mp_payment_id` UNIQUE.
4. El cálculo de monto categoría + servicios.

**Qué no conviene reutilizar:**
- La tokenización de tarjeta del lado servidor.
- La tarjeta guardada y el cobro recurrente propio. Si se necesita recurrencia, usar Suscripciones o Preapproval de MP.
- El secreto global único. En multi-club cada club tiene su propio access token, en una tabla de credenciales cifrada o en Vault.

### 5.2 AWS Rekognition

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `supabase/functions/admin-socios/index.ts` | 9, 17 | `import { RekognitionClient, DetectFacesCommand } from 'npm:@aws-sdk/client-rekognition@3'`. | **borrar**. |
| `supabase/functions/admin-socios/index.ts` | 118-200 aprox. (157-189) | Acción `validate-photo`. **Sin** `AWS_ACCESS_KEY_ID` (157-166): auto-aprueba la foto (`foto_validada = true`, `pendiente → activo`). **Con** la key: baja la foto de `socios-fotos` y llama `DetectFaces`. Según `.claude/context/historial.md:171`, Rekognition se descartó el 2026-09-08. | **borrar** la rama AWS y **dejar** solo la validación manual. `validate-photo` se sigue invocando desde `app/hooks/useSobre.ts:198` y `app/hooks/useSociosSecretaria.ts:202`. |
| `web/app/privacidad/page.tsx` | 88 | La política de privacidad declara Rekognition (también para fotos de menores). | **cambiar** al reescribir la política. |
| `prd.md` | 373, 388, 413 | Rekognition como decisión tomada. | **cambiar**. |
| `README.md` | 244, 363, 379, 388; `.claude/context/estado-supabase.md` | 59, 70, 75 | Instrucciones de secrets AWS. | **cambiar**. |
| `supabase/config.toml` | 397 | Comentario de plantilla de la CLI (`AWS_ACCESS_KEY_ID` para S3). No pertenece a la app. | **dejar**. |

### 5.3 Flujo viejo de comprobantes dentro de la app

Estado real:
- **No existen** `aprobar-comprobante` ni `rechazar-comprobante`: se borraron el 2026-10-26 (`socios-pagos/index.ts:10-13`).
- **No existe** la página `web/app/(secretaria)/secretaria/comprobantes`.
- `declarar-comprobante` solo devuelve 410.
- El flujo vigente: el socio ve el alias, transfiere y manda el comprobante por WhatsApp a Secretaría, que lo carga en NUVIX. La app guarda localmente que el comprobante "fue enviado" (`app/lib/comprobanteEnviado.ts`).

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `supabase/migrations/20260624000001_cuotas_comprobante.sql` | 3-20 | `cuotas.estado` agrega `en_revision`; columna `cuotas.comprobante_path`. | **probablemente reutilizable** (plan Gestión: transferencia + comprobante). Rediseñarlo con aprobación y rechazo explícitos. |
| `supabase/migrations/20260601000002_socios_storage.sql` | 7, 12, 41-42, 132-158 | Bucket privado `comprobantes` (`{socio_id}/{pago_id}`) con policies de staff y propias. | **probablemente reutilizable**. Agregar el prefijo `club_id`. |
| `supabase/migrations/20260731000002_fix_comprobantes_bucket_socio.sql` | 16-33 | Habilita imágenes y las policies insert/update del propio socio. | Ídem. |
| `supabase/migrations/20260731000001_lock_cuotas_socios_self_update.sql` | 11, 52 | El trigger permite al socio solo la transición `pendiente → en_revision`. | **reutilizable**. |
| `supabase/migrations/20261010000000_tutor_menores.sql` | 198-204 | Policy de lectura del bucket `comprobantes` para el tutor. | **dejar**. |
| `app/lib/comprobantesStorage.ts` (usado por `app/hooks/useCuotas.ts:20`) | — | Acceso al storage de comprobantes desde la app. | **probablemente reutilizable**. |
| `app/app/(socio)/cuotas.tsx` | 20, 24, 47-58, 386, 523 | Alias bancario de Uncas hardcodeado (20), teléfono de WhatsApp de Secretaría hardcodeado (24), armado de `wa.me` y badge `EN REVISIÓN`. | **parametrizar por club**: alias/CBU, canal de contacto y modo de pago según plan. |
| `supabase/functions/tenis-gestion/index.ts` (`resolver-comprobante`), `supabase/migrations/20261112000000_reservas_tenis.sql` | 317-323, 1745 | **Flujo completo de transferencia + comprobante con aprobación y rechazo**, ya construido para invitados de tenis: bucket privado `tenis-comprobantes`, `tenis_comprobantes_pendientes()`, mail de resultado, vencimiento automático en `tenis-cron`. Lo complementa `app/components/tenis/ComprobantesPendientes.tsx`. | **dejar y extraer**: es la mejor base para el flujo "transferencia + comprobante" del plan Gestión. Mejor que resucitar `declarar-comprobante`. |

### 5.4 Módulos fuera del checklist original

| Módulo / archivo | Qué es | Mapeo a plan propuesto | Acción |
|---|---|---|---|
| Tenis: `supabase/functions/tenis-gestion`, `tenis-cron`, `tenis-invitados`; `web/app/tenis/{reservar,confirmar}`; `web/lib/tenis.ts`; `app/components/tenis/*` (24 archivos); `app/lib/tenis*.ts`; `app/hooks/useTenis*.ts`; migraciones `20261112000000_reservas_tenis.sql` y `20261128000000_tenis_paridad_ondepor.sql`; rol `canchero` | Reservas de canchas para socios e invitados no socios (página pública), sanciones, no-show, comprobantes, grilla del canchero. Flag `FEATURES.tenis = true`. `tenis-invitados` hardcodea el dominio público de Uncas. | Extra nuevo "Reservas de canchas" (no figura en los planes), o Club completo. | **parametrizar por club**. Es un módulo grande y casi genérico; apagarlo por defecto. |
| Gimnasio: `gimnasio-turnos`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos`, `aviso-inactividad-gimnasio`; `web/app/(porteria)/porteria/turnos`; `app/app/(cliente-gimnasio)/*`; `TurnosGimnasio.tsx`; rol `cliente_gimnasio` | Turnero con franjas, turnos fijos, faltas y bajas; aviso de inactividad a los 20 días. El turnero está apagado en la app (`FEATURES.turneroGimnasio = false`) y los crons están comentados. | Extra (Turnero / Control de acceso). | **parametrizar por club**, apagado por defecto. |
| Portería / lectores: `app/app/(porteria)/{scanner,promos,tenis}.tsx`, `web/app/(porteria)/porteria/accesos`, `supabase/functions/socios-qr` (`validate`, `validate-dni`), `_shared/accesos-offline.ts`, `_shared/estado-acceso.ts`; roles `porteria` (label "Gimnasio"), `pileta`, `buffet`, `canchero` | Escaneo de carnet QR TOTP, validación por DNI, registro de accesos e invitados. | Extra **Control de acceso** (rol Lector). Los roles pileta, buffet y canchero son variantes de lector propias de Uncas. | **parametrizar por club**: unificar en un rol `lector` con "punto de acceso" configurable. |
| `supabase/functions/socios-qr` (`get-secret`) | Carnet digital TOTP, incluido el de menores. | **Socio** (núcleo). | **dejar**. |
| Beneficios: `web/app/(beneficios)/beneficios`, `app/app/(socio)/beneficios.tsx`, `beneficio/[id].tsx`, `app/lib/beneficios.ts`, `web/lib/beneficios.ts`, rol `beneficios` (solo web, `app/constants/roles.ts:24`) | Catálogo de comercios con descuentos para socios. | **Personalización** o Socio+. | **parametrizar por club**. `app/lib/beneficios.check.ts` tiene 6 referencias al dominio de Uncas. |
| Buffet: `web/app/(buffet)/buffet/promos`, `app/app/(porteria)/promos.tsx`, `usePromosBuffet.ts`, rol `buffet` | Promociones del buffet publicadas a socios. | Extra / Personalización. | **parametrizar por club**. |
| `supabase/functions/registro-tutor` + rol `tutor` + `app/app/(tutor)/*` | Alta autogestionada del adulto responsable de un menor de 13 que no es socio. | **Socio** (menores). | **dejar**. Parametrizar la edad límite. |
| `supabase/functions/login-dni`, `_shared/login-identificador.ts`, `_shared/login-errores.ts` | Login por DNI, resuelto a email vía `profiles.dni`. | **Socio** (núcleo). | **dejar**. En multi-club el DNI no es único entre clubes: hay que resolver por club. |
| `supabase/functions/actualizar-mi-mail` | Cambio de mail sintético `socio-{n}@uncas.local` por el mail real. | Socio. | **parametrizar** el dominio sintético. |
| `supabase/functions/notifications`, `_shared/expoPush.ts`, `_shared/aviso-noticia.ts` | Push de lesión, fichaje, ausencias, manual, noticia y cancelación. | Núcleo (Socio + Club completo según tipo). | **dejar**. |
| `supabase/functions/admin-usuarios`, `admin-socios`, `_shared/permisos-usuarios.ts`; `app/app/(admin)/*` | ABM de usuarios y roles; activación y baja de socios; pantalla Sistema. | Núcleo / Secretaría (Gestión). | **dejar**. Agregar el ámbito club. |
| `supabase/functions/recordatorio-eventos`; roles entrenador, coordinador, manager, colaborador; `(manager)/{cobranzas,egresos,fichajes,eventos}` | Agenda deportiva, asistencia, partidos, crónica, cobranzas y egresos de eventos. | **Club completo** (cuerpo técnico). | **dejar**. |
| Lesiones / protocolos: `app/app/(entrenador)/lesiones.tsx`, `(subcomision)/protocolos.tsx`, `useLesiones.ts`, `useProtocolos.ts`; secreto `FEATURE_LESIONES` | Módulo oculto por decisión del club (datos de salud). | Club completo (opcional). | **dejar** detrás de un flag por club. Evaluar borrarlo por riesgo legal. |
| `web/lib/features.ts`, `app/constants/features.ts` | Feature flags **globales en código** (`lesiones`, `tenis`, y `turneroGimnasio` solo en la app). | Base del gating por plan. | **parametrizar por club**: reemplazar por flags en DB por club o plan (`club_features`). |
| Solicitud de baja in-app: `app/hooks/useSolicitudBaja.ts`, tabla `solicitudes_baja` (`20261020000000_solicitudes_baja.sql`), `web/components/secretaria/SolicitudesBaja.tsx` (montado en `web/app/(secretaria)/secretaria/socios/page.tsx:497`) | Flujo dormido. Según `SobreScreen.tsx:18-24`, el botón abre la página pública. | Socio (requisito de las tiendas). | **dejar** si se planea reactivarlo; si no, **borrar** el hook y el componente. |
| `lib/database.types.ts` (raíz, 999 líneas) | Copia vieja de los tipos. **Sin referencias**: el `tsconfig.json` raíz solo incluye `web/**`, la app usa `app/lib/database.types.ts` (2845 líneas, distinto) y `@/lib` de la app apunta a `app/lib`. | — | **borrar**. |
| `app/components/shared/StripeBackground.tsx` | 0 imports en `app/` y `web/`. `historial.md:208` lo marca como no montado. | — | **borrar**. |
| `web/lib/contraste.ts` | Solo lo usa su `.check.ts` (helper de verificación de contraste). | — | **dejar** (soporte de tests). |
| `odd/` (raíz) | 28 feature docs en `odd/tasks/` y 6 auditorías UX en `odd/auditorias/2026-10-26/`, todas de Uncas. | — | **borrar** o archivar fuera del repo. Mantener solo la carpeta vacía y la convención. |
| `skills-lock.json` | Lock de la skill `frontend-design` (anthropics/claude-code). | Herramientas. | **dejar**. |
| `.atl/skill-registry.md`, `.atl/.skill-registry.cache.json` | Registro de skills del harness. | Herramientas. | **dejar** y regenerar tras limpiar skills. |

---

## 6. Legales

Todo el texto legal es de Uncas y debe **reescribirse** para El Vestuario como plataforma: responsable SaaS + club como responsable o encargado del tratamiento, y textos por club.

| Archivo | Línea | Qué es | Acción propuesta |
|---|---|---|---|
| `web/app/privacidad/page.tsx` | 4-5, 9-10, 30, 36, 41, 116, 121, 124-125 | Política de privacidad en **BORRADOR**, con el nombre del club en metadata y cuerpo, **email institucional del club** (121) y **teléfono de WhatsApp del club** (125). Declara Rekognition (88) y la tarjeta en Mercado Pago (56). | **cambiar** (reescribir). Mover nombre y contacto a la configuración del club. |
| `web/app/eliminar-cuenta/page.tsx` | 4-5, 10, 30, 36-37, 45 | Página de baja de cuenta: nombre del club, **email del club**, menciona el padrón NUVIX. | **cambiar** (reescribir, por club). |
| `web/app/soporte/page.tsx` | 4-5, 29, 40-41, 45-46 | Soporte con **email y WhatsApp del club**. | **cambiar** (reescribir, por club o de la plataforma). |
| `app/app/(auth)/terminos.tsx` | 61, 66, 122 | Pantalla de aceptación de T&C con branding hardcodeado: nombre del club con su año de fundación (61) y "UNCAS RUGBY APP · V1.0" (122). El texto de los términos **no está en el código**: es un PDF versionado. | **cambiar** el branding a valores por club. |
| `app/hooks/useTerminos.ts`, `app/lib/terminos.ts` | 35, 60-64 | Lee la versión activa de `terminos_versiones` y guarda la aceptación offline en `terminos_aceptados:{userId}`. **No hay constante de versión en código.** | **dejar** el mecanismo. **Parametrizar por club** (`terminos_versiones.club_id`). |
| `supabase/migrations/20260805000000_terminos_condiciones.sql` | 19, 30-41, 62-65, 91-114 | Tablas `terminos_versiones` (una sola `activo`, índice único global en 41) y `terminos_aceptaciones`; bucket público `legales` con el PDF. | **parametrizar por club**: el índice único de versión activa pasa a ser por club. El PDF vigente de Uncas está en storage, no en el repo. |
| `app/components/shared/SobreScreen.tsx` | 24 | `URL_ELIMINAR_CUENTA` con el dominio público de Uncas. | **parametrizar por club**. |
| `app/app.config.js` | 6-7, 23, 41 | slug, scheme `uncasrugby` y bundle/package `com.uncas.*`. | **cambiar** (identidad de app de El Vestuario). Afecta deep links y las back_urls de MP. |

En `web/` no hay página de Términos y Condiciones.

---

## 7. Docs y specs

| Archivo | Líneas | Qué es | Acción propuesta |
|---|---|---|---|
| `CLAUDE.md` | 185 | Contexto del proyecto Uncas: roles, stack, historial de OTAs. **Contiene el ref del proyecto Supabase, el ID de la organización y el email de la cuenta** (39), además de IDs de grupos de update EAS y números de PR. | **cambiar**: reescribir para El Vestuario y quitar IDs y cuentas. |
| `.claude/context/stack.md` | 138 | Entorno, env vars, EAS. 5 referencias al ref del proyecto o al dominio. | **cambiar**. |
| `.claude/context/estado-expo.md` | 197 | Estado de pantallas y hooks. Menciona el alias bancario del club. | **cambiar**. |
| `.claude/context/estado-supabase.md` | 161 | Migraciones, funciones, secrets (AWS, MP). | **cambiar**. |
| `.claude/context/estado-web.md` | 87 | Estado del panel. | **cambiar**. |
| `.claude/context/reglas-negocio.md` | 47 | Reglas fijas y backlog de Uncas. | **cambiar** (separar reglas genéricas de las del club). |
| `.claude/context/historial.md` | 662 | Changelog sesión por sesión con decisiones del club. **Es el documento con más IDs y PII**: 14 referencias a ref, dominio o contacto, y casos con nombre o número de socio. | **borrar** del repo (archivar en privado). |
| `prd.md` | 423 | PRD de Uncas (incluye Rekognition y supuestos de volumen del club). | **cambiar** (nuevo PRD SaaS) o **borrar**. |
| `README.md` | 399 | README de Uncas. Describe MP, débito con tarjeta y Rekognition como vigentes. 3 referencias a ref o dominio. | **cambiar**. |
| `openspec/specs/` | — | **8 specs**: `auth`, `entrenamientos-partidos`, `fichajes`, `financiero`, `informes`, `lesiones`, `notificaciones`, `servicios-socios`; más `README.md` y `openspec/config.yaml`. `servicios-socios` está acoplado a NUVIX (12 menciones). | **cambiar**: revisar como base de specs de producto y quitar NUVIX de `servicios-socios`. |
| `openspec/changes/` (activos) | — | **2 cambios activos**: `importador-deuda-nuvix` (con specs `morosidad`) e `importador-mensual-socios`. En la práctica ya están implementados. | **parametrizar**: archivarlos o reubicarlos como documentación de la integración NUVIX. |
| `openspec/changes/archive/` | — | **2 cambios archivados**: `2026-06-17-socio-como-base-multrol-calendario-comunicaciones` y `2026-08-05-actualizar-servicios-socios`. | **borrar** (historial de Uncas) o dejarlos archivados. |
| `odd/` | 28 tasks + 6 auditorías | Feature docs y auditorías de Uncas. Varios contienen el dominio, el ref o números de socio (por ejemplo `odd/tasks/rol-beneficios.md`, `odd/tasks/web-reset-password.md`, `odd/tasks/reservas-tenis.md`). | **borrar** o archivar. |
| `.claude/skills/senior-expo`, `senior-supabase`, `senior-expo-supabase`, `arquitecto-general` | — | Skills técnicas genéricas. | **dejar**. Ojo: `senior-expo-supabase/SKILL.md:253,272` usa la ruta `lib/database.types.ts`, distinta de la real `app/lib/`. |
| `.claude/skills/openspec-apply-change`, `openspec-archive-change`, `openspec-explore`, `openspec-propose` | — | Skills de OpenSpec. | **dejar** si se sigue usando OpenSpec. |
| `.claude/commands/opsx/{apply,archive,explore,propose}.md` | 152/157/173/106 | Slash commands de OpenSpec. | **dejar**, con el mismo criterio. |
| `.claude/settings.json`, `.claude/settings.local.json`, `.claude/agents/` | — | **No existen**. | — |

**Docs con PII o IDs de Uncas:** `CLAUDE.md`, `.claude/context/historial.md`, `.claude/context/stack.md`, `.claude/context/estado-expo.md`, `.claude/context/estado-web.md`, `.claude/context/reglas-negocio.md`, `README.md`, `odd/tasks/*` (varios), `odd/auditorias/2026-10-26/*`, `openspec/changes/importador-deuda-nuvix/tasks.md`, `openspec/changes/archive/2026-08-05-actualizar-servicios-socios/tasks.md`. En código fuera de docs: los 10 `scripts/*.mjs` (URL del proyecto) y `scripts/resetear-password-a-dni.mjs:22` (números de socio).

---

### Notas

- `socios-pagos` tiene un **riesgo activo**: el rol `socio` todavía puede llamar `associate-card` con PAN + CVV en el body (`socios-pagos/index.ts:75-78, 416-431`). Conviene borrarlo antes de cualquier deploy de El Vestuario, aunque nadie lo invoque.
- El webhook de MP **no valida la firma**. Si se reutiliza, ese es el cambio mínimo indispensable.
- Ningún cron de `pg_cron` está registrado por migración: todos los `cron.schedule` están comentados (`20260609000002:36`, `20260826000000:40`, `20261003000002:26`, `20261007000000:574`, `20261011000001:65`, `20261026000000:223`, `20261112000000:2770`) y la mayoría trae la URL del proyecto de Uncas hardcodeada. No se puede saber desde el repo cuáles están activos en producción.
- Varias migraciones posteriores (`20260804000003`, `20260805000001`, `20260821000000`, `20260821000001`, `20261009000000`, `20261021000000`, `20261120000000`) mencionan NUVIX en columnas como `variante_nuvix` y `nuvix_cod_cliente`. Renombrarlas es una decisión de schema que corresponde a otro inventario.
- El flujo de comprobantes de tenis (`tenis-comprobantes` + `tenis_comprobante_resolver`) es hoy la implementación más completa de "transferencia + comprobante con revisión". Es candidata a generalizarse para el plan Gestión.
- La carpeta `data/import/` que leen varios scripts no está en el repo, lo cual es correcto porque contendría PII.
- Herramientas `rg`, `fd`, `eza` y `bat` no estaban instaladas en el shell. Se usaron la herramienta Grep integrada (ripgrep) y `node` para listar directorios.

## 8. Migraciones

Alcance: `supabase/migrations/` (116 archivos, 20260506000000 a 20261203000000), `supabase/seed.sql`, `supabase/tests/*.sql` (24 archivos) y `supabase/config.toml`. Inventario solo de lectura: no se ejecutó nada contra ninguna base.

Convenciones de la columna "Acción para baseline":
- **Incluir**: la migración solo define estructura (tablas, funciones, triggers, RLS, buckets) y entra tal cual en el baseline.
- **Incluir sin L.x**: entra en el baseline sin las líneas de datos indicadas.
- **Excluir**: es una corrección de datos de Uncas. No entra en el baseline ni en el seed.
- **Seed**: los datos son de referencia o de configuración y van al `seed.sql` del producto, reescritos de forma neutral.
- Un `pg_dump --schema-only` de una base con todas las migraciones aplicadas **no copia filas**. Por eso los buckets, las filas singleton de configuración y los catálogos se tienen que pasar al seed de forma explícita (ver Notas).

### 8.1 Tabla de migraciones

| # | Migración | Resumen (≤15 palabras) | Tipo | Acción para baseline |
|---|---|---|---|---|
| 1 | 20260506000000_init_schema | Schema inicial: 19 tablas de rugby, helpers `get_rol`/`tiene_acceso_division`, `uuid-ossp` | schema | Incluir |
| 2 | 20260506000001_add_platform_to_push_tokens | Columna `plataforma` (ios/android/web) en push_tokens | schema | Incluir |
| 3 | 20260506000002_rls_policies | Políticas RLS para las 18 tablas iniciales por rol y división | schema | Incluir |
| 4 | 20260506000003_add_admin_role | Rol `admin` en el CHECK de profiles y sus políticas propias | schema | Incluir |
| 5 | 20260507000000_eventos_insert_entrenador | Policy: el entrenador crea eventos de entrenamiento de su división | schema | Incluir |
| 6 | 20260507000001_add_equipos | Tabla equipos (subequipos de división) y `equipo_id` en mesas | schema | Incluir |
| 7 | 20260507000002_fix_mesas_uniqueness | UNIQUE (evento, equipo) en mesas_de_partido | schema | Incluir |
| 8 | 20260507000003_add_resultado_fields | `equipo_id` y `rival` en resultados, UNIQUE (evento, equipo) | schema | Incluir |
| 9 | 20260507000004_add_posicion_jugadores | `posicion` en jugadores y bucket privado `fichajes` | schema (+bucket) | Incluir (bucket también al seed) |
| 10 | 20260511000000_protocolos_bucket | Bucket `protocolos` y sus policies de storage | schema (+bucket) | Incluir (bucket también al seed) |
| 11 | 20260512000000_protocolos_schema | Tablas protocolos_lesion, pasos, alertas, etapas GRTP | schema | Incluir |
| 12 | 20260512000001_protocolos_seed | 4 protocolos de lesión y 6 etapas GRTP con UUIDs fijos | seed | Seed (contenido clínico genérico de rugby; revisar si aplica a todos los clubes) |
| 13 | 20260601000000_socios_schema | Módulo socios: categorías, socios, secrets TOTP, cuotas, pagos, noticias | schema | Incluir |
| 14 | 20260601000001_socios_rls | RLS del módulo socios (secretaria, subcomisión, admin, socio) | schema | Incluir |
| 15 | 20260601000002_socios_storage | Buckets socios-fotos, noticias-imagenes, comprobantes y sus policies | schema (+bucket) | Incluir (buckets también al seed) |
| 16 | 20260608000000_fix_push_tokens_update_policy | Rehace la policy UPDATE de push_tokens | schema | Incluir |
| 17 | 20260609000000_servicios_opcionales | Catálogo servicios_opcionales y socio_servicios; seed de 4 servicios | mixta | Incluir sin L.58-64 (seed de Gimnasio/Rugby/Hockey/Tenis con montos de ejemplo) |
| 18 | 20260609000002_mp_card_fields | Campos de tarjeta Mercado Pago en socios; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado (L.33-46) |
| 19 | 20260610000000_fix_push_tokens_delete_policy | Rehace la policy DELETE de push_tokens | schema | Incluir |
| 20 | 20260616000000_multrol_y_calendario | `profiles.roles[]`, `jugadores.socio_id`, `divisiones.deporte` con CHECK | mixta | Incluir sin L.21 (backfill de roles; no-op en una base vacía) |
| 21 | 20260616000001_noticias_audiencia | Audiencia y división en noticias, RLS de audiencia | schema | Incluir |
| 22 | 20260616000002_socio_calendar_rls | El socio lee eventos y resultados | schema | Incluir |
| 23 | 20260617000000_profiles_secretaria_select | Secretaría y portería leen profiles | schema | Incluir |
| 24 | 20260617000001_fix_roles_socio_base | UPDATE profiles: agrega 'socio' a roles[] de quienes tienen fila de socio | data/fix Uncas | Excluir |
| 25 | 20260618000000_fix_roles_includes_active_rol | UPDATE profiles: agrega el rol activo a roles[] | data/fix Uncas | Excluir |
| 26 | 20260618000001_push_token_upsert_fn | RPC SECURITY DEFINER `register_push_token` | schema | Incluir |
| 27 | 20260624000000_fix_socios_rls_multrol | Policies de registro propio sin chequear rol | schema | Incluir |
| 28 | 20260624000001_cuotas_comprobante | Estado `en_revision` y comprobante en cuotas | schema | Incluir |
| 29 | 20260714000000_precios_reales_categorias_servicios | Precios reales: renombra y borra categorías, inserta 8, reprecia servicios | data/fix Uncas | Excluir (los montos son del club real) |
| 30 | 20260729000000_carga_masiva_prep | `cabecera_id` en socios, `fichado_temporada_actual`; inserta servicio "Tenis Carnet" | mixta | Incluir sin L.22-24 (servicio a $25.000) |
| 31 | 20260731000000_lock_profiles_self_escalation | Trigger `guard_profiles_role_update` contra autoescalada de rol | schema | Incluir |
| 32 | 20260731000001_lock_cuotas_socios_self_update | Triggers `guard_cuotas_update` y `guard_socios_update` | schema | Incluir |
| 33 | 20260731000002_fix_comprobantes_bucket_socio | Mime types del bucket comprobantes (UPDATE storage.buckets) y policies | schema (+bucket) | Incluir; en el seed, crear el bucket ya con estos mime types |
| 34 | 20260731000003_backfill_roles_socios_importados | UPDATE profiles roles='{socio}' de la carga masiva | data/fix Uncas | Excluir |
| 35 | 20260804000000_importador_deuda_nuvix | importaciones_deuda, comprobantes_deuda, semáforo y RPC `importar_deuda_nuvix` | schema | Incluir (revisar el acoplamiento a NUVIX) |
| 36 | 20260804000001_fix_semaforo_incluye_pendiente | Redefine `importar_deuda_nuvix` (activo+pendiente) | schema | Incluir (la versión final se redefine en #70) |
| 37 | 20260804000002_fix_semaforo_exento_categoria | Exento por nombre de categoría hardcodeado (Vitalicio, Becados) | schema | Incluir (valores hardcodeados, ver 8.5) |
| 38 | 20260804000003_activar_socios_carga_masiva | UPDATE socios estado='activo' de la carga del 2026-07-29 (1528 socios) | data/fix Uncas | Excluir |
| 39 | 20260804000004_socios_leen_importaciones_deuda | El socio lee importaciones_deuda | schema | Incluir |
| 40 | 20260805000000_terminos_condiciones | terminos_versiones, terminos_aceptaciones y bucket `terminos` | schema (+bucket) | Incluir (bucket también al seed) |
| 41 | 20260805000001_reconciliacion_servicios_socios | importe/variante en socio_servicios, historial de categorías, reconciliaciones; catálogo y precios | mixta | Incluir L.1-85; excluir L.87-124 (inserts, renombres y precios reales) |
| 42 | 20260805000002_fix_gimnasio_catalogo_drift | Deshace el renombre "Gimnasio Mayor" y desactiva 2 servicios | data/fix Uncas | Excluir |
| 43 | 20260813000000_titular_ve_deuda_menores | El titular ve la deuda de sus menores (revertida en #46) | schema | Incluir (la revierte #46; también se podrían omitir las dos) |
| 44 | 20260819000000_recordatorio_deuda_cadencia | `socios.recordatorio_deuda_enviado_at` | schema | Incluir |
| 45 | 20260819000001_mail_sintetico_omitido | Flag `profiles` para no volver a pedir el mail sintético | schema | Incluir |
| 46 | 20260820000000_revertir_deuda_menores | Revierte las policies y helpers de #43 (solo DDL, sin DML) | schema | Incluir |
| 47 | 20260821000000_gimnasio_variantes_padron_servicios | Reactiva "Gimnasio Menor" e inserta 3 servicios con precio real | data/fix Uncas | Excluir |
| 48 | 20260821000001_importador_socios | Tabla importaciones_socios, `excluir_de_import`; marca el socio '0012' (demo) | mixta | Incluir sin L.41 (`numero_socio = '0012'`) |
| 49 | 20260826000000_debito_automatico_recordatorio | Tabla fechas_debito_automatico; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado (L.35-50) |
| 50 | 20260828000000_login_por_dni | `profiles.dni`, índice único y trigger `sync_profile_dni` | mixta | Incluir sin L.18-21 (backfill de DNI; no-op en una base vacía) |
| 51 | 20260902000000_accesos_gimnasio | Tabla accesos (`punto` por defecto 'gimnasio') | schema | Incluir |
| 52 | 20260910000000_eventos_modalidad | `eventos.modalidad` singles/dobles | schema | Incluir |
| 53 | 20260910000001_rol_canchero | Rol `canchero` en los CHECK y en las policies del lector | schema | Incluir |
| 54 | 20260910000002_rol_buffet_y_noticias | Rol `buffet`: lector que publica noticias propias | schema | Incluir |
| 55 | 20260911000000_rol_cliente_gimnasio | Rol `cliente_gimnasio`; inserta la categoría "Cliente Gimnasio" ($0) | mixta | Incluir sin L.31-36 (pasar la categoría al seed si se conserva el concepto) |
| 56 | 20260911000001_buscar_socios_por_nombre | `create extension unaccent` (sin schema) y RPC de búsqueda | schema | Incluir (fijar `with schema extensions`) |
| 57 | 20260911000002_fix_rls_encontrados_en_revision | 3 correcciones de RLS (push_tokens y otras) | schema | Incluir |
| 58 | 20260914000000_subcomision_deporte | `profiles.deporte`, RLS por disciplina; backfill de las subcomisiones a 'rugby' | mixta | Incluir sin L.472-482 (backfill Uncas) |
| 59 | 20260915000000_titular_ve_carnet_menores | El titular ve el carnet de sus menores de 13 | schema | Incluir |
| 60 | 20260917000000_buffet_promos_imagenes | Policies de storage para imágenes de buffet | schema | Incluir |
| 61 | 20261003000000_accesos_sin_servicio | `accesos.sin_servicio` | schema | Incluir |
| 62 | 20261003000001_accesos_invitados | Invitados en accesos (`socio_id` nullable, CHECK de identidad) | schema | Incluir |
| 63 | 20261003000002_aviso_inactividad_gimnasio | Columna de aviso de inactividad; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado |
| 64 | 20261005000000_gimnasio_turnos | Turnero del gimnasio: config, franjas, excepciones, fijos, reservas, RPCs | mixta | Incluir; L.537 (fila singleton de `gimnasio_config`) también al seed |
| 65 | 20261006000000_gimnasio_franjas_profesor_import | `btree_gist` (sin schema), EXCLUDE de solapes, import de franjas | schema | Incluir (fijar el schema de la extensión) |
| 66 | 20261007000000_gimnasio_turnos_fijos_auto | Materialización de turnos fijos y faltas; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado (L.566-584) |
| 67 | 20261008000000_gimnasio_lector_turno | `accesos.sin_reserva` y RPC `gimnasio_turno_actual` | schema | Incluir |
| 68 | 20261009000000_importaciones_servicios | Historial del importador del padrón de servicios NUVIX | schema | Incluir |
| 69 | 20261010000000_tutor_menores | Rol `tutor`: tutores_menores, tutor_verificaciones, RLS de lectura | schema | Incluir |
| 70 | 20261011000000_deuda_debito_antes_del_22 | Redefine `importar_deuda_nuvix`: débito automático y corte del día 20 | schema | Incluir (reglas de fecha hardcodeadas) |
| 71 | 20261011000001_recordatorios_deuda_envios | Registro de corridas del aviso del día 22; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado |
| 72 | 20261013000000_divisiones_rango_edad | Edad mínima y máxima, línea y rama en divisiones | schema | Incluir |
| 73 | 20261013000001_pase_temporada_y_mover_jugador | RPCs `pase_de_temporada` y `mover_jugador_division`; cron comentado | schema | Incluir sin el bloque de cron comentado (L.288-295) |
| 74 | 20261014000000_division_automatica_por_servicio | Asignación automática de división por servicio, edad y sexo; config singleton | mixta | Incluir; L.371 (singleton `division_automatica_config`) también al seed |
| 75 | 20261015000000_eventos_financieros_manager | El manager crea y cierra viajes y tercer tiempos; trigger guard | schema | Incluir |
| 76 | 20261016000000_eventos_financieros_multi_division | Tabla eventos_financieros_divisiones, RPC de alta, backfill | mixta | Incluir sin L.48-53 (backfill; no-op en una base vacía) |
| 77 | 20261017000000_egresos_evento | Tabla egresos_evento y su RLS | schema | Incluir |
| 78 | 20261018000000_egresos_evento_resumen | RPC `resumen_egresos_evento` y lectura de subcomisión | schema | Incluir |
| 79 | 20261019000000_subcomision_eventos_propios | Subcomisión: solo sus recaudaciones, cobros y egresos | schema | Incluir |
| 80 | 20261020000000_solicitudes_baja | Tabla solicitudes_baja (baja iniciada desde la app) | schema | Incluir |
| 81 | 20261021000000_socios_nombre_padron | `socios.nombre_padron`, guard trigger; backfill desde profiles | mixta | Incluir sin L.21-26 (backfill; no-op en una base vacía) |
| 82 | 20261022000000_eventos_actividad | Tipo de evento 'actividad' con título obligatorio | schema | Incluir |
| 83 | 20261023000000_agenda_socio | RPC `agenda_socio` (eventos y gimnasio del socio) | schema | Incluir |
| 84 | 20261024000000_agenda_exige_servicio | La agenda exige un servicio del deporte (ILIKE por nombre) | schema | Incluir |
| 85 | 20261025000000_agenda_becados | La categoría 'Becado <deporte>' cuenta como servicio | schema | Incluir |
| 86 | 20261026000000_recordatorio_eventos | Recordatorio 30 min antes, `socio_habilitado_deporte`; cron comentado con la URL de producción | schema | Incluir sin el bloque de cron comentado (L.219-235) |
| 87 | 20261027000000_recordatorio_eventos_envios | Tabla del registro de corridas del recordatorio de eventos | schema | Incluir |
| 88 | 20261028000000_servicios_on_delete_restrict | FK de socio_servicios con ON DELETE RESTRICT | schema | Incluir |
| 89 | 20261028000001_profiles_no_borrar_socios | Trigger que impide borrar un profile que tiene fila de socio | schema | Incluir |
| 90 | 20261028000002_totp_un_solo_uso | Consumo de un solo uso del paso TOTP (`consumir_paso_totp`) | schema | Incluir |
| 91 | 20261029000000_accesos_denegado | `accesos.denegado` y `motivo_rechazo`; redefine el proceso de faltas | schema | Incluir |
| 92 | 20261029000001_accesos_sin_conexion | `accesos.sin_conexion` (escaneos sin conexión) | schema | Incluir |
| 93 | 20261030000000_noticias_notificada_at | `notificada_at`, guard trigger y RPCs de aviso; backfill | mixta | Incluir sin L.28-31 (backfill; no-op en una base vacía) |
| 94 | 20261031000000_cobranzas_manager_evento_activo | Cobranzas del manager solo con el evento activo | schema | Incluir |
| 95 | 20261101000000_resumen_cobranzas_eventos | RPC `resumen_cobranzas_eventos` | schema | Incluir |
| 96 | 20261102000000_fichar_jugador | RPC atómica `fichar_jugador` | schema | Incluir |
| 97 | 20261103000000_guardar_mesa | RPC atómica `guardar_mesa` | schema | Incluir |
| 98 | 20261104000000_equipos_division_nombre_unico | Índice único equipos(división, nombre), solo si no hay duplicados | schema | Incluir como `CREATE UNIQUE INDEX` directo |
| 99 | 20261105000000_rol_colaborador | Rol `colaborador` (solo toma asistencia) | schema | Incluir |
| 100 | 20261106000000_recordatorio_colaborador | El colaborador recibe el recordatorio de eventos | schema | Incluir |
| 101 | 20261107000000_recupero_password_intentos | Tabla recupero_intentos y RPC de rate limit | schema | Incluir |
| 102 | 20261108000000_divisiones_solo_admin | Solo el admin crea y edita divisiones | schema | Incluir |
| 103 | 20261109000000_guard_roles_subcomision | El guard limita los roles que gestiona subcomisión | schema | Incluir |
| 104 | 20261110000000_club_beneficios | Tabla beneficios (rubros por CHECK) y bucket `beneficios` | schema (+bucket) | Incluir (bucket también al seed) |
| 105 | 20261111000000_rol_beneficios | Rol `beneficios` (solo web) y sus policies | schema | Incluir |
| 106 | 20261112000000_reservas_tenis | Módulo de tenis: 9 tablas, ~90 RPCs, seeds de config y 8 canchas, bucket; cron comentado | mixta | Incluir; L.309-329 (config, canchas 01..08, bucket `tenis-comprobantes`) al seed; quitar el cron comentado (~L.2765-2782) |
| 107 | 20261120000000_rol_pileta | Rol `pileta`; inserta el servicio "Pileta" ($0) | mixta | Incluir sin L.40-50 (pasar al seed si se conserva) |
| 108 | 20261125000000_tenis_aviso_jugadores | Outbox tenis_avisos_jugadores y sus triggers | schema | Incluir |
| 109 | 20261126000000_tenis_editar_reserva | RPC `tenis_editar_reserva` | schema | Incluir |
| 110 | 20261127000000_tenis_detalles_edicion | `monto_cobrado`, tenis_cobros_ajustes, aviso de cambio; backfill | mixta | Incluir sin L.49 (backfill; no-op en una base vacía) |
| 111 | 20261128000000_tenis_paridad_ondepor | tenis_horarios, historial, novedades, ~50 RPCs; seed de horarios, backfill | mixta | Incluir sin L.63-71 (horarios por día del club, al seed) y L.78-80 (backfill) |
| 112 | 20261129000000_noticias_imagenes | `noticias.imagenes[]` (máximo 6); backfill | mixta | Incluir sin L.17-20 (backfill; no-op en una base vacía) |
| 113 | 20261130000000_tenis_sin_turnos_seguidos | Regla de no jugar dos turnos seguidos (redefine RPCs) | schema | Incluir |
| 114 | 20261201000000_tenis_aviso_cancelacion_tardia | Outbox tenis_avisos_gestores y config de horas de aviso | schema | Incluir |
| 115 | 20261202000000_tenis_checkin_turnos_carnet | El check-in muestra el carnet y los turnos del día | schema | Incluir |
| 116 | 20261203000000_tenis_editar_bloques | RPC `tenis_bloqueo_puntual_editar` | schema | Incluir |

Resultado del conteo: 7 data/fix Uncas para excluir (#24, #25, #29, #34, #38, #42, #47), 1 seed pura (#12), 18 mixtas (#17, #20, #30, #41, #48, #50, #55, #58, #64, #74, #76, #81, #93, #106, #107, #110, #111, #112) y 90 schema. Las 90 incluyen 7 con buckets y 8 que tienen bloques de cron comentados.

### 8.2 Marcas por migración

**INSERT/UPDATE/DELETE sobre tablas de negocio en el nivel superior** (fuera de cuerpos de función):
- Datos reales de Uncas: #24 y #25 (UPDATE profiles), #29 (UPDATE/DELETE/INSERT categorias_socio y UPDATE de servicios), #34 (UPDATE profiles), #38 (UPDATE socios con filtro por fecha), #41 L.92-123, #42, #47, #48 L.41, #58 L.480-482.
- Catálogo o seeds: #12, #17 L.60-64, #30 L.22-24, #55 L.34-36, #107 L.46-50.
- Backfills genéricos (no-op en una base vacía): #20 L.21, #50 L.18-21, #76 L.50-53, #81 L.21-26, #93 L.28-31, #110 L.49, #111 L.78-80, #112 L.17-20.
- Filas singleton de configuración: #64 L.537 (`gimnasio_config`), #74 L.371 (`division_automatica_config`), #106 L.311 (`tenis_config`), #106 L.313-315 (8 canchas), #111 L.65-71 (horarios por día).
- Los demás INSERT/UPDATE/DELETE del repo están dentro de funciones plpgsql (RPCs). No modifican datos al aplicar la migración.

**IDs y UUIDs reales**: ningún UUID de producción. #12 usa UUIDs sintéticos fijos (`00000001-...`). #48 L.41 referencia un número de socio concreto ('0012', la cuenta demo para los revisores de las tiendas).

**Precios y montos reales**: #29 (8 categorías y 4 servicios), #41 L.108-123, #47 (60.000 y 0), #30 (25.000). #17 tiene montos placeholder (2.000/1.500/1.200).

**Nombres, emails o DNIs reales**: ninguno en el SQL ejecutable. Los comentarios citan el nombre de pila del responsable del proyecto, roles reales del club, la marca "Unquitas" (categoría "Activo Unquitas" en #29), el dominio sintético `socio-{numero}@uncas.local` (#50, comentario), el archivo `padronserviciossocios_uncas.xls` (#47, comentario) y conteos reales (1528 socios, 654 dependientes, 115 vínculos, 66 de 126 jugadores).

**Ref de Supabase `tlexvbattnzpmdftjsao` / `*.supabase.co`**: solo dentro de bloques `cron.schedule` comentados, en #18 L.41, #49 L.45, #63 L.31, #66 L.579, #71 L.70, #86 L.228 y #106 L.2775. El header usa el placeholder `REEMPLAZAR_CON_CRON_SECRET`. No hay claves reales.

**Secrets y vault**: no se usa `vault.*`. En `config.toml`, `[db.vault]` está comentado. `socios_secrets` (#13) guarda secretos TOTP por fila: es estructura y no tiene datos.

**`cron.schedule` / `net.http_post`**: los 8 bloques están **comentados** (#18, #49, #63, #66, #71, #73, #86, #106). Ninguna migración programa un cron al aplicarse. Hay que borrarlos del baseline y documentarlos aparte por entorno.

**Buckets de storage** (se conservan en el baseline y en el seed): `fichajes` (#9), `protocolos` (#10), `socios-fotos`, `noticias-imagenes` y `comprobantes` (#15; mime types ampliados en #33), `terminos` (#40), `beneficios` (#104), `tenis-comprobantes` (#106). Son 8 buckets en total.

**auth.users**: ninguna migración la manipula. Solo `profiles.id` tiene una FK a `auth.users` (#1). No hay triggers sobre `auth.*` ni auth hooks. El alta de profiles la hacen las Edge Functions. `seed.sql` sí inserta en `auth.users` y en `auth.identities`.

**Extensiones** (se mantienen declaradas): `uuid-ossp` (#1), `unaccent` (#56, sin schema), `btree_gist` (#65 sin schema; #106 la repite con `with schema extensions`, pero no hace nada porque ya existe). Las RPCs no usan `pg_cron` ni `pg_net`, y ninguna migración los crea. `pgcrypto` solo se usa en `seed.sql` (`crypt`, `gen_salt`).

### 8.3 Otros SQL bajo `supabase/` y configuración

- `supabase/config.toml`: `[db.seed] enabled = true`, `sql_paths = ["./seed.sql"]`. `project_id = "rugby_app_gestion"` (hay que renombrarlo). `major_version = 17`. `[db.vault]` comentado.
- `supabase/seed.sql` (160 líneas, datos de desarrollo):
  - División "M15 Prueba" con UUID sintético.
  - 5 usuarios en `auth.users` y `auth.identities` con emails demo `admin@`, `subco@`, `coordinador@`, `entrenador@` y `manager@uncas.club`.
  - **Contraseña en texto plano en el comentario y en `crypt()`**: hay que rotarla y no reutilizarla.
  - 5 profiles **sin `roles[]`**: quedan en `'{}'`, inconsistente con `rol`.
  - 10 jugadores con nombres ficticios y DNIs secuenciales falsos (`4000000x`), fichajes y 1 partido contra un rival con nombre real de otro club.
  - No hay socios, categorías, servicios, buckets ni configs singleton.
  - Acción: reescribirlo con marca neutral (dominio de El Vestuario) y sumarle los buckets y las filas de configuración.
- `supabase/tests/*.sql` (24 archivos): **no son pgTAP**. Son scripts `psql` que se corren en un Postgres 17 descartable con Docker. Crean stubs (`create role authenticated/anon/service_role`, `create schema auth`, `auth.uid()` vía `current_setting('test.uid')`), cargan migraciones con `\ir` y terminan en ROLLBACK. Solo usan emails `@example.com`. **`supabase test db` (pg_prove) los haría fallar** por los metacomandos `\set`/`\ir`. No entran en el baseline. Si la baseline consolida migraciones, sus `\ir` a archivos de migración concretos dejan de resolver.
- No existen `supabase/snippets/`, `supabase/seeds/` ni `supabase/schemas/`.

### 8.4 Riesgos al aplicar sobre una base local vacía

1. **Divergencia silenciosa del catálogo** (#29, #41, #42, #47): estas migraciones actualizan filas que se crearon fuera de migraciones, en el dashboard de producción. Son "Activo", "Adherente", "Juvenil", "Vitalicio", "Gimnasio Mayor", "Gimnasio Menor" y "Alicuota Deporte Inclusivo". En una base vacía los UPDATE no afectan filas. **No fallan**, pero el resultado no coincide con producción: no existe "Activo Mayor" y #41 L.122 reprecia una categoría inexistente. Además, #41 L.123 dispara el trigger `categorias_socio_log_precio` e inserta una fila en `categorias_socio_historial`. Si se aplican, la base local termina con datos de precios reales.
2. **#38** (filtro `created_at::date = '2026-07-29'`) y **#48 L.41** (`numero_socio = '0012'`) dependen de datos de producción y en una base vacía no hacen nada. No fallan, pero son ruido.
3. **#98 (índice condicional)**: en una base vacía se crea siempre. En producción puede **no existir** si había duplicados (el DO block solo emite un NOTICE). Hay que verificar en producción que `equipos_division_nombre_key` existe antes de dar el baseline por equivalente.
4. **Extensiones sin schema** (#56 `unaccent`, #65 `btree_gist`): quedan en `public`, o en el primer schema del `search_path`. Las RPCs llaman a `unaccent(...)` sin calificar y con `search_path = public`. Si el baseline las declara `with schema extensions` sin agregar `extensions` al `search_path` de esas funciones, las RPCs de tenis y de búsqueda fallan en runtime. Ambas extensiones están en la imagen local de Supabase (contrib), así que la creación no falla.
5. **pg_cron / pg_net**: ninguna migración los crea. Todo el código que los usa está comentado, así que no hay fallo. Los jobs se tienen que configurar a mano por entorno, con su URL y su `x-cron-secret`.
6. **Storage**: los INSERT en `storage.buckets` y las policies sobre `storage.objects` requieren el schema `storage` del stack de Supabase. Funcionan con `supabase start`. Fallan en un Postgres plano (los tests lo resuelven con stubs). Ninguna migración hace `ALTER TABLE storage.*`, que sí fallaría por owner.
7. **Roles de Supabase**: `authenticated`, `anon` y `service_role` se usan en GRANT/REVOKE y en las policies (#106 revoca y otorga a `service_role`). Existen en la imagen local. No se referencian `supabase_auth_admin` ni otros roles internos. No hay auth hooks.
8. **Constraints con nombre autogenerado**: #4, #106 y #111 hacen `DROP CONSTRAINT <tabla>_<col>_check` sin `IF EXISTS`. Funcionan porque Postgres genera esos nombres de forma determinística. En un baseline consolidado hay que nombrarlas de forma explícita.
9. **`ALTER ... VALIDATE` / `NOT VALID`**: no se usan. Los `SET NOT NULL` y los CHECK nuevos (#20 `roles NOT NULL`, #50 índice único de DNI) son seguros en una base vacía, pero fallarían sobre datos inconsistentes.
10. **`seed.sql` después de las migraciones**: depende de que `crypt()`/`gen_salt()` (pgcrypto en `extensions`) se resuelvan desde el `search_path` del seed. Deja profiles con `roles = '{}'`. Hoy no falla, pero la app espera que `rol ∈ roles`.

### 8.5 Inventario de objetos para multi-tenant

**Tablas de negocio (73 en `public`; ninguna tiene `club_id` o tenant)**

| Tabla | Propósito |
|---|---|
| divisiones | Divisiones o categorías deportivas (deporte, rango de edad, rama, línea) |
| profiles | Cuenta de usuario: rol activo, roles[], divisiones[], deporte, DNI |
| push_tokens | Tokens de push por dispositivo |
| jugadores | Jugador por (DNI, división), vínculo opcional con un socio |
| fichajes | Fichaje federativo del jugador |
| documentos_fichaje | Documentos del fichaje (DNI, ficha médica) |
| eventos | Calendario: entrenamiento, partido, actividad |
| asistencias | Asistencia por evento y jugador |
| mesas_de_partido | Planilla (mesa) de un partido por equipo |
| mesa_jugadores | Jugadores de la mesa con su rol |
| resultados | Resultado de un partido por equipo |
| lesiones | Lesiones de jugadores |
| protocolos | Documentos de protocolo (archivo) |
| eventos_financieros | Viajes, tercer tiempo y recaudaciones |
| eventos_financieros_divisiones | Divisiones de cada evento financiero |
| cobranzas | Cobros a jugadores por evento financiero |
| egresos_evento | Gastos de un evento financiero |
| pedidos | Pedidos (indumentaria o material) |
| items_pedido | Ítems de un pedido |
| notificaciones | Notificaciones manuales o del sistema |
| notificaciones_destinatarios | Destinatarios de una notificación |
| equipos | Subequipos de una división |
| protocolos_lesion | Protocolos de lesión estructurados |
| protocolo_pasos | Pasos de cada protocolo |
| protocolo_alertas | Alertas o criterios de cada protocolo |
| grtp_etapas | Etapas de retorno gradual al juego |
| categorias_socio | Categorías de socio y monto mensual |
| categorias_socio_historial | Historial de precios por categoría |
| socios | Padrón de socios (estado, semáforo, grupo familiar, sexo) |
| socios_secrets | Secreto TOTP del carnet (solo service role) |
| cuotas | Cuotas mensuales del socio |
| pagos_socios | Pagos registrados |
| noticias | Noticias o promociones (audiencia, imágenes) |
| servicios_opcionales | Catálogo de servicios (gimnasio, deportes, pileta) |
| socio_servicios | Servicios contratados por socio (importe real) |
| importaciones_deuda | Corridas del importador de deuda NUVIX |
| comprobantes_deuda | Detalle de deuda importada por socio |
| importaciones_socios | Corridas del importador de padrón |
| importaciones_servicios | Corridas del importador de servicios |
| reconciliaciones_socios | Corridas de reconciliación (dry-run o real) |
| terminos_versiones | Versiones de términos y condiciones |
| terminos_aceptaciones | Aceptaciones de T&C por usuario |
| fechas_debito_automatico | Fechas de débito bancario cargadas por secretaría |
| recordatorios_deuda_envios | Registro del aviso mensual de deuda |
| accesos | Historial de escaneos QR por punto de control |
| gimnasio_config | Config singleton del turnero |
| gimnasio_franjas | Franjas semanales con cupo |
| gimnasio_franjas_excepciones | Cierres o excepciones por fecha |
| gimnasio_turnos_fijos | Turnos fijos recurrentes |
| gimnasio_reservas | Reservas del gimnasio |
| gimnasio_faltas_eventos | Avisos y bajas por faltas |
| tutores_menores | Vínculo tutor y menor |
| tutor_verificaciones | Verificación del alta de tutor (intentos) |
| division_automatica_config | Interruptor singleton de la división automática |
| solicitudes_baja | Pedidos de baja desde la app |
| recordatorio_eventos_envios | Registro de corridas del recordatorio de eventos |
| recupero_intentos | Rate limit del recupero de contraseña (HMAC) |
| beneficios | Club de beneficios (comercios adheridos) |
| tenis_config | Config singleton de tenis |
| tenis_canchas | Canchas de tenis |
| tenis_bloques | Bloqueos (clase, torneo, no disponible) |
| tenis_invitados | Invitados no socios |
| tenis_reservas | Reservas de cancha |
| tenis_reserva_jugadores | Jugadores por reserva (cargo y cobro) |
| tenis_infracciones | Infracciones (no-show, etc.) |
| tenis_suspensiones | Suspensiones de jugadores |
| tenis_invitados_intentos | Rate limit de las reservas de invitados |
| tenis_avisos_jugadores | Outbox de push a jugadores |
| tenis_cobros_ajustes | Ajustes de cobro al editar |
| tenis_horarios | Horario de apertura por día |
| tenis_reservas_historial | Historial versionado de reservas |
| tenis_novedades | Cartelera de tenis |
| tenis_avisos_gestores | Outbox de push a gestores (cancelación tardía) |

**CHECK con valores hardcodeados del club o del dominio** (estado final):
- `divisiones.deporte IN ('rugby','hockey','tenis')` (#20) y `profiles.deporte IN ('rugby','hockey','tenis')` (#58). Son los deportes del club.
- `divisiones.categoria IN ('infantil','juvenil','superior','femenino','mixed')` (#1), `divisiones.rama IN ('damas','caballeros','mixto')`, `divisiones.linea IN ('A','B')` (#72).
- `profiles.rol` y `profiles_roles_check` (final en #107): subcomision, coordinador, entrenador, manager, admin, secretaria, porteria, canchero, buffet, cliente_gimnasio, socio, tutor, colaborador, beneficios, pileta.
- `mesa_jugadores.rol_en_mesa` (capitan/titular/suplente/cuerpo_tecnico), `protocolos_lesion.tipo` (conmocion, columna, tejidos_blandos, sangrado): son de rugby.
- `eventos_financieros.tipo IN ('viaje','tercer_tiempo','recaudacion')`, `eventos.tipo` (entrenamiento/partido/actividad), `eventos.modalidad` (singles/dobles).
- `comprobantes_deuda.concepto IN ('cuota','reg_cesantes','otro')` (NUVIX), `socios.semaforo` (verde/amarillo/rojo/exento), `pagos_socios.forma_pago` (incluye 'mercadopago','tarjeta').
- `beneficios.rubro` (8 rubros), `socios.sexo IN ('M','F')`, `tutores_menores.relacion`.
- `accesos.punto`: sin CHECK, con default 'gimnasio' y los valores 'tenis', 'buffet' y 'pileta' escritos desde el código.

**Funciones SQL con valores del club hardcodeados**:
- `importar_deuda_nuvix` (#37, final en #70): exento por nombre de categoría `IN ('Vitalicio','Becado Rugby','Becado Hockey','Becado Tenis')`, corte de débito el día 20 y aviso el día 22.
- `agenda_socio` (#83-85, reescrita en #86) y `socio_habilitado_deporte` (#86): `cs.nombre = 'Cliente Gimnasio'`, `so.nombre ILIKE '%gimnasio%'`, `cs.nombre ILIKE 'becado%'` y el deporte por coincidencia de nombre de servicio.
- `_deporte_de_servicio` / `asignar_division_por_servicio` (#74): solo los servicios llamados 'Rugby'/'Hockey' y la temporada en `America/Argentina/Buenos_Aires`.
- `reclamar_recordatorios_eventos` (#86, #100): zona horaria Argentina.
- Tenis (#106, #111, #113-116): `tenis_ahora`/`tenis_local` en hora argentina, `es_gestor_tenis` (subcomisión con `deporte = 'tenis'`), exclusión de 'Cliente Gimnasio', `socio_habilitado_deporte(..., 'tenis')` y `accesos.punto = 'tenis'`.
- `gimnasio_procesar_faltas` (#66, #91): `a.punto = 'gimnasio'`.
- Funciones del titular o tutor (#59, #69): edad mínima de 13 años (`INTERVAL '13 years'`).
- `guard_profile_role_update` (final en #103): lista de roles que gestiona subcomisión `ARRAY['coordinador','entrenador','colaborador','manager','subcomision']`.
- Policies de RLS en todas las migraciones: `get_rol() IN ('secretaria','admin',...)`. El modelo de roles es fijo y global, no por club.

**Triggers** (51 en el estado final). Los de anti-escalada o protección son:
- `profiles`: `guard_profiles_role_update` (BEFORE UPDATE; #31, función redefinida en #58 y #103), `impedir_borrar_profile_de_socio` (BEFORE DELETE, #89).
- `cuotas`: `guard_cuotas_update` (BEFORE UPDATE, #32).
- `socios`: `guard_socios_update` (#32), `guard_socios_sexo_update` (#74), `guard_socios_nombre_padron_update` (#81).
- `eventos_financieros`: `guard_eventos_financieros_update` (#75).
- `noticias`: `noticias_proteger_notificada_at` (BEFORE INSERT OR UPDATE, #93).
- Otros triggers de lógica:
  - `trg_sync_profile_dni` (socios a profiles, #50).
  - `trg_socios_asignar_division` y `trg_socio_servicios_asignar_division` (#74).
  - `sync_eventos_financieros_division` (#76), `categorias_socio_log_precio` (#41), `eventos_rearmar_recordatorio` (#86), `gimnasio_config_faltas_desde` (#66).
  - 10 triggers de tenis (outbox, historial, cancelación, monto cobrado).
  - El resto son `*_updated_at`.

**Policies de RLS por tabla** (estado final, mejor esfuerzo: secuencia de CREATE/DROP POLICY por nombre; total 321, de las cuales 291 están en `public` y 30 en `storage.objects`):

| Tabla | # | Tabla | # | Tabla | # |
|---|---|---|---|---|---|
| eventos | 14 | eventos_financieros | 13 | asistencias | 12 |
| noticias | 12 | resultados | 12 | cobranzas | 11 |
| jugadores | 11 | profiles | 11 | lesiones | 10 |
| mesa_jugadores | 10 | beneficios | 9 | documentos_fichaje | 9 |
| items_pedido | 9 | mesas_de_partido | 9 | notificaciones_destinatarios | 9 |
| pedidos | 9 | equipos | 8 | fichajes | 8 |
| notificaciones | 8 | push_tokens | 8 | socios | 8 |
| protocolos | 7 | cuotas | 6 | egresos_evento | 6 |
| divisiones | 5 | eventos_financieros_divisiones | 5 | pagos_socios | 5 |
| categorias_socio | 4 | solicitudes_baja | 4 | comprobantes_deuda | 3 |
| socio_servicios | 3 | terminos_aceptaciones | 3 | grtp_etapas | 2 |
| importaciones_deuda | 2 | importaciones_servicios | 2 | protocolo_alertas | 2 |
| protocolo_pasos | 2 | protocolos_lesion | 2 | servicios_opcionales | 2 |
| terminos_versiones | 2 | tutores_menores | 2 | accesos | 1 |
| categorias_socio_historial | 1 | fechas_debito_automatico | 1 | gimnasio_config | 1 |
| gimnasio_faltas_eventos | 1 | gimnasio_franjas | 1 | gimnasio_franjas_excepciones | 1 |
| gimnasio_reservas | 1 | gimnasio_turnos_fijos | 1 | importaciones_socios | 1 |
| reconciliaciones_socios | 1 | recordatorios_deuda_envios | 1 | storage.objects | 30 |

Tablas con RLS activo y **0 policies** (acceso solo por service role o RPC SECURITY DEFINER): socios_secrets, tutor_verificaciones, division_automatica_config, recordatorio_eventos_envios, recupero_intentos y las 17 tablas `tenis_*` (en #106 se revoca `public/anon/authenticated` y se otorga solo a `service_role`).

Conteo de funciones: hay 176 funciones con nombre distinto en el estado final, contando como una sola las que se redefinen con `CREATE OR REPLACE`. De esas, unas 120 son `tenis_*` y unas 15 son `gimnasio_*`.

### Notas

- **Baseline schema-only y datos**: un `pg_dump --schema-only` deja afuera todas las filas. El seed tiene que crear de forma explícita:
  - los 8 buckets, con los mime types finales;
  - las filas singleton `gimnasio_config`, `division_automatica_config` y `tenis_config`;
  - las canchas de tenis y `tenis_horarios`, si el producto las quiere por defecto;
  - un catálogo neutral de `categorias_socio` y `servicios_opcionales`, sin los precios de Uncas.
- **La FK `socios.categoria_id NOT NULL`** obliga a tener al menos una categoría antes de dar de alta socios. El seed tiene que crearla.
- **Lo que deja una base vacía con todas las migraciones aplicadas tal cual**: unos 13 servicios con montos reales y unas 9 categorías, entre ellas "Activo Unquitas", y una fila en `categorias_socio_historial`. Es otra razón para construir el baseline desde un dump schema-only y no copiar los INSERT de las migraciones.
- **Acoplamiento a proveedores y al dominio de Uncas**: NUVIX (importadores, `concepto 'reg_cesantes'`), Mercado Pago (#18), OnDepor (#111, en el nombre y en los horarios), la federación UAR (`fichado_temporada_actual`), y la zona horaria y el calendario de cobros argentinos. Para multi-club conviene que sean configuraciones por tenant y no constantes.
- **Lógica por nombre de fila**: varias reglas dependen del nombre visible de categorías y servicios ('Cliente Gimnasio', 'Becado %', '%gimnasio%', '%pileta%', 'Rugby'/'Hockey'). En multi-tenant esto se rompe si un club renombra. Conviene reemplazarlo por flags o tipos en el catálogo.
- **Higiene de comentarios**: los comentarios de las migraciones contienen el nombre de pila del responsable, cargos reales del club, conteos reales del padrón, nombres de archivos internos y la URL de producción en los crons comentados. Antes de publicar el baseline hay que limpiarlos o descartarlos (un dump no conserva los comentarios `--`, pero sí los `COMMENT ON`, como en #41).
- **`seed.sql`**: contraseña de desarrollo en texto plano, emails `@uncas.club` y un rival con nombre de club real. Hay que reescribirlo.
- **`supabase/tests`**: son scripts psql y no pgTAP. Sus `\ir` apuntan a archivos de migración individuales. Si se consolidan las migraciones en un baseline, hay que reescribir los tests para que carguen el baseline.
- **Método**: el conteo de policies y triggers salió de un script que recorre las migraciones en orden aplicando CREATE/DROP/ALTER POLICY y CREATE/DROP TRIGGER, sin comentarios. No detecta policies creadas con SQL dinámico (`EXECUTE format(...)`). Para confirmar, comparar contra `pg_policies` en una base local.

## 9. Secrets, env vars y crons que el proyecto espera

### 9.1 Variables de entorno

| Variable | Dónde se lee (archivos) | Componente | Para qué |
|---|---|---|---|
| `APP_VARIANT` | app/app.config.js:2 (seteada en app/eas.json:12) | app (build) | Elegir la variante dev: nombre y bundle id `.dev` |
| `GOOGLE_SERVICES_JSON` | app/app.config.js:45 | app (build EAS, file env var) | Ruta al `google-services.json` (FCM para push en Android) |
| `EXPO_PUBLIC_SUPABASE_URL` | app/lib/supabase.ts:6 | app | URL del proyecto Supabase |
| `EXPO_PUBLIC_SUPABASE_ANON_KEY` | app/lib/supabase.ts:7 | app | Clave anon o publishable |
| `TZ` | app/lib/fecha.check.ts, app/lib/partidosEntrenador.check.ts | app (tests) | Forzar la zona horaria en los tests |
| `NEXT_PUBLIC_SUPABASE_URL` | web/lib/supabase.ts:3, web/lib/edgeFunction.ts:27, web/app/reset-password/page.tsx:25, web/app/tenis/_components/api.ts:19 | web | URL de Supabase y base para llamar Edge Functions |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | web/lib/supabase.ts:4, web/app/reset-password/page.tsx | web | Clave anon o publishable |
| `SUPABASE_URL` | supabase/functions/_shared/supabase-admin.ts, socios-pagos, login-dni, tenis-gestion; scripts: auditar-dni-vs-carga, import-socios-masivo, comparar-padron-servicios, import-jugadores-hockey, push-recordatorio-foto, reconciliar-servicios-socios, resetear-password-a-dni | edge (la inyecta Supabase) / script | URL del proyecto. Socios-pagos la usa además para la `notification_url` del webhook de Mercado Pago |
| `SUPABASE_ANON_KEY` | supabase/functions/login-dni, tenis-gestion | edge (inyectada) | Cliente con el JWT del usuario |
| `SUPABASE_SERVICE_ROLE_KEY` | supabase/functions/_shared/supabase-admin.ts, tenis-invitados; fallback en _shared/recupero-intentos.ts:43; scripts: aplicar-mails-recuperables, auditar-dni-vs-carga, backfill-totp-secrets, comparar-padron-servicios, import-jugadores-hockey, import-socios-masivo, mail-directorio-familiar, push-recordatorio-foto, reconciliar-servicios-socios, resetear-password-a-dni | edge (inyectada) / script | Cliente admin |
| `CRON_SECRET` | supabase/functions/socios-pagos, recordatorio-debito, recordatorio-deuda, recordatorio-eventos, aviso-inactividad-gimnasio, gimnasio-turnos-fijos, tenis-cron | edge (secret) | Validar el header `x-cron-secret` de las llamadas de pg_cron |
| `RESEND_API_KEY` | supabase/functions/_shared/email.ts:21, _shared/tenisNotificar.ts:284; scripts/mail-directorio-familiar.mjs:17 | edge / script | Envío de mails (Resend; también la API batch en tenis) |
| `CLUB_EMAIL_FROM` | supabase/functions/_shared/email.ts:22, _shared/tenisNotificar.ts:285; scripts/mail-directorio-familiar.mjs:18 | edge / script | Remitente de los mails. En multi-club hay que parametrizarlo por club |
| `MERCADOPAGO_ACCESS_TOKEN` | supabase/functions/socios-pagos | edge (secret) | Preferencias, pagos, customers y cards de Mercado Pago. En multi-club debe ser un token por club |
| `AWS_ACCESS_KEY_ID` | supabase/functions/admin-socios:157, 182 | edge (secret) | Rekognition (validar foto de rostro). Si falta, valida a mano |
| `AWS_SECRET_ACCESS_KEY` | supabase/functions/admin-socios:183 | edge (secret) | Ídem |
| `AWS_REGION` | supabase/functions/admin-socios:178 (default `us-east-1`) | edge (opcional) | Región de Rekognition |
| `TENIS_HMAC_KEY` | supabase/functions/tenis-invitados | edge (secret) | Firmar o verificar los tokens de confirmación de reservas de tenis |
| `RECUPERO_HMAC_KEY` | supabase/functions/tenis-invitados; login-dni (vía `claveHmacRecupero`, _shared/recupero-intentos.ts:43) | edge (secret, opcional; fallback a service role) | HMAC del rate-limit de recupero de contraseña |
| `FEATURE_LESIONES` | supabase/functions/notifications:149 | edge (flag) | Prender o apagar las notificaciones de lesiones (`'true'`) |

Notas:
- No hay un webhook secret de Mercado Pago (`x-signature`) en el código.
- Web no lee variables del lado servidor: no hay `process.env` fuera de `NEXT_PUBLIC_*`.
- Ningún componente lee una URL de sitio por env. El dominio `uncasapp.com` está hardcodeado (ver §1.3). Se recomienda agregar un `SITE_URL` (edge) y un `EXPO_PUBLIC_WEB_URL` (app).

### 9.2 Funciones deployadas con `--no-verify-jwt` (según comentarios en el código)

`aviso-inactividad-gimnasio`, `gimnasio-turnos-fijos`, `importar-deuda`, `login-dni`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `registro-tutor`, `socios-pagos`, `tenis-cron`, `tenis-invitados`.

`supabase/config.toml` no tiene bloques `[functions.*]`, así que `verify_jwt` no está versionado: depende del flag que se pase al deployar. Se recomienda declararlo en config.toml.

### 9.3 Jobs de pg_cron

Ningún `cron.schedule` se ejecuta en las migraciones: todos están **comentados** para correrlos a mano en el SQL Editor. Todos los que usan `net.http_post` embeben la URL con el ref de Uncas (`tlexvbattnzpmdftjsao`) y el placeholder `REEMPLAZAR_CON_CRON_SECRET`, no el secret real.

| Job | Schedule | Qué invoca | Definido en (migración) | Acción propuesta |
|---|---|---|---|---|
| `cobro-mensual-socios` | `0 9 * * *` (diario 09:00 UTC) | POST `…/functions/v1/socios-pagos?action=cobro-mensual` | 20260609000002_mp_card_fields.sql:36-46 | cambiar: placeholder `<PROJECT_REF>`. Según los docs, está registrado en la base de Uncas |
| `recordatorio-debito-automatico` | `0 10 * * *` (diario) | POST `…/functions/v1/recordatorio-debito` | 20260826000000_debito_automatico_recordatorio.sql:40-50 | cambiar: placeholder. Registrado en Uncas (`jobid=2` según historial.md:158) |
| `aviso-inactividad-gimnasio` | `0 13 * * 1` (lunes 13:00 UTC) | POST `…/functions/v1/aviso-inactividad-gimnasio` | 20261003000002_aviso_inactividad_gimnasio.sql:26-36 | cambiar: placeholder. Según odd/tasks, NO está registrado |
| `gimnasio-turnos-fijos` | `*/15 * * * *` | POST `…/functions/v1/gimnasio-turnos-fijos` | 20261007000000_gimnasio_turnos_fijos_auto.sql:574-584 | cambiar: placeholder. Registrarlo requiere confirmación |
| `recordatorio-deuda-mensual` | `0 13 22 * *` (día 22, 10:00 ART) | POST `…/functions/v1/recordatorio-deuda` | 20261011000001_recordatorios_deuda_envios.sql:65-75 | cambiar: placeholder |
| `pase-de-temporada` | `5 3 1 1 *` (1 de enero, 00:05 ART) | `SELECT pase_de_temporada();` (SQL local, sin URL ni secret) | 20261013000001_pase_temporada_y_mover_jugador.sql:291-295 | dejar. En multi-club hay que revisar que itere por club |
| `recordatorio-eventos` | `*/5 * * * *` | POST `…/functions/v1/recordatorio-eventos` | 20261026000000_recordatorio_eventos.sql:223-235 (incluye `cron.unschedule`) | cambiar: placeholder. Registrado en Uncas (CLAUDE.md:97) |
| `tenis-cron` | `*/5 * * * *` | POST `…/functions/v1/tenis-cron` | 20261112000000_reservas_tenis.sql:2770-2782 (incluye `cron.unschedule`) | cambiar: placeholder |

Recomendación: guardar la URL y el `CRON_SECRET` en Supabase Vault (`vault.decrypted_secrets`) y armar el `cron.schedule` en un script de bootstrap, en lugar de copiarlos a mano en cada job.

### 9.4 `supabase/config.toml` (stack local)

- `project_id = "rugby_app_gestion"` (línea 5): cambiar.
- `[auth] site_url = "http://127.0.0.1:3000"` (154) y `additional_redirect_urls = ["https://127.0.0.1:3000"]` (158). No incluyen el esquema de la app (`uncasrugby://`) ni `/reset-password`. Están desalineados con lo que usa cloud. Revisar.
- `jwt_expiry = 3600`, `enable_signup = true`, `[auth.email] enable_confirmations = false`, MFA TOTP deshabilitado, SMS y Apple deshabilitados.
- `[db] major_version = 17`, `[api] max_rows = 1000`, `[storage.s3_protocol] enabled = true`, `[edge_runtime] enabled = true`.
- No hay secciones `[functions.<nombre>]`, así que `verify_jwt` queda sin declarar (ver §9.2).

### 9.5 Vercel

- `web/vercel.json`: `{ "buildCommand": "next build --webpack", "framework": "nextjs" }`. Dejar.
- No hay carpeta `.vercel/` ni otra configuración de Vercel en el repo. Los proyectos, equipos y dominios solo figuran en docs (§1.3).

---

### Notas

- Las 7 migraciones con jobs de cron hardcodean el ref de Uncas, aunque sea en comentarios. Cualquiera que copie y pegue el bloque en la base nueva pegaría contra la base de producción de Uncas.
- Siete scripts tienen `process.env.SUPABASE_URL || <URL de Uncas>` y tres la tienen fija sin env. Si se corren con la service role key de El Vestuario, el pedido va a la URL de Uncas y falla. Lo peligroso es el caso inverso: un service role de Uncas quedaría operando sin que nadie lo note.
- El dominio sintético `@uncas.local` está duplicado en al menos 3 constantes independientes (tutores.ts, recupero-password.ts, parse-padron-socios.ts) y en checks inline. Conviene unificarlo antes del renombre.
- El UPDATE de la migración `20260821000001` apunta a un `numero_socio` concreto de Uncas (`'0012'`). En una base multi-club, `numero_socio` deja de ser único global.
- Las `back_urls` de Mercado Pago (`uncasrugby://…`) y las URLs de tenis y recupero viven en el código de las Edge Functions, no en env: hay que cambiarlas en el mismo bloque que el `scheme`.
- `.claude/context/historial.md` es la mayor concentración de datos de Uncas (34 hits de "uncas", ids de cuentas, mails personales). Conviene borrarlo entero en lugar de editarlo.
- No hay `android/` ni `ios/` nativos: es managed workflow, así que no hay intent filters ni associated domains fuera de `app.config.js`, que tampoco declara `associatedDomains` ni `intentFilters`.
