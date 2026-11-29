# El Vestuario

SaaS de gestión para clubes deportivos: una sola app para todos los clubes, con identidad visual propia (futuro design system **Pizarra**). El usuario principal es el socio, desde el teléfono. Modo claro y oscuro.

> **Uncas es otro producto.** El Vestuario nació de una copia de la app de Uncas (`AgusMuzi79/rugby_app_gestion`), pero Uncas sigue en producción por separado y no comparte nada visual con El Vestuario. Nunca tocar su repo ni su proyecto Supabase cloud (ni link, ni push, ni dump).

## Planes y módulos

| Plan / extra | Incluye |
|---|---|
| **Socio** | Carnet digital QR, calendario, noticias, padrón básico |
| **Gestión** | Socio + morosidad, Secretaría, cobro de cuotas por transferencia + comprobante, Mercado Pago o banco con API |
| **Club completo** | Gestión + cuerpo técnico y staff (asistencia, partidos, cobranzas de eventos, fichajes, informes) |
| Extra **Control de acceso** | Rol lector que escanea carnets en la entrada |
| Extra **Personalización** | A definir |

Módulos opcionales (se conservan por decisión del usuario, apagables): **tenis** (reservas de canchas), **gimnasio** (turnero, accesos, cliente gimnasio), **beneficios** (comercios con descuento para socios), **lesiones** (oculto). Hoy se prenden y apagan con flags globales en código: `app/constants/features.ts` y `web/lib/features.ts` (`lesiones: false`, `tenis: true`, `turneroGimnasio: false` sólo en app). `TODO(multi-tenant)`: flags por club o por plan.

## Roles

El esquema define los roles en `profiles.rol` / `profiles.roles[]` (CHECK en `supabase/migrations/00000000000000_baseline.sql`). Un usuario puede tener varios roles y cambia la vista activa desde Mi perfil.

Roles pedidos para el producto:

| Rol | Responsabilidad | Plan |
|---|---|---|
| Subcomisión (`subcomision`) | Órgano directivo: visión global, usuarios de staff, recaudaciones, noticias, informes. Panel web `(subcomision)` | Club completo |
| Coordinador (`coordinador`) | Calendario de sus divisiones, actividades, mueve jugadores entre divisiones | Club completo |
| Entrenador (`entrenador`) | Toma asistencia, carga partidos y resultados | Club completo |
| Manager (`manager`) | Cobranzas de viajes y tercer tiempos, egresos, fichajes de su equipo | Club completo |
| Secretaría (`secretaria`) | Socios (alta, categorías, servicios, foto, estado), importadores, deuda, noticias. Panel web `(secretaria)` | Gestión |
| Lector | Escanea carnets QR en la entrada | Extra Control de acceso |
| Socio (`socio`) | Carnet QR, cuotas, noticias, calendario, agenda, servicios | Socio |

> **No existe un rol `lector` en el esquema:** hoy `porteria` cumple esa función (label "Gimnasio"); a definir en multi-tenant.

Otros roles que existen hoy en el esquema y la app (mapeo a plan = propuesta):

| Rol | Qué hace hoy | Plan propuesto |
|---|---|---|
| `colaborador` | Ayudante de una división: sólo toma asistencia y recibe el recordatorio de eventos | Club completo |
| `porteria` (label "Gimnasio") | Escaneo autoservicio (cámara frontal); exige servicio Gimnasio. Panel web `(porteria)` con accesos y turnos | Control de acceso (+ módulo gimnasio) |
| `canchero` | Escaneo atendido (cámara trasera); con tenis, check-in de reservas y cobros | Control de acceso + módulo tenis |
| `buffet` | Escaneo + publica promociones a socios (app y panel web `(buffet)`) | Control de acceso / Personalización |
| `pileta` | Escaneo atendido; exige servicio "Pileta" | Control de acceso |
| `beneficios` | Sólo web, panel `(beneficios)`: carga los comercios del club de beneficios | Personalización (módulo beneficios) |
| `cliente_gimnasio` | No socio: sólo carnet QR del gimnasio y agenda | Módulo gimnasio |
| `tutor` (Familiar / Tutor) | Adulto no socio vinculado a menores de 13: ve sus datos en sólo lectura y recibe sus pushes | Socio |
| `admin` | Administración del sistema; único que asigna `deporte`, `beneficios`, `pileta` y crea divisiones | Transversal (plataforma) |

Canchero, buffet y pileta usan el grupo de rutas `app/app/(porteria)`; en multi-tenant conviene unificarlos en un rol lector con punto de acceso configurable.

