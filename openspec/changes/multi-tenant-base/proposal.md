# Proposal: Base multi-tenant de El Vestuario

> Cambio `multi-tenant-base` (Fase 4). **Sólo diseño**: no incluye código, migraciones ni cambios fuera de esta carpeta. El inventario de partida está en [`inventario.md`](inventario.md); el diseño en [`design.md`](design.md); los anexos completos en [`politicas-afectadas.md`](politicas-afectadas.md) (321 políticas) y [`funciones-afectadas.md`](funciones-afectadas.md) (176 funciones).

## Problema

El Vestuario es un SaaS para clubes deportivos, pero el código heredado es de un solo club:

1. **Ninguna de las 73 tablas tiene columna de tenant.** Las 321 políticas RLS filtran por rol (`get_rol()` en 277), nunca por club. Dos clubes en la misma base se verían entre sí.
2. **150 funciones SECURITY DEFINER saltan la RLS** y las 21 Edge Functions usan `service_role`: aunque la RLS filtre por club, estas rutas no quedan protegidas si no filtran a mano.
3. **Los datos del club están en código**: `CLUB_CONFIG` en tres archivos espejados (13 claves), flags globales (`FEATURES.lesiones`, `FEATURES.tenis`, `FEATURES.turneroGimnasio`, secret `FEATURE_LESIONES`) y valores fijos en SQL (categorías `Vitalicio`/`Becado …`/`Cliente Gimnasio`, servicios por nombre, zona horaria, días 20/22, edad 13).
4. **Unicidades globales** (`socios_dni_key`, `socios_numero_socio_key`, `tenis_canchas_nombre_key`, la secuencia `socios_numero_seq`, cinco tablas singleton de configuración) impiden que dos clubes convivan.
5. **La identidad es de un solo club**: `profiles` guarda rol, divisiones y deporte por persona; una misma persona no puede ser socia de un club y entrenadora de otro.
6. **No hay planes**: los módulos se prenden para todos o para nadie; el producto define planes Socio / Gestión / Club completo, extras (Control de acceso, Personalización, Dominio propio) y módulos opcionales (tenis, gimnasio, beneficios).
7. **No hay forma de dar de alta un club** (super-admin, onboarding, carga de padrón genérica).

## Solución (resumen)

- Tabla `clubs` (+ `club_branding`, `club_modulos`) y `club_id NOT NULL` en las 60 tablas de negocio, con FK, índices y unicidades `(club_id, …)`; las singleton pasan a una fila por club.
- **Identidad B**: una persona = un usuario de Auth + un `profiles` global; `club_membresias` con rol, roles, divisiones, deporte y puesto por club; el club activo es **por sesión** (`sesiones_club`, por `session_id` del JWT) y se valida contra la membresía en cada sentencia; cambio de club desde Mi perfil sin re-login.
- Helper `get_club_id()` y **una política RESTRICTIVE de aislamiento por tabla** que se suma a las políticas existentes; helpers de rol que leen la membresía activa; estrategia explícita por cada función DEFINER; trigger que impide cambiar `club_id`.
- Storage con prefijo `<club_id>/` y políticas por prefijo.
- Edge Functions: helper `_shared/club-scope.ts` (`resolveClub*`, cliente acotado `scoped()`) y un chequeo estático que falla si una consulta con `service_role` no pasa por el filtro de club.
- Planes y módulos en base de datos (`planes`, `modulos`, `plan_modulos`, `club_modulos`) con enforcement en RLS/funciones y gating en app/web con caché local.
- **Roles base** (`socio`, `admin`, `secretaria`, `subcomision`, `coordinador`, `entrenador`, `manager`, `lector`) y un único rol `lector` con un puesto de acceso fijo por membresía (`puestos_acceso`) que define modo de cámara y servicio requerido.
- Nombre y DNI de la persona los corrige sólo ella o soporte de plataforma; push sólo del club activo en cada dispositivo (`push_tokens.session_id` → `sesiones_club`).
- Super-admin de plataforma fuera de la RLS de clubes, alta de club con padrón por CSV genérico, **T&C únicos de plataforma**.
- **URL `elvestuario.com/c/<slug>/…`** para todo lo que es de un club; dominio propio del club como extra pago (`club_dominios`, resuelto por host en el proxy de Next.js); deep links `elvestuario://c/<slug>` y universal links sobre `elvestuario.com`.
- Migración de `CLUB_CONFIG`, flags y valores hardcodeados a `clubs` / `clubs.config` / `club_branding` / `club_modulos` / catálogos por club.
- Suite de aislamiento (pgTAP con `supabase test db`): un usuario del club A no ve nada del club B en ninguna tabla ni bucket, y una persona en dos clubes ve cada club aislado.

## Decisiones tomadas (2026-11-28)

Detalle en `design.md` §11.1:

