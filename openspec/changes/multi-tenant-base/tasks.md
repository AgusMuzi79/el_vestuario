# Tasks: Base multi-tenant

Orden pensado para implementar sin dejar huecos de aislamiento: primero el harness de tests (para ver RED), después el schema, la identidad, la RLS, las funciones, las Edge Functions y por último la app y la web. Las decisiones de producto ya están tomadas (`design.md` §11.1): no hay tareas bloqueadas por decisión. Referencias: `design.md` (§), `politicas-afectadas.md` (Anexo A), `funciones-afectadas.md` (Anexo B).

## 0. Decisiones

Tomadas el 2026-11-28 (`design.md` §11.1): identidad B, T&C sólo de plataforma, lesiones fuera de alcance, roles base con `lector` + puestos, auto-registro posterior, URL `elvestuario.com/c/<slug>` con dominio propio como extra.

- [ ] 0.1 Confirmar `tutor` y `admin` del club como roles base (`design.md` §11.2, 1)
- [ ] 0.2 Responder las preguntas abiertas restantes de `design.md` §11.2 (corrección de datos personales, puesto del lector, pushes con varios clubes) antes de las tareas que las usan (5.3, 6.7, 5.5)

## 1. Harness de tests de aislamiento (RED primero)

- [ ] 1.1 Habilitar pgTAP en la base local y crear `supabase/tests/database/` para `supabase test db`
- [ ] 1.2 Helpers de test: `tests.autenticar_como(rol, slug)` (crea sesión y fija el club activo), `tests.club(slug)`, `tests.filas_de_otro_club(tabla, slug)`
- [ ] 1.3 Fixture de dos clubes (`demo`, `demo-b`) con un usuario por rol base (9, un lector por modo de puesto), una fila por tabla con `club_id`, una persona con membresía en los dos clubes y un tutor con un menor en cada club
- [ ] 1.4 Test estructural: toda tabla de negocio tiene `club_id` salvo la lista blanca (3 globales por persona, 1 derivada, 3 de plataforma, 6 de lesiones fuera de alcance) — debe fallar hoy
- [ ] 1.5 Test estructural: toda tabla con `club_id` tiene `*_aislamiento_club` RESTRICTIVE y el trigger `impedir_cambio_club_id`; las 6 tablas de lesiones tienen la restrictiva de módulo
- [ ] 1.6 Tests de lectura por tabla y rol generados desde el catálogo (A no ve B)
- [ ] 1.7 Tests de escritura: insert/update/delete cruzados fallan; cambiar `club_id` falla
- [ ] 1.8 Tests de identidad B: persona en dos clubes ve cada club aislado; dos sesiones con clubes activos distintos no se pisan; membresía desactivada corta el acceso en la sentencia siguiente; staff de A no ve el perfil de una persona sólo de B
- [ ] 1.9 Job de CI que levanta el stack local y corre `supabase test db`

## 2. Schema de tenancy e identidad

- [ ] 2.1 Tablas `clubs`, `club_parametros`, `club_branding`, `deportes`, `club_deportes`, `club_contadores`, `plataforma_admins` con su RLS (`design.md` §1.1)
- [ ] 2.2 `clubs_config_valida(jsonb)` y CHECK sobre `clubs.config`
- [ ] 2.3 Verificar que los access tokens de Supabase Auth traen el claim `session_id` y que llega a PostgREST, Realtime y Storage (`design.md` §2.2)
- [ ] 2.4 `club_membresias` (UNIQUE `(user_id, club_id)`, CHECK de roles base, `puesto_id` obligatorio para `lector`) y migrar a ella `rol`, `roles`, `divisiones`, `deporte` de `profiles` (`design.md` §5.2)
- [ ] 2.5 `sesiones_club`, `profiles.ultimo_club_id` y limpieza de sesiones vencidas
- [ ] 2.6 `get_club_id()` (club activo por sesión + membresía activa + club activo), `ctx()`, `es_superadmin()`, `es_miembro_del_club_activo()`; RPC `cambiar_club_activo()`, `mis_clubes()`, `club_publico(slug)`
- [ ] 2.7 `puestos_acceso` y `accesos.puesto_id` (reemplaza `punto`) con FK compuesta (`design.md` §4.5)
- [ ] 2.8 `club_id NOT NULL DEFAULT get_club_id()` en las 32 tablas raíz (`design.md` §1.2)
- [ ] 2.9 `club_id NOT NULL` + trigger `asignar_club_id_desde_padre()` + FK compuestas en las 28 tablas hijo
- [ ] 2.10 Unicidades `(club_id, id)` en los padres y FK compuestas entre tablas raíz
- [ ] 2.11 Índices `club_id` y compuestos de `design.md` §1.3; revisar con `EXPLAIN` las consultas reales con dos clubes
- [ ] 2.12 Unicidades de `design.md` §1.4: las 10 seguras a `(club_id, …)` (incluye el EXCLUDE de `gimnasio_franjas`), `socios_profile_id_key` y `solicitudes_baja_una_pendiente_por_perfil` a `(club_id, profile_id)`; `profiles_dni_unique` y las de `terminos_versiones` quedan globales
- [ ] 2.13 Singletons: PK `club_id` en `gimnasio_config`, `division_automatica_config`, `tenis_config`; `(club_id, dia_semana)` en `tenis_horarios`
- [ ] 2.14 `socios.numero_socio` numerado por `club_contadores` (quitar `socios_numero_seq`)
- [ ] 2.15 CHECK de deportes → FK a `deportes` + validación contra `club_deportes`; quitar default `'rugby'`
- [ ] 2.16 `terminos_versiones` y `terminos_aceptaciones` como tablas de plataforma / por persona (sin `club_id`)