## Stack

| Capa | Tecnología |
|---|---|
| Mobile | Expo + React Native (TypeScript), estilos con `StyleSheet.create` (NativeWind instalado pero sin uso) |
| Backend | Supabase: Postgres, Auth, Storage, Edge Functions (Deno), Realtime, pg_cron |
| Web | Next.js 16, route groups `(subcomision)`, `(secretaria)`, `(porteria)`, `(buffet)`, `(beneficios)`; Tailwind sólo en web |
| Push | Expo Push API desde Edge Functions |
| Deploy | EAS Build/Submit (mobile), Vercel (web) |

## Estructura del repo

| Ruta | Contenido |
|---|---|
| `app/` | App Expo. Pantallas por rol en `app/app/(<rol>)/`, lógica pura en `app/lib/` |
| `app/config/club.ts` | `CLUB_CONFIG` de la app (datos del club) |
| `app/constants/theme.ts` + `app/contexts/ThemeContext.tsx` | Tema provisorio claro/oscuro (tokens). `TODO(pizarra)` |
| `web/` | Panel web Next.js; `web/config/club.ts` = `CLUB_CONFIG` web |
| `supabase/functions/` | Edge Functions; `supabase/functions/_shared/club.ts` = `CLUB_CONFIG` de las funciones |
| `supabase/migrations/00000000000000_baseline.sql` | Esquema completo (baseline schema-only) |
| `supabase/seed.sql` | Datos de desarrollo "Club Demo" (sólo local; usuarios y clave en su header) |
| `supabase/tests/` | Scripts psql de escenarios (no corren hasta reescribirlos contra el baseline) |
| `scripts/` | `scripts/backup-supabase.mjs` e integraciones (`scripts/integraciones/`, NUVIX) |
| `odd/tasks/` | Documentos de feature (ODD) |
| `openspec/` | Specs heredados por dominio, como referencia |
| `docs/` | Documentación del proyecto (ver Estado) |

Los tres archivos `CLUB_CONFIG` (app, web, funciones) tienen la misma forma: mantenerlos sincronizados.

## Comandos frecuentes