1. Identidad multi-club: **B** (identidad global + membresías, club activo por sesión).
2. Términos y condiciones: **sólo de plataforma**.
3. Lesiones: **fuera de alcance por ahora** (tablas sin cambio, cerradas por el kill switch del módulo).
4. Roles: **sólo los básicos**; `lector` único con puestos; el resto, extras futuros.
5. Auto-registro de socios: **change posterior**.
6. URL: **un sitio `elvestuario.com/c/<slug>/…`**; dominio propio = extra pago.
7. Roles base confirmados: **`admin` del club sí; `tutor` no** (pasa a rol extra a futuro; el menor se maneja como cuenta de socio y el titular del grupo familiar sigue viendo a sus dependientes).
8. Corrección de nombre y DNI: **sólo la persona o soporte de plataforma**, nunca el staff del club.
9. Puesto del lector: **fijo por membresía**, reasignable por el admin del club; elegirlo al iniciar sesión queda como extensión futura.
10. Push: **sólo del club activo en cada dispositivo**.

No quedan preguntas abiertas (`design.md` §11.2).

## Capabilities

| Capability | Spec |
|---|---|
| `tenancy` | [`specs/tenancy/spec.md`](specs/tenancy/spec.md) — clubs, `club_id`, `get_club_id()`, unicidades, configuración por club |
| `rls-aislamiento` | [`specs/rls-aislamiento/spec.md`](specs/rls-aislamiento/spec.md) — políticas, funciones DEFINER, triggers, tests de aislamiento |
| `storage-por-club` | [`specs/storage-por-club/spec.md`](specs/storage-por-club/spec.md) — prefijo `<club_id>/` y políticas de Storage |
| `edge-functions-club-scope` | [`specs/edge-functions-club-scope/spec.md`](specs/edge-functions-club-scope/spec.md) — resolución del club y filtro manual con `service_role` |
| `planes-modulos` | [`specs/planes-modulos/spec.md`](specs/planes-modulos/spec.md) — planes, módulos, extras, roles base, `lector` y puestos |
| `onboarding-club` | [`specs/onboarding-club/spec.md`](specs/onboarding-club/spec.md) — super-admin, alta de club, padrón, T&C de plataforma, URL por club y dominio propio |
| `identidad-multi-club` | [`specs/identidad-multi-club/spec.md`](specs/identidad-multi-club/spec.md) — identidad B: persona global, membresías, club activo por sesión |

## Impacto

- **Base de datos**: las 73 tablas (60 con `club_id` directo o copiado del padre; 3 globales por persona —`profiles`, `push_tokens`, `terminos_aceptaciones`—; 1 derivada por FK; 3 de plataforma; 6 del módulo lesiones fuera de alcance), tablas nuevas (`clubs` y anexas, `club_membresias`, `sesiones_club`, `puestos_acceso`, `club_dominios`, planes y módulos), 321 políticas con acción asignada, 150 funciones DEFINER revisadas, 51 triggers (guards y propagación revisados), unicidades reescritas.
- **Edge Functions**: las 21, más `_shared` (`supabase-admin.ts`, `club.ts`, `recordatorio-deuda.ts`, `tenisNotificar.ts`, `tutores.ts` (sin uso en la base), `parse-padron-*.ts`, `email.ts`, `tenisReglas.ts`, `recupero-password.ts`, `servicio-por-rol.ts`).
- **App y web**: reemplazo de `CLUB_CONFIG` y `FEATURES` por datos del club; selector de club; rutas web bajo `/c/<slug>`; deep links; paths de Storage; login por DNI sin club.
- **Operación**: 8 jobs de cron (1 obsoleto) iteran clubes; secrets por club (`MERCADOPAGO_ACCESS_TOKEN`, `CLUB_EMAIL_FROM`) pasan a almacenamiento por club; dominios propios en Vercel y en las URLs de redirección de Auth.

## No objetivos

- Design system **Pizarra** (sólo se deja `club_branding` como dato).
- Facturación del SaaS a los clubes (cobro de planes y extras).
- Rediseño de Mercado Pago o de la integración bancaria (sólo se resuelve de qué club es cada pago/token).
- **Módulo lesiones**: no se diseña por club; sus 6 tablas, el bucket `protocolos` y sus políticas quedan sin cambio y cerrados (`modulos.disponible = false`). No se decide si se borra.
- **Auto-registro de socios** (`solicitudes_alta`, `alta-socio`): change posterior.
- **T&C por club**: sólo hay T&C de plataforma.
- **Roles extra** (`colaborador`, `porteria`, `canchero`, `buffet`, `pileta`, `beneficios`, `cliente_gimnasio`, `tutor` con `registro-tutor`) y el módulo de promociones: a futuro, como extras con valor agregado.
- Subdominio por club y mails con dominio propio.

## Riesgos principales

- Una sola ruta `service_role` o DEFINER sin filtro expone datos de otro club: se mitiga con `scoped()`, el chequeo estático, `p_club_id` obligatorio y la suite de aislamiento.
- Datos compartidos por la identidad global (`profiles`, `push_tokens`): se mitiga con `profiles_visibles_en_club`, destinatarios de push filtrados por membresía y por club activo del dispositivo, y tests de persona en dos clubes.
- Rendimiento de `get_club_id()` (club por sesión + membresía) en cada política: se mitiga con `(select get_club_id())` (initPlan, una vez por sentencia), lecturas por PK e índices `club_id`.
- Dependencia del claim `session_id` de Supabase Auth para el club activo por sesión: se verifica al inicio de la implementación (tarea 2.3).
