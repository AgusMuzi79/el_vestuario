# App de Gestión Operativa del Club — UNCAS Rugby

Aplicación interna para el cuerpo técnico y organizativo. Digitaliza procesos hoy manejados por WhatsApp, planillas y documentos físicos. ~60 usuarios activos, 17 planteles.

## Contexto extendido

| Archivo | Contenido |
|---|---|
| [`.claude/context/stack.md`](.claude/context/stack.md) | Entorno local, deps, env vars, EAS, comandos frecuentes |
| [`.claude/context/estado-expo.md`](.claude/context/estado-expo.md) | Pantallas, hooks, navegación, tema (tokens) |
| [`.claude/context/estado-supabase.md`](.claude/context/estado-supabase.md) | Migraciones, Edge Functions, RLS, notas de schema |
| [`.claude/context/estado-web.md`](.claude/context/estado-web.md) | Panel Next.js, páginas implementadas, bugs corregidos |
| [`.claude/context/reglas-negocio.md`](.claude/context/reglas-negocio.md) | Reglas fijas, specs, backlog |
| [`.claude/context/historial.md`](.claude/context/historial.md) | Changelog detallado sesion por sesion: bugs, causas raiz, decisiones de negocio |

## Roles de usuario

| Rol | Responsabilidad |
|---|---|
| **Subcomisión** | Órgano directivo. Visión global. Admin del sistema. |
| **Coordinador** | Gestiona calendario y divisiones infantiles/juveniles. |
| **Entrenador** | Toma asistencia, registra lesiones, carga resultados. |
| **Colaborador** (rol interno `colaborador`) | Ayudante de una división: sólo toma asistencia y recibe el recordatorio de 30 min de entrenamientos y actividades; no recibe noticias de cuerpo técnico. |
| **Manager** | Gestiona cobranzas y fichajes de su equipo. |
| **Secretaría** | Gestiona socios (alta, categorías, servicios, foto, estado) y publica noticias (siempre a los socios, ya no puede elegir "cuerpo técnico"). |
| **Gimnasio** (ex-Lector, ex-Portería, sólo el label — rol interno sigue siendo `porteria`) | Escanea carnets QR en el gimnasio (autoservicio, cámara frontal) para ver estado de cuota. |
| **Canchero** | Mismo escaneo que Gimnasio pero atendido (cámara trasera), en tenis. Con las reservas de tenis (detrás de `FEATURES.tenis`) además registra el acceso por DNI o QR contra la reserva, corrige jugadores, marca cobros y extensiones. |
| **Buffet** | Mismo escaneo que Gimnasio + publica promociones/noticias a todos los socios. |
| **Pileta** (rol interno `pileta`) | Escanea carnets en la entrada de la pileta, atendido (cámara trasera, mismo escáner que Canchero). Sólo deja pasar a socios con el servicio "Pileta", que llega por el importador de servicios (concepto NUVIX «Socio con Temporada Abonada»). Falta decidir hasta qué fecha queda habilitada la temporada. |
| **Cliente Gimnasio** | No es socio del club — accede a la app únicamente para ver su carnet digital QR. |
| **Familiar / Tutor** (rol interno `tutor`) | Adulto no socio vinculado a uno o más socios menores de 13. Se registra solo desde la pantalla de acceso restringido del menor (código por mail) y ve todos los datos del menor en sólo lectura + recibe sus pushes. |
| **Socio** | Ve su carnet digital QR, cuotas, noticias del club y sus servicios contratados. |

## Stack tecnológico

| Capa | Tecnología |
|---|---|
| Mobile | React Native + Expo (TypeScript) |
| Auth + DB + Realtime | Supabase (PostgreSQL, Auth, Storage, Edge Functions) |
| Push | Expo Push API desde Edge Functions |
| Offline | AsyncStorage + cola de sync (NetInfo) |
| Deploy mobile | Expo EAS — internal distribution (sin App Store en MVP) |
| Deploy web subcomisión | Next.js 16 → Vercel |
| Deploy web secretaría | Next.js 16 → Vercel (mismo repo, route group separado) |

### Estructura del repositorio

```
rugby_app_gestion/
├── app/                  # Expo app (mobile)
├── supabase/
│   ├── migrations/       # SQL migrations versionadas
│   └── functions/        # Edge Functions (TypeScript/Deno)
├── web/                  # Panel web Next.js
│   └── app/
│       ├── (subcomision)/   # Panel subcomisión — guard rol subcomision/admin
│       └── (secretaria)/    # Panel secretaría — guard rol secretaria/admin
├── openspec/             # Specs por dominio (37 user stories)
└── CLAUDE.md
```

## Skills disponibles