## 3. RLS y Storage

- [ ] 3.1 Política RESTRICTIVE `<tabla>_aislamiento_club` en las 60 tablas con `club_id` y en `club_membresias` / `puestos_acceso` (cubre las 242 políticas R del Anexo A)
- [ ] 3.2 `profiles`: restrictiva `profiles_visibles_en_club`; reemplazar las 4 políticas de UPDATE/DELETE de staff por políticas sobre `club_membresias`; `push_tokens` y `terminos_aceptaciones` acotadas por `es_miembro_del_club_activo()` (mecanismo G)
- [ ] 3.3 `terminos_versiones_write_admin` y escritura en `legales/plataforma/…` a `es_superadmin()`; las 2 políticas que leen `profiles` directo pasan al helper
- [ ] 3.4 Quitar `porteria` de las listas de rol (`gimnasio_staff_select_*`, `profiles_select_secretaria`); dejar documentadas las 20 políticas X sin efecto
- [ ] 3.5 Bucket `fichajes`: políticas nuevas por club y rol (hallazgo de seguridad)
- [ ] 3.6 Restrictiva de `storage.objects` por prefijo `<club_id>/` y reescritura de las políticas de Storage de los buckets de club (chequeos a `foldername[2]`, Anexo A.2)
- [ ] 3.7 `socios-fotos`: cerrar el SELECT abierto a todo `authenticated`
- [ ] 3.8 Bucket `club-branding` con sus políticas
- [ ] 3.9 Tests de Storage del harness (lectura, subida y URL firmada cruzadas fallan)
- [ ] 3.10 Revisar las políticas `USING (true)` dentro del club y anotar las que piden restricción por rol (cambio aparte)

## 4. Funciones SQL y triggers

- [ ] 4.1 Confirmar la clasificación U/S del Anexo B leyendo cada invocación (Edge Functions, crons, app, web)
- [ ] 4.2 Helpers de rol (13 HR, `design.md` §2.4) leyendo `ctx()`: `get_rol()`, `get_socio_id()` por `(club_id, profile_id)`, divisiones, deportes, tenis y `tutor_menores_ids()` por club activo
- [ ] 4.3 `es_canchero()` / `tenis_perfil_staff()` como lector con puesto del módulo `tenis`; `tiene_rol_beneficios()` devuelve falso (rol extra)
- [ ] 4.4 Trigger genérico `impedir_cambio_club_id()` en las 60 tablas
- [ ] 4.5 Los guards rechazan cambiar `club_id` antes de eximir `auth.uid() IS NULL`
- [ ] 4.6 `guard_membresia_update()` en `club_membresias` (reemplaza `guard_profile_role_update`): roles base, roles por módulo, sin auto-asignación, `lector` con puesto del mismo club
- [ ] 4.7 Los triggers TG copian `club_id` de `NEW`; `sync_profile_dni` pasa a validar el DNI de la persona; `impedir_borrar_profile_de_socio` mira socios en cualquier club
- [ ] 4.8 Funciones S (29): `p_club_id` obligatorio, coherencia con `get_club_id()` si hay usuario, `REVOKE EXECUTE` donde sólo llama `service_role`
- [ ] 4.9 Funciones U de gimnasio, divisiones, eventos financieros, noticias, agenda y socios (no tenis): filtro `v_club`
- [ ] 4.10 Funciones U de tenis (`tenis_*`): filtro `v_club` y validación de ids; `tenis_checkin` con `puesto_id`
- [ ] 4.11 `gimnasio_procesar_faltas` lee accesos de puestos del módulo `gimnasio`
- [ ] 4.12 Tests de RPC: cada función U con ids de otro club falla o devuelve vacío; `cambiar_club_activo()` a un club sin membresía falla

