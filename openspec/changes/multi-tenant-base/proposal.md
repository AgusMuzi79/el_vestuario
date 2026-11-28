# Proposal: Base multi-tenant de El Vestuario

> Cambio `multi-tenant-base` (Fase 4). **Sólo diseño**: no incluye código, migraciones ni cambios fuera de esta carpeta. El inventario de partida está en [`inventario.md`](inventario.md); el diseño en [`design.md`](design.md); los anexos completos en [`politicas-afectadas.md`](politicas-afectadas.md) (321 políticas) y [`funciones-afectadas.md`](funciones-afectadas.md) (176 funciones).

## Problema

El Vestuario es un SaaS para clubes deportivos, pero el código heredado es de un solo club:

1. **Ninguna de las 73 tablas tiene columna de tenant.** Las 321 políticas RLS filtran por rol (`get_rol()` en 277), nunca por club. Dos clubes en la misma base se verían entre sí.
2. **150 funciones SECURITY DEFINER saltan la RLS** y las 21 Edge Functions usan `service_role`: aunque la RLS filtre por club, estas rutas no quedan protegidas si no filtran a mano.
3. **Los datos del club están en código**: `CLUB_CONFIG` en tres archivos espejados (13 claves), flags globales (`FEATURES.lesiones`, `FEATURES.tenis`, `FEATURES.turneroGimnasio`, secret `FEATURE_LESIONES`) y valores fijos en SQL (categorías `Vitalicio`/`Becado …`/`Cliente Gimnasio`, servicios por nombre, zona horaria, días 20/22, edad 13).
4. **Unicidades globales** (`socios_dni_key`, `socios_numero_socio_key`, `tenis_canchas_nombre_key`, la secuencia `socios_numero_seq`, cinco tablas singleton de configuración) impiden que dos clubes convivan.
5. **No hay planes**: los módulos se prenden para todos o para nadie; el producto define planes Socio / Gestión / Club completo, extras (Control de acceso, Personalización) y módulos opcionales (tenis, gimnasio, beneficios, lesiones).
6. **No hay forma de dar de alta un club** (super-admin, onboarding, carga de padrón genérica).

## Solución (resumen)

- Tabla `clubs` (+ `club_branding`, `club_modulos`) y `club_id NOT NULL` en todas las tablas de negocio, con FK, índices y unicidades `(club_id, …)`; las singleton pasan a una fila por club.
- Helper `get_club_id()` (leído de `profiles`, o de la membresía activa según la decisión de identidad) y **una política RESTRICTIVE de aislamiento por tabla** que se suma a las 321 políticas existentes; helpers de rol club-aware; estrategia explícita por cada función DEFINER; trigger que impide cambiar `club_id`.
- Storage con prefijo `<club_id>/` en los 8 buckets y políticas por prefijo.
- Edge Functions: helper `_shared/club-scope.ts` (`resolveClub*`, cliente acotado `scoped()`) y un chequeo estático que falla si una consulta con `service_role` no pasa por el filtro de club.
- Planes y módulos en base de datos (`planes`, `modulos`, `plan_modulos`, `club_modulos`) con enforcement en RLS/funciones y gating en app/web con caché local.
- Super-admin de plataforma fuera de la RLS de clubes y flujo de alta de club con padrón por CSV genérico o auto-registro con aprobación.
- Migración de `CLUB_CONFIG`, flags y valores hardcodeados a `clubs` / `clubs.config` / `club_branding` / `club_modulos` / catálogos por club.
- Suite de aislamiento (pgTAP con `supabase test db`): un usuario del club A no ve nada del club B en ninguna tabla ni bucket.

## Decisión pendiente del usuario

**Socio de más de un club** (`design.md` §5): (A) una cuenta por club, (B) identidad global + membresías por club con cambio de club activo, (C) híbrido. El diseño separa lo que es igual en las tres de lo que depende de la elección; las tareas dependientes están marcadas en `tasks.md`.

## Capabilities

| Capability | Spec |
|---|---|
| `tenancy` | [`specs/tenancy/spec.md`](specs/tenancy/spec.md) — clubs, `club_id`, `get_club_id()`, unicidades, configuración por club |
| `rls-aislamiento` | [`specs/rls-aislamiento/spec.md`](specs/rls-aislamiento/spec.md) — políticas, funciones DEFINER, triggers, tests de aislamiento |
| `storage-por-club` | [`specs/storage-por-club/spec.md`](specs/storage-por-club/spec.md) — prefijo `<club_id>/` y políticas de Storage |
| `edge-functions-club-scope` | [`specs/edge-functions-club-scope/spec.md`](specs/edge-functions-club-scope/spec.md) — resolución del club y filtro manual con `service_role` |
| `planes-modulos` | [`specs/planes-modulos/spec.md`](specs/planes-modulos/spec.md) — planes, módulos, extras, overrides y gating |
| `onboarding-club` | [`specs/onboarding-club/spec.md`](specs/onboarding-club/spec.md) — super-admin, alta de club, padrón, club demo |
| `identidad-multi-club` | [`specs/identidad-multi-club/spec.md`](specs/identidad-multi-club/spec.md) — requisitos comunes a las tres alternativas de identidad |

## Impacto

- **Base de datos**: las 73 tablas (65 con `club_id` directo o copiado del padre —`profiles` incluida, salvo que la decisión de identidad la vuelva global—; 2 derivadas por FK; 6 de plataforma), 321 políticas cubiertas, 150 funciones DEFINER revisadas, 51 triggers (6 guards + 26 de propagación/lógica revisados), 16 restricciones de unicidad reescritas o a decidir.
- **Edge Functions**: las 21, más `_shared` (`supabase-admin.ts`, `club.ts`, `recordatorio-deuda.ts`, `tenisNotificar.ts`, `tutores.ts`, `parse-padron-*.ts`, `email.ts`, `tenisReglas.ts`, `recupero-password.ts`).
- **App y web**: reemplazo de `CLUB_CONFIG` y `FEATURES` por datos del club; paths de Storage; login por DNI.
- **Operación**: 8 jobs de cron (1 obsoleto) iteran clubes; secrets por club (`MERCADOPAGO_ACCESS_TOKEN`, `CLUB_EMAIL_FROM`) pasan a almacenamiento por club.

## No objetivos

- Design system **Pizarra** (sólo se deja `club_branding` como dato).
- Facturación del SaaS a los clubes (cobro de planes y extras).
- Rediseño de Mercado Pago o de la integración bancaria (sólo se resuelve de qué club es cada pago/token).
- Unificar `porteria`/`canchero`/`buffet`/`pileta` en un rol `lector` (se menciona como relación con el extra Control de acceso, pero no se decide acá).
- Decidir si el módulo lesiones se borra.

## Riesgos principales

- Una sola ruta `service_role` o DEFINER sin filtro expone datos de otro club: se mitiga con `scoped()`, el chequeo estático, `p_club_id` obligatorio y la suite de aislamiento.
- Rendimiento de `get_club_id()` en cada política: se mitiga con `(select get_club_id())` (initPlan, una vez por sentencia) e índices `club_id`.
- Elegir la alternativa de identidad tarde obliga a rehacer `login-dni`, `importar-socios` y `registro-tutor`: por eso esas tareas quedan al final y marcadas.