| Skill | Cuándo usarla |
|---|---|
| `arquitecto-general` | Decisiones de arquitectura, comparar tecnologías, definir stack |
| `senior-expo` | Todo código frontend mobile: componentes, pantallas, navegación, NativeWind, EAS |
| `senior-supabase` | Schema PostgreSQL, migraciones, RLS, Edge Functions, Auth, Storage |
| `senior-expo-supabase` | Integración Expo↔Supabase: auth flow, realtime, storage, Edge Functions |

## Estado del proyecto

**v1 — Gestión Operativa:** completa.

**v2 — Módulo Socios:** completa (mobile + panel web secretaría).

**v3 — Multi-rol, Calendario y Comunicaciones:** completa.

La app está **en producción** en ambas stores desde agosto 2026 y se sigue iterando sobre ella. El historial completo de cómo se construyó cada feature (bugs, causas raíz, decisiones de negocio, sesión por sesión) vive en [`.claude/context/historial.md`](.claude/context/historial.md) — no hace falta leerlo entero, se busca por fecha o por feature.

**Subsistemas en producción:**
- Auth multi-rol (`profiles.roles[]`): socio, secretaría, gimnasio (`porteria`), canchero, buffet, cliente gimnasio, familiar/tutor (`tutor`), coordinador, entrenador, colaborador, manager, subcomisión, admin.
- Carnet QR (TOTP, paso de 60s) + escaneo por Gimnasio/Canchero/Buffet (el label del rol `porteria` pasó de "Lector" a "Gimnasio" el 2026-10-03) + historial de accesos al gimnasio. Gimnasio además exige que el socio tenga el servicio Gimnasio contratado (o sea Cliente Gimnasio) — Canchero/Buffet siguen validando solo "socio al día".
- Titular de grupo familiar (`socios.cabecera_id`) ve el carnet QR de sus dependientes menores de 13 desde su propia cuenta — el link familiar depende de que el padrón NUVIX traiga `cabecera_cod_cliente`; hay ~176 menores de 13 sin ese link todavía (huecos de datos del padrón, no del código).
- Familiar / tutor no socio de menores de 13 (2026-10-07, app 1.0.8): alta self-service desde la pantalla de acceso restringido, verificada por código al mail que el club tiene en la cuenta del menor (Edge Function `registro-tutor`, tabla `tutores_menores`). El menor pasa a mail sintético y el tutor ve carnet, cuotas, noticias, calendario y perfil del menor en sólo lectura, con sus pushes. Un segundo tutor o un hermano no pueden autoverificarse (no hay vínculo manual en Secretaría todavía).
- Gestión de socios: alta manual + importador mensual recurrente del padrón NUVIX (`importar-socios`), 1528+ socios reales cargados.
- Semáforo de morosidad: importador recurrente del reporte de deuda NUVIX (`importar-deuda`). Pago real vía alias + comprobante por WhatsApp (interino, hasta integrar Banco Macro).
- Recordatorios por push (deuda, débito automático) — sin mail: NUVIX ya manda los transaccionales de pago.
- Calendario, asistencia, lesiones, fichajes, cobranzas e informes — flujo completo por rol (coordinador/entrenador/manager).
- Divisiones por edad (2026-10-08): `divisiones.edad_min/edad_max` (edad en la temporada = año − año de nacimiento), `linea` A/B, `rama` y `siguiente_division_id`. Pase de temporada automático (`pase_de_temporada()`, cron `pase-de-temporada` el 1/1) que mantiene la línea; el coordinador mueve jugadores desde la pestaña "Jugadores" (RPC `mover_jugador_division`: baja en origen + alta en destino, el historial queda en la división vieja). Rugby: rangos en M6–M19 (M19 → Mayores). El club no tiene M18 (la UAR la creó, pero acá la absorbe M19): desde 2026-10-23 M19 cubre 18 y 19 años y M18 quedó inactiva (sus 10 jugadores con servicio pasaron a M19, los 7 sin servicio quedaron de baja; lista en `~/backups-uncas/2026-10-23_m18-a-m19.csv`), así que el pase de temporada manda M17 → M19 directo. Plantel superior de rugby = M19, M20, M21, M22 y Mayores. El 2026-10-20 se dieron de baja (`activo = false`, sin borrar) los 64 jugadores del plantel superior sin servicio de rugby ni beca (no juegan; lista en `~/backups-uncas/2026-10-20_baja-plantel-superior-sin-servicio.csv`); en el resto de las divisiones todavía hay ~50 de rugby y ~41 de hockey activos sin servicio, a revisar con cada coordinador. Hockey cargado desde el Excel de las entrenadoras (`scripts/import-jugadores-hockey.mjs`): 16 divisiones, 307 jugadores; la subco de hockey asigna a sus coordinadoras.
- Eventos financieros (2026-10-09, migraciones `20261015000000` + `20261016000000` aplicadas): el Manager crea y cierra viajes / tercer tiempos (sólo puede cerrarlos, no editarlos); Subcomisión sólo crea recaudaciones (todo el club o divisiones elegidas). Un evento puede tener varias divisiones (`eventos_financieros_divisiones`, RPC `crear_evento_financiero`); el Manager elige divisiones de su deporte y cada manager cobra sólo a sus jugadores del evento. En Cobranzas el monto arranca con el monto sugerido del evento (editable).
- Egresos y eventos propios de Subcomisión (2026-10-12, PR #19, migraciones `20261017000000`–`20261019000000` aplicadas): el Manager tiene la pestaña "Egresos" (tabla `egresos_evento`) para cargar gastos de sus viajes / tercer tiempos activos, con balance del evento entero (Cobrado / Egresos / Neto, RPC `resumen_egresos_evento`). Subcomisión ya no ve viajes / tercer tiempos de los managers: sólo sus recaudaciones de su deporte (`profiles.deporte`), y desde la pestaña "Eventos" anota quién paga (cobranzas) y sus egresos, desglosado por división. Sus informes y dashboard sólo muestran esas recaudaciones.
- Noticias con audiencia (socios / cuerpo técnico) y push al publicar. Buffet publica sus propias promos (con foto opcional) desde app o web, siempre audiencia `todos`.
- Auditoría UX del socio (2026-10-14, PR #23, migraciones `20261020000000` + `20261021000000` aplicadas, `importar-socios` y `socios-qr` deployadas): la cuota virtual cobra la deuda total de NUVIX; feedback del comprobante enviado por WhatsApp (ENVIADO / REGISTRADO / NO REGISTRADO, por dispositivo); errores con "Reintentar"; contraste AA con tokens semánticos en `constants/theme.ts` (fuente única); barra de pestañas con etiquetas y avatar "Mi perfil" en el Header (Perfil sale de la barra en socio, tutor, cliente gimnasio y secretaría). Baja de cuenta: el botón "SOLICITAR BAJA DE LA CUENTA" de Mi perfil abre `<club-domain>/eliminar-cuenta` (la baja se pide por mail a Secretaría; decisión del club 2026-10-14). El flujo in-app (`solicitudes_baja` + lista en Secretaría › Socios) quedó en el código y en la DB sin usar; la app nunca borra profiles ni usuarios. El carnet y el escaneo muestran `socios.nombre_padron` (lo escribe el importador; el socio edita sólo `profiles.nombre`). Detalle en `odd/tasks/auditoria-ux-socio.md`.
- Eventos de tipo actividad (2026-10-18, PR #30, migración `20261022000000` aplicada, `notifications` deployada): `eventos.tipo` admite `actividad` con `eventos.titulo` obligatorio (charlas, psicología deportiva, testeos, antropometrías, Seven, actividad grupal). El coordinador las crea desde el calendario; no tienen "TOMAR ASISTENCIA" y no cuentan para el % de asistencia ni la alerta de 4 faltas (app + Informes web); la noticia y el push de cancelación usan el título. Helper `app/lib/tipoEvento.ts`. El entrenador sigue pudiendo crear sólo entrenamientos (RLS). Cronograma post temporada 2026 del plantel superior de rugby (M19, M20, M21, M22 y Mayores, rama caballeros) cargado con `scripts/cronograma-post-temporada-2026.sql` (idempotente, dry-run por defecto): 36 eventos por división del 19/10 al 12/12 (gimnasio lun/mar/jue 20:30, Seven y actividades de los sábados sin hora). Detalle en `odd/tasks/eventos-actividad.md`.
- Agenda del socio (2026-10-18, PR #31, migración `20261023000000` aplicada): la pestaña "Gimnasio" del socio pasó a llamarse "Agenda". Muestra los entrenamientos, partidos y actividades de las divisiones donde juega en los próximos 7 días (PR #33: la app pide la ventana con `ventanaAgenda()`/`DIAS_AGENDA` en `app/lib/agenda.ts`, fecha local; el RPC por defecto daría 60) (vínculo `jugadores.socio_id`, que asigna el trigger por servicio + año de nacimiento; desde 2026-10-19 la división además exige un servicio activo de ese deporte — nombre del servicio contiene `divisiones.deporte` —, migración `20261024000000` aplicada, PR #36; la categoría "Becado <deporte>" cuenta como el servicio, porque las becas se cargan como categoría y no como servicio — migración `20261025000000`; aplica también a "MI EQUIPO" del Calendario) y, si tiene gimnasio, el turnero de reservas; quien no tiene división ni gimnasio no ve la pestaña. Datos vía RPC `agenda_socio()` (SECURITY DEFINER, sólo el propio socio; la RLS de `jugadores` sigue cerrada para socios). La regla de "tiene gimnasio" quedó en tres lugares (`socios-qr`, `gimnasio-turnos` y el RPC): cambiarlas juntas. Cliente gimnasio también ve la pestaña como "Agenda" (sólo turnero). La pestaña "Calendario" no cambió: todos los socios ven partidos y resultados de todas las disciplinas. Detalle en `odd/tasks/agenda-socio.md`.
- Recordatorio 30 minutos antes de entrenamientos y actividades (2026-10-19, PR #38 + #39, migraciones `20261026000000` + `20261027000000` aplicadas): cron `recordatorio-eventos` cada 5 minutos (Edge Function con `x-cron-secret`, deploy `--no-verify-jwt`) reclama de forma atómica los eventos con hora que arrancan en ≤30 min (hora de Argentina; los partidos no se avisan porque varía la llegada; los eventos sin hora tampoco) y manda push a los jugadores de la división que pasan la regla de la Agenda (servicio o beca), sus tutores y los entrenadores y colaboradores asignados (colaboradores desde `20261106000000`). Un push por persona y por sesión: la misma sesión cargada en varias divisiones se agrupa ("Arranca a las 20:30 (M19, M20, M21, M22 y Mayores)"). Cambiar fecha/hora de un evento rearma el aviso. Cada corrida con eventos queda en `recordatorio_eventos_envios` (sólo service_role: totales, detalle por destinatario con tokens y si se entregó, errores de Expo). La regla servicio/beca vive en `socio_habilitado_deporte()`, compartida con `agenda_socio()`. Cobertura real: ~40 % de los destinatarios tiene teléfono registrado (2026-10-20: 27 de 63); el resto no tiene token (nunca abrió la app o no aceptó notificaciones). Detalle en `odd/tasks/recordatorio-eventos.md`.
- Auditoría UX del resto de los roles (2026-10-26 → 2026-11-02, PR #44–#51, deployada 2026-11-02): índice `odd/tasks/auditoria-ux-resto.md` + un doc por área (`auditoria-ux-{porteria,secretaria,manager-subcomision,entrenador-coordinador,auth-tutor-admin,web-subcomision}.md`), reportes en `odd/auditorias/2026-10-26/`. Migraciones `20261028000000`–`20261108000000` aplicadas; deployadas `admin-usuarios`, `admin-socios`, `importar-socios`, `socios-qr`, `notifications`, `aviso-inactividad-gimnasio`, `importar-deuda`, `login-dni` y `socios-pagos` (estas dos `--no-verify-jwt`). Lo más visible:
  - Lesiones y protocolos **ocultos** con `FEATURES.lesiones = false` (no se borró código ni tablas; el push de lesiones sólo sale si el secret `FEATURE_LESIONES` vale `true`).
  - Rol **colaborador** (`20261105000000` + `20261106000000`).
  - Recupero de contraseña por DNI o mail desde `login-dni` (`action: 'reset'`), sin revelar si la cuenta existe y con límite de intentos (tabla `recupero_intentos`).
  - Divisiones: sólo admin las crea/edita (`20261108000000`, índice único de `recibe_adultos` por deporte + rama).
  - Portería: QR TOTP de un solo uso, accesos denegados y modo sin conexión.
  - `profiles` con fila de socio no se puede borrar (trigger).
  - Equipos duplicados (T16): limpieza corrida a mano el 2026-11-03 (backup `2026-11-02-22-48-24`). Se borraron los 8 duplicados, ninguno tenía mesas ni resultados, y quedó creado el índice único `equipos_division_nombre_key`. La app crea equipos con upsert (`app/lib/equiposPartido.ts`).
  - Registros de lesiones (T22): borrados el 2026-11-03 después del export (3 registros, CSV en `~/backups-uncas/`). Las tablas, la RLS y los protocolos quedan.
  - Auth (T17, 2026-11-03): el rate limit de inicios de sesión y altas pasó de 30 a 300 cada 5 min. Además se cargó `RECUPERO_HMAC_KEY`, la clave propia del límite de recupero.
  - Guard de roles (PR #56, migración `20261109000000` aplicada el 2026-11-04): subcomisión sólo puede poner o quitar los roles de staff que gestiona (coordinador, entrenador, colaborador, manager, subcomisión) y no puede cambiar roles, rol ni activo de una cuenta admin. Antes podía darse `admin` a sí misma desde el panel web. Detalle en `odd/tasks/guard-roles-subcomision.md`.
- Club de beneficios (2026-11-05, PR #58, migración `20261110000000` aplicada): tabla `beneficios` (locales adheridos con descuento, rubro, condiciones, vigencia, contactos) + bucket público `beneficios`. El socio y el tutor entran desde un aviso en el Carnet ("Tus beneficios · N locales adheridos", oculto si no hay ninguno) a la lista (búsqueda, rubros, destacados) y al detalle (Maps, WhatsApp, Instagram, web, "MOSTRAR MI CARNET", aviso si no está al día). En el local se valida mostrando el carnet. Mergeado y en OTA (grupo `fdec95c2`, 2026-11-05). Detalle en `odd/tasks/club-beneficios.md`.
- Rol **`beneficios`** (2026-11-07, PR #60, migración `20261111000000` aplicada, `admin-usuarios` deployada, OTA `340de106`): las encargadas del club de beneficios cargan los beneficios desde `<club-domain>/beneficios`. Rol sólo web: el acceso se decide por tener el rol en `roles[]` (`tiene_rol_beneficios()`), no por el rol activo, así que siguen con `rol = 'socio'` y la app las trata como socias. Sólo admin asigna el rol; Subcomisión y Secretaría no tienen nada que ver con beneficios. Detalle en `odd/tasks/rol-beneficios.md`.
- Rol **`pileta`** (2026-11-20, PR #69, deployado 2026-11-23: migración `20261120000000` aplicada, `socios-qr` v23 y `admin-usuarios` v31 deployadas, OTA `b0c99a89`): lector de la entrada de la pileta. Usa el escáner de Canchero (atendido, cámara trasera, título "PILETA · SCANNER") y `socios-qr` sólo deja pasar a quien tiene un servicio activo con "pileta" en el nombre (catálogo: fila "Pileta", monto 0; un Cliente Gimnasio no pasa por su categoría). Desde 2026-11-25 Secretaría carga la temporada en NUVIX con el concepto «Socio con Temporada Abonada» e `importar-servicios` la espeja en el servicio "Pileta" (como Gimnasio: un "Pileta" tildado a mano que no esté en NUVIX aparece como baja en la vista previa). Sin turnero, sin código de un solo uso y sin invitados. Los accesos quedan con `punto = 'pileta'`. Sólo admin asigna el rol. La regla de servicio por rol vive en `supabase/functions/socios-qr/servicio-por-rol.ts`. Falta que Secretaría asigne el servicio a los socios, que admin cree la cuenta del lector y probarlo en un teléfono (socio con y sin "Pileta"). Pendiente: fecha de fin de temporada y cómo entran los no socios. Detalle en `odd/tasks/lector-pileta.md`.
- Reservas de canchas de tenis (reemplaza el sistema de reservas anterior; 2026-11-24, PR #71–#77, migración `20261112000000` aplicada, `tenis-invitados` y `tenis-cron` (`--no-verify-jwt`) y `tenis-gestion` deployadas, cron `tenis-cron` cada 5 min). **Lanzado el 2026-11-25** tras el comunicado a los socios: `FEATURES.tenis = true` en app y web (PR #81), OTA `911c70a2`. Los socios reservan desde el botón **RESERVAR** de la Agenda (PR #79): arriba de todo, lo ve quien tiene gimnasio o es socio activo (tenis es para todos los socios); con los dos elige Gimnasio o Tenis; Tenis abre la pantalla de reservas en una hoja aparte y, antes de confirmar, un aviso de sanciones. Gimnasio, por ahora, muestra "Las reservas de turno no están activas. Podés ir al gimnasio con normalidad." (`FEATURES.turneroGimnasio = false`; el turnero sigue en el código). Gestora: Caro Demaría (roles `socio,subcomision`, `deporte = 'tenis'`; entra a "Canchas" cambiando a Subcomisión en Mi perfil › VISTA ACTIVA). Canchero: Leandro Fernandez. 8 canchas, turnos de 30 min de 08 a 22, singles 1 h y dobles 1 h 30, inicio real 5 min después. Por titular: reservas por día (hoy 2), 2 activas (dejan de contar al terminar el turno), hasta 2 días antes; cancelar hasta X h antes (hoy 0: hasta el inicio; la devolución es en efectivo por administración). Todo eso lo cambia Caro en Canchas › Reglas. Precio por jugador: socio $9.000 / $10.000, no socio $16.000 / $18.000; con "Carnet Tenis" el primer turno del día es gratis y el segundo se paga como socio. Jugadores elegidos del padrón (sin texto libre). Si no se presentan, paga el titular por todos y suma infracción (la primera se perdona; después, suspensión con los días que decida la comisión). "Optimizador" fijo: no se puede dejar media hora suelta, salvo reservas del mismo día y las telefónicas de la gestora. Invitados no socios reservan en `<club-domain>/tenis/reservar`: confirman por mail (si no, se descarta) y suben el comprobante de transferencia al alias `uncas.tenis.macro` hasta 3 h antes. La gestora (subcomisión con `profiles.deporte = 'tenis'`, o admin) maneja todo desde la pestaña "Canchas" de la app (grilla con los colores por tipo de reserva, bloques recurrentes, reservas telefónicas, comprobantes, sanciones, reglas). Rincón del Hincha, torneos y Viumi quedan para después. Detalle y reglas en `odd/tasks/reservas-tenis.md`.
- Tenis, segunda etapa (2026-11-26/27, PR #88–#96, migraciones `20261128000000`–`20261203000000` aplicadas, `tenis-gestion`, `tenis-invitados` y `tenis-cron` deployadas, última OTA `2b2e0863`), copiando el sistema de reservas que el club usaba antes:
  - Grilla: las 8 canchas entran en el teléfono con los nombres de todos los jugadores (también los ve el socio), encabezado fijo, navegador de días, vista semanal de disponibilidad y botón PANTALLA COMPLETA (grilla girada 90°, sin módulo nativo; el giro real del teléfono necesita un build nativo). El socio ve 7 días (`dias_vista`) y reserva hasta 2 antes.
  - Reglas: horario por día (`tenis_horarios`: lunes a viernes de 8 a 22, sábado de 9 a 22, domingo de 10 a 17), comentario, "Socio a designar", invitado del socio sólo con nombre y apellido, precio antes de confirmar (`tenis_cotizar`), no se pueden jugar dos turnos seguidos (`turno_seguido`; staff exento). La excepción del mismo día del optimizador se mantiene (confirmado 2026-11-27).
  - Caro: listado de reservas con exportación, historial de cada reserva, canceladas, cancelar una o varias, cobro del no-show, 7 reportes, cartelera de tenis (push + mail), bloques en varias canchas, editar cualquier bloque (los puntuales cancelan y avisan las reservas que pisan), push "Cancelación tardía" si un socio cancela con menos de `aviso_cancelacion_horas` (hoy 3; también le llega a admin).
  - Canchero: diferencias y no-show en el check-in, línea "Carnet Tenis · Nº turno de hoy" para saber si cobrar, comprobantes y ajustes, extensión en cualquier cancha libre.
  - Detalle en `odd/tasks/tenis-paridad.md`. El repo no nombra al sistema anterior (PR #89).
- Paneles web Next.js separados para subcomisión, secretaría, Gimnasio (accesos) y Buffet (promos) — Vercel, dominio `<club-domain>`.

**Estado de las stores (actualizado 2026-10-18):**
- **Android:** versión 16 (1.0.8, familiar/tutor) **publicada** en el track de Producción de Google Play (7/10). **1.0.9** (2026-10-14, PR #28: copiar alias, `expo-image`): `.aab` del build EAS `fe0b89ca` subido a mano a Play Console por Agus (el submit de Android no está configurado en `eas.json`).
- **iOS:** versión 1.0.8 (build 22) **publicada** en el App Store (8/10). **1.0.9 (build 23)** enviada a revisión 2026-10-14 con publicación automática al 100 % al aprobarse ("Automatically release this version").
- **OTA sobre 1.0.8** (2026-10-08, `eas update --branch production`, Android + iOS): pestaña "Jugadores" del coordinador (divisiones por edad).
- **OTA sobre 1.0.8** (2026-10-09, `eas update --branch production`, Android + iOS, grupo `36c30c7b`): Manager crea viajes/tercer tiempos, eventos con varias divisiones, monto sugerido en cobranzas. Las OTA se publican desde el checkout principal (necesitan `app/.env.local`, que los worktrees no tienen).
- **OTA sobre 1.0.8** (2026-10-09, grupo `02918d37`, desde `main` tras el PR #16): pestaña Noticias de Subcomisión (título, descripción, imagen + push a socios); Crónica abre notificaciones.
- **OTA sobre 1.0.8** (2026-10-12, grupo `31406ae9`, desde `main` tras el PR #19): pestaña Egresos del Manager y pestaña Eventos de Subcomisión (cobros + egresos por división).
- **OTA sobre 1.0.8** (2026-10-14, grupo `60df6f11`, desde `main` tras el PR #23): auditoría UX del socio (cuotas, contraste, navegación, baja de cuenta, nombre del padrón).
- **OTA sobre 1.0.8** (2026-10-14, grupo `ec79a672`, desde `main` tras el PR #25): follow-ups de la auditoría (contraste de "CERRAR SESIÓN", carnet de cliente gimnasio con el QR compartido); `admin-socios` deployada (el alta manual completa `nombre_padron`).
- **OTA sobre 1.0.8** (2026-10-14, grupo `2b324c22`, desde `main` tras el PR #26): el botón "SOLICITAR BAJA DE LA CUENTA" abre `<club-domain>/eliminar-cuenta` en vez de mandar la solicitud in-app. Es la última OTA sobre 1.0.8.
- **OTA sobre 1.0.9** (2026-10-18, `eas update --branch production` desde `main` tras los PR #30 y #31, corrida por Agus): actividades en el calendario y pestaña Agenda del socio. Sólo llega a la 1.0.9 (`runtimeVersion` = `appVersion`).
- **OTA sobre 1.0.9** (2026-10-18, desde `main` tras el PR #33, corrida por Agus): la Agenda muestra sólo los próximos 7 días.
- **OTA sobre 1.0.9** (2026-11-02, desde `main` tras el PR #51, corrida por Agus): auditoría UX del resto de los roles (PR #44–#51).
- **OTA sobre 1.0.9** (2026-11-05, grupo `fdec95c2`, desde `main` tras el PR #58): club de beneficios.
- **OTA sobre 1.0.9** (2026-11-07, grupo `340de106`, desde `main` tras el PR #60): la app oculta roles sólo web (`beneficios`) y cierra la sesión de una cuenta que sólo tiene roles web.
- **OTA sobre 1.0.9** (2026-11-23, grupo `b0c99a89`, tras el PR #69, publicada desde el worktree con el `app/.env.local` copiado; mismo árbol que `main`): lector Pileta.
- **OTA sobre 1.0.9** (2026-11-25, grupo `911c70a2`, desde `main` tras los PR #79 y #81, commit `16f2868`): lanzamiento de las reservas de tenis, botón RESERVAR en la Agenda y aviso de turnero del gimnasio inactivo.
- **OTA sobre 1.0.9** (2026-11-25, grupo `a9fca6a7`): editar reservas propias, reservas de tenis en la Agenda, push al socio sumado a una reserva, ajustes de cobro.
- **OTA sobre 1.0.9** (2026-11-27): grupo `823f67b4` (segunda etapa de tenis, PR #88), `00fc8d19` (encabezado de canchas en una fila en Android, PR #91), `b1ef3e64` (EDITAR/CANCELAR de la Agenda según el plazo configurado, PR #92), `70a1ce6f` (pantalla completa en la hoja del socio, PR #93) y `2b2e0863` (turnos seguidos, cancelación tardía, carnet en el check-in, editar bloques, PR #96, commit `6cf1faa`). Es la última OTA: cubre todo `main` a esa fecha.
- URLs de la ficha de App Store migradas a `<club-domain>` (2026-10-07): soporte `https://<club-domain>/soporte` y política de privacidad `https://<club-domain>/privacidad`.

**Pendiente / backlog** (sin detalle acá — ver `historial.md` o memoria de proyecto):
- Release 1.0.9: confirmar la aprobación de Apple y el estado del release en Play Console. Desde el merge del PR #28 (`runtimeVersion` = `appVersion`), las OTA desde `main` sólo llegan a la 1.0.9: la 1.0.8 ya no recibe updates. El agente de Chrome no puede leer Play Console con la sesión personal del dev (la cuenta de desarrollador es otra).
- Auditoría UX (deploy 2026-11-02), acciones de Agus:
  - Test de carga de T17 (35 logins en 5 min): después de migrar la base a la cuenta del club.
  - Probar en un teléfono: login y recupero por DNI, y mirar en los logs de `login-dni` que llegue `cf-connecting-ip` (sin él no hay límite por IP).
- Auditoría UX, código pendiente:
  - Usuarios (web): cambiar un rol de staff que subcomisión no maneja cierra el editor sin guardar ni avisar.
  - Tanda 3 (build nativo): `expo-haptics` en el escaneo de portería y en la asistencia del entrenador.
- Integración Banco Macro (reemplazaría el alias manual de pago).
- Dar de baja el proyecto viejo de Vercel (`<web-url>`) — bloqueado hasta que Agus loguee Chrome con su cuenta personal. Antes, revisar las URLs de la ficha de Play Console (las de App Store ya apuntan a `<club-domain>`). Ese proyecto además deja un check "Vercel – web" en rojo en cada PR (no relacionado con los cambios).
- Probar en un teléfono con la 1.0.9 la Agenda (jugador de Mayores ve los 36 eventos; socio sólo con gimnasio ve el turnero; socio sin ninguno no ve la pestaña) y que el coordinador cree y cancele una actividad.
- Agenda: falta para el familiar/tutor (Agenda del menor, y "MI EQUIPO" del Calendario para el menor: `agenda_socio()` resuelve el socio logueado) y para Carnet Tenis (sin mapeo a divisiones de tenis). "MI EQUIPO" para el propio socio quedó resuelto en el PR #35.
- Probar el flujo de familiar/tutor (1.0.8) en un teléfono con un menor real.
- Familiar/tutor: herramienta en el panel de Secretaría para vincular a mano un segundo tutor o un hermano (hoy no pueden autoverificarse).
- Play Console: la optimización de código DEX (ofuscación 1 %) está debajo del umbral de Google — corregir antes de feb 2027 (activar minificación/R8 en el build Android).
- Supabase sigue en plan **Free** por decisión de Agus (2026-09-28, motivo económico): sin backups automáticos y con pausa tras 7 días de inactividad. Mitigación: `node scripts/backup-supabase.mjs` (requiere Docker Desktop abierto; guarda en `~/backups-uncas/`, fuera del repo) — correrlo semanalmente y SIEMPRE antes de un importador masivo. No respalda los archivos de Storage (fotos). Reevaluar Pro si crece el uso o pasa algo.
- Rotar la `service_role` key de Supabase (buen momento tras la transferencia del 2026-09-28; ojo con env vars de Vercel y scripts). **Más urgente desde 2026-09-30**: quedó pegada varias veces en el chat.
- Pendientes de la reconciliación de servicios (2026-09-30, ver `historial.md`): decidir si se borra un servicio de Rugby cargado a mano; revisar un DNI de 6 dígitos; confirmar que los 6 socios con contraseña reseteada a DNI pueden entrar (números de socio fuera del repo).
- Idea (no urgente): acción "resetear contraseña a DNI" en el panel de Secretaría. Hoy sólo se puede por script (`scripts/resetear-password-a-dni.mjs`) y el link del Dashboard de Supabase no llega a quien tiene mail sintético.
- Probar en la práctica login + reset de contraseña (Resend) + escaneo tras la transferencia de Supabase (2026-09-28); sólo se verificó DB/Auth health/Edge Functions/secrets por CLI.
- Decidir si se reconecta la integración GitHub de Supabase (hoy desconectada, no se usaba). Resuelto 2026-09-29: `agusmuzi79` quedó como **Developer** (no Owner) en la org Supabase nueva (`mudqyyrszmrmhedaeyue`) — sigue teniendo acceso por CLI/scripts y ya no cuenta como Owner contra el límite de 2 proyectos Free (eso bloqueaba reactivar `noisy_wallet`).
- Shop del club y alquiler del Rincón del Hincha / salón (lo gestiona Secretaría) — sin priorizar todavía. Las canchas de tenis ya están hechas (ver abajo).
- Reservas de tenis (lanzadas 2026-11-25), pendientes:
  - Probar en un teléfono: reservar y cancelar desde RESERVAR, el aviso de sanciones, la pestaña Canchas de Caro y el check-in del canchero; en iPhone con gimnasio y tenis, que al elegir una opción se abra la hoja (depende de `onDismiss`). Borrar las filas de prueba.
  - Probar en un teléfono la segunda etapa (PR #88–#96): grilla y pantalla completa, vista semanal, bloques en varias canchas y editar bloques, reportes, cartelera, push de cancelación tardía, turnos seguidos y la línea del carnet en el check-in.
  - Decidir si un "Socio a designar" ya cobrado que se reemplaza pasa el pago al jugador nuevo (hoy: devolución y cobro completo).
  - Los mensajes de `turno_seguido` desde la web de invitados salen sin el nombre (las Edge Functions no pasan el detalle).
  - Decidir si el check-in por QR valida el código TOTP del carnet (hoy no; una foto del QR de otro pasaría).
  - Regenerar `app/lib/database.types.ts`: los tipos de producción rompen `useEventos.ts` y `useFichajes.ts` (desfase previo); arreglar eso primero.
  - Menor: F11 (tests de textos de mail). F10 resuelto en el PR #88.
- Viumi (Banco Macro) para cobrar online reservas y cuotas: diseñado, sin implementar. Falta lo del tesorero (cuenta Viumi del club con botón de pago, credenciales de prueba y producción, comisiones, cómo se devuelve).
- 176 socios menores de 13 sin `cabecera_id` (link familiar) — sólo se resolvió puntualmente una familia (2026-09-18); decidir si conviene un fix masivo o ir caso por caso.
- Confirmar en la práctica (escaneo real en el gimnasio) el gate de servicio Gimnasio agregado al rol Gimnasio (2026-09-18) — deployado pero sin probar con un socio sin el servicio.
- Trader status de la UE (Digital Services Act) sin completar en App Store Connect — banner recurrente, no bloqueante fuera de la UE, sin resolver.

**Recordatorio de proceso:**
- Cada build nuevo de iOS subido con `eas submit` hay que agregarlo a mano al grupo de testers en TestFlight (App Store Connect → TestFlight → grupo → Builds → "+") — `eas submit` sólo sube el binario, no lo hace visible a nadie.
- Antes de cualquier `eas build --profile production` (iOS o `all`), correr `npm run version:bump` (desde `app/`) — bumpea el patch de `version` de forma incondicional, sin depender de chequear App Store Connect a mano. Ver `.claude/context/historial.md` (2026-09-17) o memoria `feedback-ios-tren-cerrado-eas`.

## Fuentes

- PRD: [`prd.md`](prd.md)
- Specs: [`openspec/specs/`](openspec/specs/)
- Migraciones: [`supabase/migrations/`](supabase/migrations/)