## 5. Edge Functions y crons

- [ ] 5.1 `_shared/club-scope.ts`: `resolveClubFromUser` (club activo de la sesión + membresía), `resolveClubFromSlug`, `forEachClub`, `requireModulo`, `scoped()`, `plataforma`
- [ ] 5.2 `scripts/check-club-scope.ts` y su job de CI; listas `TablaConClub` / `RpcConClub` generadas desde la base
- [ ] 5.3 Migrar funciones JWT: `admin-socios`, `gimnasio-turnos`, `gimnasio-turnos-admin`, `importar-deuda`, `importar-servicios`, `tenis-gestion`
- [ ] 5.4 `socios-qr`: validación por puesto (`puestos_acceso`) en vez de `servicio-por-rol.ts`; registro con `puesto_id`
- [ ] 5.5 `notifications`: destinatarios por membresía activa del club y `data.club_id` en cada push
- [ ] 5.6 Migrar crons: `aviso-inactividad-gimnasio`, `gimnasio-turnos-fijos`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `tenis-cron` (con `forEachClub`); pushes con `club_id`
- [ ] 5.7 Migrar `tenis-invitados` (slug en la URL + token → club) y paths `<club_id>/<reserva_id>/…`
- [ ] 5.8 `socios-pagos`: club por JWT y por `external_reference` del webhook; token MP por club desde Vault
- [ ] 5.9 `_shared`: `recordatorio-deuda.ts`, `tenisNotificar.ts`, `tutores.ts` con `clubId` obligatorio; `tenis_config` por club en vez de `maybeSingle()` global
- [ ] 5.10 Reprogramar crons con fecha local por club (`recordatorio-deuda-mensual` y `pase-de-temporada` diarios)
- [ ] 5.11 Dar de baja el job obsoleto `cobro-mensual-socios`
- [ ] 5.12 `login-dni` sin club (DNI → persona) y respuesta independiente de la cantidad de clubes; `actualizar-mi-mail` sobre la persona global con sintéticos `u-<uuid>@<dominio>`
- [ ] 5.13 `admin-usuarios`: alta = crear o reutilizar persona + membresía; cambio de roles y baja sobre la membresía; roles base por plan
- [ ] 5.14 `importar-socios`: persona existente por DNI ⇒ membresía + socio en el club; persona nueva con mail real libre o sintético `u-<uuid>`; reporte sin revelar pertenencias
- [ ] 5.15 `registro-tutor`: menor buscado en el club del slug; tutor existente inicia sesión y recibe membresía `tutor`; `tutores_menores.club_id`
- [ ] 5.16 Tests Deno por función con los dos clubes del fixture (incluye la persona en dos clubes)

## 6. Planes, módulos y roles

- [ ] 6.1 Tablas `planes`, `modulos`, `plan_modulos`, `club_modulos` con el catálogo de `design.md` §4.2 (incluye `dominio_propio` y `lesiones` con `disponible = false`)
- [ ] 6.2 `club_tiene_modulo()` (con `requiere` y `disponible`) y RPC `mis_modulos()`
- [ ] 6.3 Restrictivas `<tabla>_modulo` en las tablas de módulos con políticas, y como única restrictiva en las 6 tablas de lesiones y el bucket `protocolos`
- [ ] 6.4 Chequeo de módulo al inicio de las funciones `tenis_*` y `gimnasio_*`
- [ ] 6.5 `requireModulo` en las Edge Functions y crons por módulo; `FEATURE_LESIONES` → `club_tiene_modulo('lesiones')`
- [ ] 6.6 Roles base y roles permitidos por plan/módulo en `admin-usuarios` y `guard_membresia_update` (`design.md` §4.5)
- [ ] 6.7 ABM de `puestos_acceso` para `admin` (app o web) y asignación de puesto a membresías `lector`
- [ ] 6.8 Tests: módulo apagado ⇒ tablas, RPC y Edge Functions rechazan; módulo prendido ⇒ funcionan; `lesiones` cerrado para todo club

## 7. Configuración por club