| Qué | Comando |
|---|---|
| App en desarrollo | `cd app && npx expo start` |
| Web en desarrollo | `cd web && npm run dev` (http://localhost:3000) |
| Tipos app / web | `npx tsc --noEmit` en `app/` y en `web/` |
| Build web | `cd web && NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:56321 NEXT_PUBLIC_SUPABASE_ANON_KEY=<clave de supabase status> npx next build` |
| Tests de lógica pura | `npx tsx <archivo>.check.ts` (en `app/lib`, `web/lib`, `supabase/functions/_shared`); agrupados: `npm run test:admin` en `app/` |
| Supabase local | `supabase start` / `supabase stop` (puertos 563xx: API 56321, DB 56322, Studio 56323, Inbucket 56324) |
| Resetear base local | `supabase db reset --local` (baseline + seed) |
| Edge Functions local | `supabase functions serve` |
| Secretos | `gitleaks detect --no-git --config .gitleaks.toml` |

## Skills y comandos de agente

| Skill / comando | Para qué |
|---|---|
| `senior-expo` | Código mobile: pantallas, componentes, navegación, EAS |
| `senior-supabase` | Esquema, migraciones, RLS, Edge Functions, Auth, Storage |
| `senior-expo-supabase` | Integración app ↔ Supabase: auth, realtime, storage, funciones |
| `arquitecto-general` | Decisiones de arquitectura y stack |
| `openspec-propose` / `openspec-explore` / `openspec-apply-change` / `openspec-archive-change` | Flujo OpenSpec (requiere CLI `openspec`) |
| `.claude/commands/opsx/` | Comandos `/opsx:propose`, `/opsx:explore`, `/opsx:apply`, `/opsx:archive` |

Las skills viven en `.claude/skills/<nombre>/SKILL.md`; el índice está en `.atl/skill-registry.md`.

## Reglas para agentes

1. **Nunca tocar Uncas**: ni el repo `rugby_app_gestion` ni su proyecto Supabase cloud.
2. **Sin secretos ni PII** en código, docs o commits. Claves en `.env.local` (fuera de git). Correr gitleaks antes de commitear.
3. **Datos de club sólo vía `CLUB_CONFIG`** (nombre, contacto, alias, dominio, deportes). Nada fijo en pantallas o funciones.
4. **Colores sólo con tokens del tema** (`app/constants/theme.ts` / `useTheme()` en app, `@theme` de `web/app/globals.css` en web). Sin hex sueltos nuevos.
5. Marcadores: `TODO(multi-tenant)` para lo que pasa a ser por club; `TODO(pizarra)` para lo visual provisorio.
6. Docs en español neutro; código, identificadores y comentarios en inglés.
7. Dependencias Expo con `npx expo install`, no con `npm install`.

## Estado

Base copiada desde Uncas@c35ef389c25c02aef036a6f55c0b57dfeb9674ab, pre multi-tenant. Un solo club por despliegue.

Decisiones de la Fase 2 (detalle en `odd/tasks/fase-2-limpieza.md`):

- Identidad nueva: "El Vestuario", bundle `app.elvestuario(.dev)`, scheme `elvestuario`, sin ids de EAS ni `submit`.
- Datos de club centralizados en `CLUB_CONFIG` (placeholders "Club Demo"); env `SITE_URL` / `EXPO_PUBLIC_SITE_URL` / `NEXT_PUBLIC_SITE_URL`.
- Marca reemplazada por placeholders "EV"; tema neutro provisorio con estructura claro/oscuro (oscuro por defecto, el claro todavía no está conectado a la UI).
- 116 migraciones reemplazadas por un baseline schema-only + `supabase/seed.sql` demo. Sin jobs de pg_cron ni secretos: se registran por entorno.
- Borrados: débito con tarjeta de Mercado Pago (se conserva checkout + webhook), Rekognition, scripts de una sola vez de Uncas, código muerto.
- Se conservan `openspec/` y los módulos tenis y gimnasio como opcionales.
- La regla `exento` sigue por nombre de categoría en SQL (se resuelve en multi-tenant).

Fase 3: documentación base (este archivo y `docs/`).

Fase 4 (sólo diseño, sin implementar): change OpenSpec `openspec/changes/multi-tenant-base/` con propuesta, diseño, tareas, specs e inventario (73 tablas, 321 políticas, 176 funciones, 21 Edge Functions). Recomendaciones del diseño: tabla `clubs` + `club_id NOT NULL`, `get_club_id()` leyendo `profiles`, una política RESTRICTIVE de aislamiento por tabla, Storage con prefijo `<club_id>/`, `_shared/club-scope.ts` para las Edge Functions (todas usan `service_role`), planes y módulos en `planes` / `club_modulos`, tests de aislamiento con pgTAP.

Decisiones tomadas el 2026-11-28 (detalle en `design.md` §11.1):

1. Identidad multi-club **B**: una identidad global por persona (`profiles` sin `club_id`) + `club_membresias`; club activo por sesión (`sesiones_club`), cambio de club sin re-login.
2. Términos y condiciones **sólo de plataforma**.
3. **Lesiones fuera de alcance** por ahora (módulo apagado para todos los clubes).
4. **Roles base**: subcomisión, coordinador, entrenador, manager, secretaría, lector, socio y `admin` del club. El resto (tutor, colaborador, porteria, canchero, buffet, pileta, beneficios, cliente gimnasio) queda como extra a futuro con valor agregado; los menores se ven desde la cuenta del titular (`cabecera_id`). **Un solo `lector`** con un puesto fijo por membresía (`club_membresias.puesto_id` → `puestos_acceso`), reasignable por el admin del club: el puesto define modo de escaneo y servicio requerido.
5. **Autoregistro de socios**: change posterior. El padrón se carga por import CSV genérico.
6. **URL**: un solo sitio `elvestuario.com/c/<slug>/…`; dominio propio del club = extra pago (`club_dominios`).

7. **Datos globales de la persona** (nombre, DNI): sólo los corrige la persona o el soporte de plataforma, nunca el staff del club; el importador informa diferencias sin aplicarlas.
8. **Push sólo del club activo en cada dispositivo** (`push_tokens.session_id` + `sesiones_club`, helper `tokens_push_club()`).

Sin preguntas de producto abiertas: `design.md` §11.2 sólo lista chequeos técnicos para la implementación.

Documentación:

| Doc | Contenido |
|---|---|
| `docs/SCRUB_REPORT.md` | Inventario de la limpieza y de objetos para multi-tenant |
| `docs/gotchas.md` | Lecciones heredadas que siguen valiendo |
| `docs/PORTING.md` | Cómo traer fixes desde Uncas |
| `docs/SETUP_INFRA.md` | Checklist manual de infraestructura |
| `docs/reglas-negocio.md` | Reglas de negocio vigentes en el código |
| `prd.md` | Visión de producto |
