# Tasks: Base multi-tenant

Orden pensado para implementar sin dejar huecos de aislamiento: primero el harness de tests (para ver RED), después el schema, la RLS, las funciones, las Edge Functions y por último la app y la web. Las tareas marcadas **[depende de #5]** esperan la decisión de identidad multi-club (`design.md` §5); el resto se implementa con la forma A/C de `get_club_id()` (`profiles.club_id`) y sólo se reescribe esa pieza si se elige B. Referencias: `design.md` (§), `politicas-afectadas.md` (Anexo A), `funciones-afectadas.md` (Anexo B).

## 0. Decisiones previas

- [ ] 0.1 Decidir la alternativa de identidad multi-club A / B / C (`design.md` §5) — **decisión del usuario**
- [ ] 0.2 Decidir términos y condiciones por club o de plataforma (`design.md` §11.2)
- [ ] 0.3 Confirmar protocolos de lesión como catálogo de plataforma (`design.md` §11.3)
- [ ] 0.4 Confirmar el reparto de roles por plan y el catálogo de módulos (`design.md` §4.2)
- [ ] 0.5 Confirmar formato de URL pública por club (`/c/<slug>/…`)

## 1. Harness de tests de aislamiento (RED primero)

- [ ] 1.1 Habilitar pgTAP en la base local y crear `supabase/tests/database/` para `supabase test db`
- [ ] 1.2 Helpers de test: `tests.autenticar_como(rol, slug)`, `tests.club(slug)`, `tests.filas_de_otro_club(tabla, slug)`
- [ ] 1.3 Fixture de dos clubes (`demo`, `demo-b`) con un usuario por rol (15) y una fila por tabla con `club_id`
- [ ] 1.4 Test estructural: toda tabla de negocio tiene `club_id` salvo la lista blanca (6 plataforma + 2 derivadas) — debe fallar hoy
- [ ] 1.5 Test estructural: toda tabla con `club_id` tiene `*_aislamiento_club` RESTRICTIVE y el trigger `impedir_cambio_club_id`
- [ ] 1.6 Tests de lectura por tabla y rol generados desde el catálogo (A no ve B)
- [ ] 1.7 Tests de escritura: insert/update/delete cruzados fallan; cambiar `club_id` falla
- [ ] 1.8 Job de CI que levanta el stack local y corre `supabase test db`

## 2. Schema de tenancy

- [ ] 2.1 Tablas `clubs`, `club_parametros`, `club_branding`, `deportes`, `club_deportes`, `club_contadores`, `plataforma_admins` con su RLS (`design.md` §1.1)
- [ ] 2.2 `clubs_config_valida(jsonb)` y CHECK sobre `clubs.config`
- [ ] 2.3 `get_club_id()` (forma A/C) y `es_superadmin()`; RPC `club_publico(slug)`
- [ ] 2.4 `club_id NOT NULL DEFAULT get_club_id()` en las 35 tablas raíz (`design.md` §1.2)
- [ ] 2.5 `club_id NOT NULL` + trigger `asignar_club_id_desde_padre()` + FK compuestas en las 30 tablas hijo
- [ ] 2.6 Unicidades `(club_id, id)` en los padres y FK compuestas entre tablas raíz
- [ ] 2.7 Índices `club_id` y compuestos de `design.md` §1.3; revisar con `EXPLAIN` las consultas reales con dos clubes
- [ ] 2.8 Las 10 unicidades seguras de `design.md` §1.4 pasan a `(club_id, …)` (incluye el EXCLUDE de `gimnasio_franjas`)
- [ ] 2.9 Singletons: PK `club_id` en `gimnasio_config`, `division_automatica_config`, `tenis_config`; `(club_id, dia_semana)` en `tenis_horarios`
- [ ] 2.10 `socios.numero_socio` numerado por `club_contadores` (quitar `socios_numero_seq`)
- [ ] 2.11 CHECK de deportes → FK a `deportes` + validación contra `club_deportes`; quitar default `'rugby'`
- [ ] 2.12 Unicidades de `terminos_versiones` según 0.2
- [ ] 2.13 **[depende de #5]** `profiles`: `club_id` (A/C) o `club_membresias` (B/C); `profiles_dni_unique`, `socios_profile_id_key`, `solicitudes_baja_una_pendiente_por_perfil`

## 3. RLS y Storage

- [ ] 3.1 Política RESTRICTIVE `<tabla>_aislamiento_club` en las 65 tablas con `club_id` (cubre las 291 políticas de `public`, Anexo A)
- [ ] 3.2 Políticas de escritura de las 4 tablas de plataforma a `es_superadmin()`; las 2 políticas que leen `profiles` directo pasan al helper
- [ ] 3.3 Bucket `fichajes`: políticas nuevas por club y rol (hallazgo de seguridad)
- [ ] 3.4 Restrictiva de `storage.objects` por prefijo `<club_id>/` y reescritura de las 30 políticas de Storage (chequeos a `foldername[2]`, Anexo A.2)
- [ ] 3.5 `socios-fotos` y `protocolos`: cerrar el SELECT abierto a todo `authenticated`
- [ ] 3.6 Bucket `club-branding` con sus políticas
- [ ] 3.7 Tests de Storage del harness (lectura, subida y URL firmada cruzadas fallan)
- [ ] 3.8 Revisar las 9 políticas `USING (true)` dentro del club y anotar las que piden restricción por rol (cambio aparte)

## 4. Funciones SQL y triggers

- [ ] 4.1 Confirmar la clasificación U/S del Anexo B leyendo cada invocación (Edge Functions, crons, app, web)
- [ ] 4.2 Helpers de rol club-aware (13 HR, `design.md` §2.4) — forma A/C
- [ ] 4.3 Trigger genérico `impedir_cambio_club_id()` en las 65 tablas
- [ ] 4.4 Los 6 guards rechazan cambiar `club_id` antes de eximir `auth.uid() IS NULL`
- [ ] 4.5 Los 12 triggers TG copian `club_id` de `NEW`
- [ ] 4.6 Funciones S (29): `p_club_id` obligatorio, coherencia con `get_club_id()` si hay usuario, `REVOKE EXECUTE` donde sólo llama `service_role`
- [ ] 4.7 Funciones U de gimnasio, divisiones, eventos financieros, noticias, agenda y socios (no tenis): filtro `v_club`
- [ ] 4.8 Funciones U de tenis (`tenis_*`): filtro `v_club` y validación de ids
- [ ] 4.9 Tests de RPC: cada función U con ids de otro club falla o devuelve vacío
- [ ] 4.10 **[depende de #5]** `get_rol()`, `get_socio_id()` e `impedir_borrar_profile_de_socio` en la forma final

## 5. Edge Functions y crons

- [ ] 5.1 `_shared/club-scope.ts`: `resolveClubFromUser`, `resolveClubFromSlug`, `forEachClub`, `requireModulo`, `scoped()`, `plataforma`
- [ ] 5.2 `scripts/check-club-scope.ts` y su job de CI; listas `TablaConClub` / `RpcConClub` generadas desde la base
- [ ] 5.3 Migrar funciones JWT: `admin-socios`, `admin-usuarios`, `gimnasio-turnos`, `gimnasio-turnos-admin`, `importar-deuda`, `importar-servicios`, `notifications`, `socios-qr`, `tenis-gestion`
- [ ] 5.4 Migrar crons: `aviso-inactividad-gimnasio`, `gimnasio-turnos-fijos`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `tenis-cron` (con `forEachClub`)
- [ ] 5.5 Migrar `tenis-invitados` (slug en la URL + token → club) y paths `<club_id>/<reserva_id>/…`
- [ ] 5.6 `socios-pagos`: club por JWT y por `external_reference` del webhook; token MP por club desde Vault
- [ ] 5.7 `_shared`: `recordatorio-deuda.ts`, `tenisNotificar.ts`, `tutores.ts` con `clubId` obligatorio; `tenis_config` por club en vez de `maybeSingle()` global
- [ ] 5.8 Reprogramar crons con fecha local por club (`recordatorio-deuda-mensual` y `pase-de-temporada` diarios)
- [ ] 5.9 Dar de baja el job obsoleto `cobro-mensual-socios`
- [ ] 5.10 Tests Deno por función con los dos clubes del fixture
- [ ] 5.11 **[depende de #5]** `login-dni`, `registro-tutor`, `importar-socios` (alta de cuentas y mail sintético), `actualizar-mi-mail`

## 6. Planes y módulos

- [ ] 6.1 Tablas `planes`, `modulos`, `plan_modulos`, `club_modulos` con el catálogo de `design.md` §4.2
- [ ] 6.2 `club_tiene_modulo()` (con `requiere` y `disponible`) y RPC `mis_modulos()`
- [ ] 6.3 Restrictivas `<tabla>_modulo` en las tablas de módulos con políticas
- [ ] 6.4 Chequeo de módulo al inicio de las funciones `tenis_*` y `gimnasio_*`
- [ ] 6.5 `requireModulo` en las Edge Functions y crons por módulo; `FEATURE_LESIONES` → `club_tiene_modulo('lesiones')`
- [ ] 6.6 Roles permitidos por módulo en `admin-usuarios` y `guard_profile_role_update`
- [ ] 6.7 Tests: módulo apagado ⇒ tablas, RPC y Edge Functions rechazan; módulo prendido ⇒ funcionan

## 7. Configuración por club

- [ ] 7.1 Columnas nuevas: `categorias_socio.exenta`, `beca_deporte`, `es_cliente_gimnasio`; `servicios_opcionales.deporte`, `tipo`
- [ ] 7.2 Reemplazar los valores hardcodeados de `design.md` §7.3 en SQL (categorías, servicios, zona horaria, UTC−3, edad 13, días 20/3)
- [ ] 7.3 Reemplazar los hardcodeados en Edge Functions (día 22, 20 días, `servicio-por-rol.ts`, `accesosRango.ts`, `tenisReglas.ts`)
- [ ] 7.4 Quitar el default `club.demo.tenis` de `tenis_config.alias_pago`
- [ ] 7.5 Secrets por club en Vault (`MERCADOPAGO_ACCESS_TOKEN`, `CLUB_EMAIL_FROM`)
- [ ] 7.6 Eliminar `supabase/functions/_shared/club.ts` y pasar sus usos a `ClubCtx` + constantes de plataforma

## 8. Super-admin y onboarding

- [ ] 8.1 Edge Function `plataforma-admin` (JWT + `es_superadmin()`) y `plataforma_auditoria`
- [ ] 8.2 `crear_club(...)` transaccional: clubs, parámetros, branding, deportes, módulos, singletons, catálogos iniciales, contadores
- [ ] 8.3 **[depende de #5]** Alta del primer admin del club (invitación por mail)
- [ ] 8.4 Parser `_shared/parse-padron-generico.ts` + plantilla CSV; `clubs.config.integraciones.padron` elige genérico o NUVIX
- [ ] 8.5 Desactivar un club (`activo = false`): `get_club_id()` NULL y crons lo saltean
- [ ] 8.6 Panel web `(plataforma)`
- [ ] 8.7 Seed con dos clubes (`demo`, `demo-b`)
- [ ] 8.8 Auto-registro de socios (`solicitudes_alta` + `alta-socio`), si 11.5 lo incluye

## 9. App y web

- [ ] 9.1 `ClubContext` en la app (carga `clubs`, `club_branding`, `mis_modulos()`; caché en AsyncStorage por `club_id`)
- [ ] 9.2 Reemplazar `app/config/club.ts` por constantes de plataforma + `ClubContext`
- [ ] 9.3 Reemplazar `FEATURES` de la app por `useModulo()`
- [ ] 9.4 Paths de Storage con `<club_id>/` en `useSobre.ts`, `useFichajes.ts`, `useProtocolos.ts` y subida de noticias
- [ ] 9.5 Web: club y módulos resueltos en el layout; reemplazar `web/config/club.ts` y `web/lib/features.ts`
- [ ] 9.6 Web: paths de Storage en beneficios y noticias; URL pública de tenis invitados con slug
- [ ] 9.7 **[depende de #5]** Login por DNI con club (A) o selector de club activo (B/C) en app y web
- [ ] 9.8 **[depende de #5]** Pushes con `club_id` y apertura del club correcto (B/C)

## 10. Cierre

- [ ] 10.1 Suite completa de aislamiento en verde (tablas, Storage, RPC, Edge Functions)
- [ ] 10.2 `scripts/check-club-scope.ts` en verde sobre las 21 funciones
- [ ] 10.3 Actualizar `docs/SETUP_INFRA.md` (crons, Vault, alta de club) y `CLAUDE.md` (multi-tenant)
- [ ] 10.4 Pasar los specs de esta change a `openspec/specs/` al archivar