- [ ] 7.1 Columnas nuevas: `categorias_socio.exenta`, `beca_deporte`, `es_cliente_gimnasio`; `servicios_opcionales.deporte`, `tipo`
- [ ] 7.2 Reemplazar los valores hardcodeados de `design.md` §7.3 en SQL (categorías, servicios, zona horaria, UTC−3, edad 13, días 20/3)
- [ ] 7.3 Reemplazar los hardcodeados en Edge Functions (día 22, 20 días, `servicio-por-rol.ts`, `accesosRango.ts`, `tenisReglas.ts`)
- [ ] 7.4 Quitar el default `club.demo.tenis` de `tenis_config.alias_pago`
- [ ] 7.5 Secrets por club en Vault (`MERCADOPAGO_ACCESS_TOKEN`, `CLUB_EMAIL_FROM`)
- [ ] 7.6 Eliminar `supabase/functions/_shared/club.ts` y pasar sus usos a `ClubCtx` + constantes de plataforma

## 8. Super-admin, onboarding y URL por club

- [ ] 8.1 Edge Function `plataforma-admin` (JWT + `es_superadmin()`) y `plataforma_auditoria`
- [ ] 8.2 `crear_club(...)` transaccional: clubs, parámetros, branding, deportes, módulos, singletons, catálogos iniciales, puesto inicial, contadores
- [ ] 8.3 Alta del primer admin: persona existente por mail/DNI ⇒ membresía `admin`; si no, invitación por mail + persona + membresía
- [ ] 8.4 Publicación de versiones de T&C de plataforma por el super-admin y aceptación por persona al primer ingreso
- [ ] 8.5 Parser `_shared/parse-padron-generico.ts` + plantilla CSV; `clubs.config.integraciones.padron` elige genérico o NUVIX
- [ ] 8.6 Desactivar un club (`activo = false`): `get_club_id()` NULL y crons lo saltean
- [ ] 8.7 Panel web `(plataforma)` en `elvestuario.com/plataforma`
- [ ] 8.8 `club_dominios`, RPC `club_por_dominio(host)` y alta de dominio en Vercel desde `plataforma-admin` (extra `dominio_propio`)
- [ ] 8.9 Seed con dos clubes (`demo`, `demo-b`), persona en ambos y tutor con un menor en cada uno

## 9. App y web

- [ ] 9.1 `ClubContext` en la app (club activo, `clubs`, `club_branding`, `mis_modulos()`; caché en AsyncStorage por `club_id`)
- [ ] 9.2 Reemplazar `app/config/club.ts` por constantes de plataforma + `ClubContext`
- [ ] 9.3 Reemplazar `FEATURES` de la app por `useModulo()`
- [ ] 9.4 Paths de Storage con `<club_id>/` en `useSobre.ts`, `useFichajes.ts` y subida de noticias
- [ ] 9.5 Web: segmento `app/c/[slug]/…` con los route groups actuales; club y módulos resueltos en el layout; reemplazar `web/config/club.ts` y `web/lib/features.ts`
- [ ] 9.6 Web: `proxy.ts` que resuelve dominios propios por host y reescribe a `/c/<slug>/…`; Server Actions comparan el club de la URL con el club activo
- [ ] 9.7 Web: paths de Storage en beneficios y noticias; URL pública de tenis invitados con slug
- [ ] 9.8 Login por DNI y selector de club activo en Mi perfil (app y web): último club, único club o selector; cambio sin re-login con recarga de cachés y re-suscripción de Realtime
- [ ] 9.9 Pushes con `club_id`: al tocar uno de otro club, cambiar de club antes de navegar
- [ ] 9.10 Deep links `elvestuario://c/<slug>/…` y universal links / app links sobre `https://elvestuario.com/c/<slug>/…` (`apple-app-site-association`, `assetlinks.json`)
- [ ] 9.11 Carnet: el de la membresía del club activo; lector con el modo de cámara de su puesto

## 10. Cierre

- [ ] 10.1 Suite completa de aislamiento en verde (tablas, Storage, RPC, Edge Functions, identidad B)
- [ ] 10.2 `scripts/check-club-scope.ts` en verde sobre las 21 funciones
- [ ] 10.3 Actualizar `docs/SETUP_INFRA.md` (crons, Vault, alta de club, dominios propios en Vercel y en las URLs de redirección de Auth) y `CLAUDE.md` (multi-tenant, roles base)
- [ ] 10.4 Pasar los specs de esta change a `openspec/specs/` al archivar

## Fuera de alcance (changes posteriores)

- Auto-registro de socios con aprobación (`solicitudes_alta`, Edge Function `alta-socio`).
- Módulo lesiones por club (`club_id` en sus 6 tablas, protocolos como catálogo, corrección de `protocolos_storage_select`).
- Roles extra (`colaborador`, `porteria`, `canchero`, `buffet`, `pileta`, `beneficios`, `cliente_gimnasio`) y módulo de promociones.
