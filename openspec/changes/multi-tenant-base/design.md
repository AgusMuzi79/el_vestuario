# Design: Base multi-tenant de El Vestuario

> Cambio `multi-tenant-base`. **Sólo diseño.** Todo bloque SQL o TypeScript de este documento es **ilustrativo** (muestra la forma, no es una migración ni código listo para copiar). Los conteos y nombres salen de [`inventario.md`](inventario.md), que se generó parseando `supabase/migrations/00000000000000_baseline.sql`, `supabase/functions/**`, `app/**` y `web/**`.
>
> Anexos: [`politicas-afectadas.md`](politicas-afectadas.md) (las 321 políticas, una por una, con comando y acción) y [`funciones-afectadas.md`](funciones-afectadas.md) (las 176 funciones con su estrategia de filtro por club).

## Índice

0. Decisiones en una tabla
1. Tabla `clubs` y `club_id NOT NULL` en todas las tablas de negocio
2. `get_club_id()` y reescritura de todas las políticas RLS (con tests de aislamiento)
3. Edge Functions con `service_role`: filtro manual por club
4. Planes y módulos (`club_modulos`)
5. Socio de más de un club — **Decisión pendiente del usuario**
6. Super-admin y onboarding de un club nuevo
7. Qué pasa de `CLUB_CONFIG`, feature flags y SQL hardcodeado a configuración por club
8. Estrategia de migración
9. Hallazgos de seguridad existentes
10. No objetivos
11. Preguntas abiertas

## 0. Decisiones en una tabla

| Tema | Recomendación | Alternativa descartada (motivo) |
|---|---|---|
| Columna de tenant | `club_id uuid NOT NULL` en 65 tablas (35 raíz + 30 hijo), FK a `clubs` | Derivar por JOIN (políticas lentas y frágiles; las 20 tablas sin políticas no tendrían dónde filtrar) |
| Integridad entre tablas | FK compuestas `(club_id, padre_id) → padre(club_id, id)` | Sólo trigger (no lo garantiza Postgres; un DEFINER podría cruzar clubes) |
| Aislamiento RLS | Una política **RESTRICTIVE** por tabla (`<tabla>_aislamiento_club`) + helpers club-aware | Editar cada una de las 321 políticas (más superficie, fácil olvidarlo en una política nueva) |
| `get_club_id()` | Lookup en `profiles` (o membresía activa) envuelto en `(select …)` | Claim en el JWT (más rápido pero se desactualiza hasta refrescar el token, §2.2) |
| Funciones DEFINER | Estrategia por función (Anexo B): `get_club_id()` en RPC de usuario, `p_club_id` obligatorio en las de cron/`service_role` | Pasarlas a INVOKER (cambia semántica de 150 funciones, muchas existen justamente para saltar RLS) |
| Edge Functions | `_shared/club-scope.ts` con `resolveClub*` + cliente `scoped()` + chequeo estático en CI | Confiar en revisión manual |
| Storage | Mismos 8 buckets, prefijo `<club_id>/` y restrictiva por prefijo | Un bucket por club (alta de club más pesada, políticas duplicadas) |
| Planes | `planes` / `modulos` / `plan_modulos` / `club_modulos` + `club_tiene_modulo()` en RLS y funciones | Flags en `clubs.config` (no hay forma de exigirlos en la base) |
| Identidad multi-club | **Decisión pendiente** (A / B / C, §5) | — |
| Tests de aislamiento | pgTAP con `supabase test db` | Reescribir los scripts psql (posible, pero sin el stack real) |
| Migración | Una migración nueva sobre el baseline (no hay datos productivos) con club por defecto | Expand → backfill → contract en varios deploys (innecesario hoy, §8) |

## 1. Tabla `clubs` y `club_id NOT NULL` en todas las tablas de negocio

### 1.1 Tablas nuevas de tenancy

| Tabla | Columnas principales | Notas |
|---|---|---|
| `clubs` | `id uuid PK`, `slug text UNIQUE` (minúsculas, `^[a-z0-9-]{3,40}$`), `nombre`, `nombre_corto`, `plan` (FK `planes`), `zona_horaria text NOT NULL`, `activo bool`, `config jsonb NOT NULL`, `created_at` | `config` guarda lo que no lee el SQL caliente: contacto, pagos, integraciones (ver §7). Validado con un CHECK que llama a `clubs_config_valida(jsonb)` (claves y tipos). |
| `club_parametros` | `club_id PK/FK`, `edad_menor_tutor int` (13), `dia_debito_respaldo int` (20), `margen_debito_dias int` (3), `dia_aviso_deuda int` (22), `dias_inactividad_gimnasio int` (20) | Valores que hoy están fijos en SQL o en Edge Functions (§7.3). Columnas tipadas porque las leen funciones SQL; una fila por club. |
| `club_branding` | `club_id PK/FK`, `logo_path`, `color_primario`, `color_secundario`, `fundacion`, `actualizado_at` | Extra **Personalización**. Sin tokens de Pizarra (no objetivo). Logo en bucket `club-branding` (público, `<club_id>/…`). |
| `deportes` | `codigo PK` (`rugby`, `hockey`, `tenis`, …), `nombre` | Catálogo de plataforma; reemplaza los CHECK fijos de `divisiones.deporte` y `profiles.deporte`. |
| `club_deportes` | `(club_id, deporte)` PK | Deportes que maneja cada club (hoy `CLUB_CONFIG.deportes`). |
| `club_contadores` | `(club_id, clave)` PK, `valor bigint` | Reemplaza la secuencia global `socios_numero_seq` (`clave = 'numero_socio'`). |
| `planes`, `modulos`, `plan_modulos`, `club_modulos` | ver §4 | |
| `plataforma_admins` | `user_id PK/FK auth.users` | Super-admin (§6). |
| Según decisión §5 | `club_membresias` (alternativas B y C) | No se crea hasta decidir. |

```sql
-- ilustrativo
create table public.clubs (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]{3,40}$'),
  nombre text not null,
  nombre_corto text not null,
  plan text not null references public.planes(codigo),
  zona_horaria text not null default 'America/Argentina/Buenos_Aires',
  activo boolean not null default true,
  config jsonb not null default '{}'::jsonb check (public.clubs_config_valida(config)),
  created_at timestamptz not null default now()
);
```

RLS de las tablas nuevas: `clubs`, `club_parametros`, `club_branding`, `club_deportes`, `club_modulos` se leen sólo para el club propio (`id = get_club_id()` / `club_id = get_club_id()`); se escriben sólo por super-admin (vía Edge Function de plataforma, §6) o, para `club_branding` y parte de `config`, por `admin` del club. `planes`, `modulos`, `plan_modulos`, `deportes` son de lectura para `authenticated`. `club_contadores` y `plataforma_admins` no tienen políticas (sólo DEFINER).

Lectura pública mínima: los flujos sin sesión (`tenis-invitados`, `registro-tutor`, `login-dni`, auto-registro) necesitan resolver `slug → club` y mostrar nombre/logo. Se expone con una RPC DEFINER `club_publico(p_slug)` que devuelve sólo `id, slug, nombre, nombre_corto, branding`, nunca `config`.

### 1.2 Clasificación de las 73 tablas

Sale de `inventario.md` §1. Regla: **raíz** = `club_id NOT NULL DEFAULT get_club_id()` (el default cubre inserts de usuarios; con `service_role` `get_club_id()` es NULL y el insert falla si la función no pasó el club: falla cerrada); **hijo** = `club_id NOT NULL` completado por trigger `asignar_club_id_desde_padre()` y protegido por FK compuesta al padre.

| Clase | Tablas |
|---|---|
| Raíz (35) | `accesos`, `beneficios`, `categorias_socio`, `division_automatica_config`, `divisiones`, `eventos`, `eventos_financieros`, `fechas_debito_automatico`, `gimnasio_config`, `gimnasio_franjas`, `gimnasio_franjas_excepciones`, `importaciones_deuda`, `importaciones_servicios`, `importaciones_socios`, `jugadores`, `noticias`, `notificaciones`, `profiles` (depende de §5), `protocolos`, `reconciliaciones_socios`, `recordatorio_eventos_envios`, `recordatorios_deuda_envios`, `servicios_opcionales`, `socios`, `solicitudes_baja`, `tenis_bloques`, `tenis_canchas`, `tenis_config`, `tenis_horarios`, `tenis_infracciones`, `tenis_invitados`, `tenis_novedades`, `tenis_reservas`, `tenis_suspensiones`, `terminos_versiones` |
| Hijo, copia del padre (30) | `asistencias`, `categorias_socio_historial`, `cobranzas`, `comprobantes_deuda`, `cuotas`, `documentos_fichaje`, `egresos_evento`, `equipos`, `eventos_financieros_divisiones`, `fichajes`, `gimnasio_faltas_eventos`, `gimnasio_reservas`, `gimnasio_turnos_fijos`, `items_pedido`, `lesiones`, `mesa_jugadores`, `mesas_de_partido`, `notificaciones_destinatarios`, `pagos_socios`, `pedidos`, `resultados`, `socio_servicios`, `tenis_avisos_gestores`, `tenis_avisos_jugadores`, `tenis_cobros_ajustes`, `tenis_reserva_jugadores`, `tenis_reservas_historial`, `terminos_aceptaciones`, `tutor_verificaciones`, `tutores_menores` |
| Derivada por FK, sin columna (2) | `push_tokens` (por usuario/dispositivo; `token` único global), `socios_secrets` (PK `socio_id`; sólo la tocan DEFINER/`service_role` que ya resuelven el socio dentro del club) |
| Plataforma, sin club (6) | `grtp_etapas`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas` (contenido estándar; si un club necesita editarlos pasan a por-club en otro cambio), `recupero_intentos`, `tenis_invitados_intentos` (rate limits por clave HMAC/IP) |

`terminos_versiones`: se propone **por club** (reglamento propio) con una versión de plataforma aparte para los T&C del producto en `legales/plataforma/…`; si se prefiere sólo T&C de plataforma, pasa a la clase "plataforma" y sus dos unicidades quedan globales (pregunta abierta §11).

Tablas hijo con dos padres posibles (`gimnasio_reservas`: `socio_id`/`franja_id`; `lesiones`: `jugador_id`/`division_id`; `tenis_infracciones`, `tenis_suspensiones`: `socio_id`/`invitado_id`): el trigger copia del primero no nulo y la FK compuesta se declara contra cada padre, de modo que los dos tienen que ser del mismo club.

```sql
-- ilustrativo: hijo con FK compuesta
alter table public.divisiones add constraint divisiones_club_id_id_key unique (club_id, id);
alter table public.equipos
  add column club_id uuid not null references public.clubs(id),
  add constraint equipos_division_mismo_club
    foreign key (club_id, division_id) references public.divisiones (club_id, id);
create trigger equipos_club_id before insert on public.equipos
  for each row execute function public.asignar_club_id_desde_padre('divisiones', 'division_id');
```

Las FK compuestas también se aplican entre tablas raíz que se referencian (`jugadores.division_id`, `eventos.division_id`, `noticias.division_id`, `socios.categoria_id`, `socios.cabecera_id`, `tenis_reservas.cancha_id`, `tenis_bloques.cancha_id`, `gimnasio_franjas_excepciones.franja_id`, `eventos_financieros.division_id`): así ninguna función, aunque sea DEFINER, puede guardar una referencia a una fila de otro club. Las FK a `profiles` (`creado_por`, `autor_id`, `subido_por`, …) quedan simples si `profiles` es global (alternativa B); con A o C también pueden ser compuestas.

### 1.3 Índices

- Toda columna `club_id` lleva índice (o es la primera columna de un índice compuesto o unicidad que ya la cubre).
- Las unicidades `(club_id, id)` que exigen las FK compuestas sirven también de índice para los JOIN de las políticas.
- Compuestos donde las consultas filtran por club y por otra columna (columnas verificadas en el baseline): `socios (club_id, numero_socio)` y `(club_id, dni)` (son las unicidades nuevas), `eventos (club_id, fecha)`, `noticias (club_id, created_at desc)`, `accesos (club_id, creado_en desc)`, `cuotas (club_id, periodo)`, `jugadores (club_id, division_id)`, `divisiones (club_id, deporte)`, `notificaciones (club_id, created_at desc)`, `tenis_reservas (club_id, inicio)`, `gimnasio_reservas (club_id, fecha)`, `profiles (club_id)`.
- El resto de índices compuestos se decide con `EXPLAIN` de las consultas reales de app/web en la base local con dos clubes sembrados (tarea 2.6), no a priori.

### 1.4 Unicidades (de `inventario.md` §1.2)

| Restricción actual | Nueva | Estado |
|---|---|---|
| `divisiones_recibe_adultos_unico (deporte, rama) WHERE …` | `(club_id, deporte, rama) WHERE activa AND recibe_adultos` | segura |
| `fechas_debito_automatico_fecha_key (fecha)` | `(club_id, fecha)` | segura |
| `gimnasio_franjas_sin_solape` (EXCLUDE) | agregar `club_id WITH =` | segura |
| `gimnasio_excepciones_fecha_general_uq (fecha) WHERE franja_id IS NULL` | `(club_id, fecha) WHERE franja_id IS NULL` | segura |
| `importaciones_deuda_fecha_corte_key (fecha_corte)` | `(club_id, fecha_corte)` | segura |
| `recordatorios_deuda_envios_un_envio_por_mes (mes) WHERE …` | `(club_id, mes) WHERE …` | segura |
| `socios_dni_key (dni)` | `(club_id, dni)` | segura |
| `socios_numero_socio_key (numero_socio)` | `(club_id, numero_socio)` + default desde `club_contadores` | segura |
| `tenis_canchas_nombre_key (nombre)` | `(club_id, nombre)` | segura |
| `tenis_invitados_dni_key (dni)` | `(club_id, dni)` | segura |
| `profiles_dni_unique (dni) WHERE dni IS NOT NULL` | A: `(club_id, dni)`; B: global (persona); C: global | **depende de §5** |
| `socios_profile_id_key (profile_id)` | A: sin cambio; B/C: `(club_id, profile_id)` | **depende de §5** |
| `solicitudes_baja_una_pendiente_por_perfil (profile_id) WHERE …` | A: sin cambio; B/C: `(club_id, profile_id) WHERE …` | **depende de §5** |
| `grtp_etapas_numero_key (numero)` | global (catálogo de plataforma) | depende de §1.2 (se propone global) |
| `terminos_versiones_una_activa (activo) WHERE activo` | `(club_id) WHERE activo` | depende de términos por club |
| `terminos_versiones_version_key (version)` | `(club_id, version)` | depende de términos por club |
| `accesos_id_cola_uq`, `pagos_socios_mp_payment_id_key`, `push_tokens_token_key`, `tenis_reservas_token_uq` | sin cambio (globales a propósito) | — |

PK de los singleton (`inventario.md` §1.1): `gimnasio_config`, `division_automatica_config`, `tenis_config` pasan a PK `club_id` (se quitan `id` y su CHECK); `tenis_horarios` a PK `(club_id, dia_semana)`. Las funciones que hoy leen "la" fila (`gimnasio_*` con "gimnasio_config no tiene fila (id = 1)", `_division_automatica_activa`, `tenis_config_json`, `_shared/tenisNotificar.ts` con `maybeSingle()`) pasan a leer `where club_id = v_club`. El alta de club crea esas filas (§6).

CHECK con valores de dominio (`inventario.md` §1.2, último párrafo): `divisiones_deporte_check` y `profiles_deporte_check` pasan a FK a `deportes(codigo)` + validación de que el deporte está en `club_deportes` del club (trigger). El resto (`divisiones.categoria/rama/linea`, roles, `mesa_jugadores.rol_en_mesa`, `eventos_financieros.tipo`, `pagos_socios.forma_pago`, `beneficios.rubro`, `comprobantes_deuda.concepto`) queda como dominio de plataforma en este cambio.

## 2. `get_club_id()` y reescritura de todas las políticas RLS

### 2.1 El helper

```sql
-- ilustrativo (alternativas A y C: el club está en profiles)
create function public.get_club_id() returns uuid
language sql stable security definer set search_path = public as $$
  select p.club_id from public.profiles p where p.id = auth.uid()
$$;

-- ilustrativo (alternativa B: club activo de la sesión + membresía vigente)
--   select m.club_id from public.club_membresias m
--    where m.user_id = auth.uid() and m.activa
--      and m.club_id = public.club_activo_de_sesion();
```

Contrato común a todas las alternativas: devuelve el club del llamador o NULL; NULL nunca matchea ninguna fila (`club_id = NULL` es NULL ⇒ falso), así que un usuario sin club no ve nada. `service_role` y cron tienen `auth.uid()` NULL ⇒ `get_club_id()` NULL ⇒ las funciones que ellos llaman reciben el club por parámetro (§2.5).

### 2.2 JWT custom claim vs lookup en `profiles`

`get_rol()` ya está en 277 políticas y hace un lookup en `profiles` por `auth.uid()`; el baseline ya lo envuelve como `( SELECT get_rol() )` en la mayoría de las políticas (Postgres lo evalúa como initPlan, una vez por sentencia y no por fila). `get_club_id()` agrega un lookup del mismo tipo (PK de `profiles`).

| Criterio | Lookup en `profiles` / membresía | Claim en el JWT (Custom Access Token Hook) |
|---|---|---|
| Costo por sentencia | 1 lectura por PK por helper (initPlan); en la práctica, página en caché | 0 lecturas (`auth.jwt() ->> 'club_id'`) |
| Revocación / cambio de club | inmediata | hasta que el token se refresque (por defecto 1 h) o se fuerce `refreshSession()` |
| Cambio de club activo (alternativa B) | escribir la sesión activa y listo | requiere refrescar el token tras el cambio; si no, el cliente sigue en el club viejo |
| Superficie | ninguna nueva | un hook más en Auth; si falla, el login falla |
| Consistencia con `get_rol()` | igual mecanismo | distinto mecanismo que el rol, salvo que el rol también vaya al claim |

**Recomendación**: lookup, envuelto siempre en `(select get_club_id())`. El costo es del mismo orden que el de `get_rol()`, que ya se paga. Se mantiene la firma `get_club_id()` para poder pasar a claim después sin tocar políticas, y en ese caso se valida igual la membresía (el claim sólo elige el club; no se confía en él para la autorización). Optimización opcional, compatible con ambas: un único helper `ctx()` que devuelva `(club_id, rol)` en una sola lectura y que `get_rol()`/`get_club_id()` lean de él.

### 2.3 Patrón de reescritura: una RESTRICTIVE por tabla

Las 321 políticas existentes son PERMISSIVE. Se agrega, por cada tabla con `club_id`, una política **RESTRICTIVE** que Postgres combina con AND con todas las permisivas:

```sql
-- ilustrativo
create policy socios_aislamiento_club on public.socios
  as restrictive for all to authenticated, anon
  using (club_id = (select public.get_club_id()))
  with check (club_id = (select public.get_club_id()));
```

| Opción | A favor | En contra |
|---|---|---|
| **RESTRICTIVE por tabla (recomendada)** | 65 políticas nuevas en vez de 291 ediciones; una política permisiva nueva no puede "olvidarse" del club; se audita con una consulta a `pg_policies`; no cambia la lógica de rol existente | Semántica menos conocida; hay que testear que ninguna permisiva quede sin efecto |
| Agregar `club_id = get_club_id()` a cada política | Cada política se lee completa | 291 ediciones + 30 de Storage; cada política futura tiene que acordarse |

La lista completa, con su comando y acción, está en [`politicas-afectadas.md`](politicas-afectadas.md) (Anexo A): las 291 de `public` (113 SELECT, 60 INSERT, 54 UPDATE, 51 DELETE, 13 ALL) agrupadas por tabla y las 30 de `storage.objects` agrupadas por bucket. Cada una queda marcada con su mecanismo: **R** (cubierta por la restrictiva), **H** (usa helpers que pasan a ser club-aware), **T** (hoy `USING (true)`, queda abierta sólo dentro del club), **P** (tabla de plataforma) y **S** (Storage).

Cambios de texto que sí hacen falta, además de la restrictiva:

- Las 9 políticas `USING (true)` (`inventario.md` §2): quedan acotadas por R; se revisa si alguna debería además restringirse por rol (p. ej. `importaciones_deuda.authenticated_select_importaciones` deja ver las corridas a todo usuario del club).
- Las 2 políticas que leen `profiles` directo sin helper pasan a usar el helper (si no, con alternativa B leerían el rol global).
- En las 4 tablas de plataforma (`grtp_etapas`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`) las políticas de escritura `admin` pasan a `es_superadmin()`: un admin de un club no debe editar contenido que ven todos.
- Las 20 tablas con RLS y 0 políticas reciben igual la restrictiva (sigue sin haber permisivas, así que siguen cerradas) y su protección real está en las funciones (§2.5).

Test estructural asociado (§2.7): toda tabla de `public` con columna `club_id` tiene exactamente una política restrictiva `*_aislamiento_club` con esa expresión, y toda tabla sin `club_id` está en la lista blanca de plataforma/derivadas.

### 2.4 Helpers de rol club-aware (`inventario.md` §3.2)

| Helper | Cambio |
|---|---|
| `get_rol()` | A: sin cambio (profile por club). B/C: rol de la membresía del club activo. |
| `get_socio_id()` | `socios.id` por `profile_id = auth.uid()` **y** `club_id = get_club_id()` |
| `get_deporte_subcomision()`, `tiene_acceso_deporte(text)`, `deportes_del_usuario()` | deporte de la membresía/profile del club activo; `deportes_del_usuario()` filtra `divisiones.club_id = get_club_id()` |
| `tiene_acceso_division(uuid)` | además exige `divisiones.club_id = get_club_id()` |
| `tiene_rol_beneficios()`, `es_gestor_tenis()`, `tenis_perfil_gestor()`, `es_canchero()`, `tenis_perfil_staff()` | roles del club activo |
| `tutor_menores_ids()` | `tutores_menores.club_id = get_club_id()` |
| `dependientes_menores_13_ids()` | hereda de `get_socio_id()`; la edad sale de `club_parametros.edad_menor_tutor` |
| nuevos | `get_club_id()`, `es_superadmin()`, `club_tiene_modulo(text)` |

### 2.5 Funciones SECURITY DEFINER

Las 150 DEFINER saltan la RLS (la restrictiva no las protege). [`funciones-afectadas.md`](funciones-afectadas.md) (Anexo B) lista las 176 funciones con su estrategia; las DEFINER se reparten así: **U** 90 (RPC de usuario), **S** 29 (llamadas con `service_role` o cron), **HR** 13 (helpers de rol), **TG** 12 (triggers que propagan) y **TG (guard)** 6.

- **U**: al inicio `v_club := get_club_id(); if v_club is null then raise …`; cada `select/update/delete` lleva `and club_id = v_club`; los ids recibidos (`p_reserva_id`, `p_division_id`, …) se validan contra `v_club`. Con las FK compuestas (§1.2) un insert que mezcle clubes falla igual, pero las lecturas necesitan el filtro.
- **S**: firma nueva con `p_club_id uuid` obligatorio y primero. Si `auth.uid()` no es NULL (la llama también un usuario), se exige `p_club_id = get_club_id()`. Se revoca `EXECUTE` a `anon`/`authenticated` en las que sólo usa `service_role` (`tenis_procesar`, `pase_de_temporada`, `reclamar_recordatorios_eventos`, outbox de tenis, `importar_deuda_nuvix`, …).
- **TG**: `NEW.club_id` se copia a las filas que se insertan en otras tablas (`categorias_socio_log_precio`, `sync_eventos_financieros_division`, los `tenis_avisos_*`, `tenis_historial_*`, `trg_*_asignar_division`, `sync_profile_dni`).
- **TG (guard)**: los 6 guards (`guard_cuota_update`, `guard_evento_financiero_update`, `guard_profile_role_update`, `guard_socio_nombre_padron_update`, `guard_socio_sexo_update`, `guard_socio_update`) rechazan `NEW.club_id <> OLD.club_id`.
- Las INVOKER que insertan (`crear_evento_financiero`, `fichar_jugador`, `guardar_mesa`) quedan cubiertas por el default/trigger de `club_id`; `registrar_intento_recupero` escribe en una tabla de plataforma (sin cambio).

La clasificación U/S se tomó del inventario (§4 y §6, detección por regex); la tarea 4.1 la confirma leyendo cada invocación antes de cambiar firmas.

### 2.6 Triggers

- **Nuevo** `impedir_cambio_club_id()` como `BEFORE UPDATE OF club_id` en las 65 tablas con `club_id`: rechaza el cambio para cualquier rol (incluido `service_role`); mover datos entre clubes no es una operación del producto. Si algún día hace falta, se hace con una función de plataforma que desactiva el trigger dentro de una transacción auditada.
- **Nuevo** `asignar_club_id_desde_padre(tabla, columna)` en las 30 tablas hijo (`BEFORE INSERT`), más la FK compuesta.
- Los 6 guards anti-escalada ya eximen `auth.uid() IS NULL` (`inventario.md` §3.3): esa exención sigue, pero el chequeo de `club_id` se pone **antes** de la exención.
- `impedir_borrar_profile_de_socio`: con A/C sin cambio; con B, compara también el club de la membresía (un profile global no se borra mientras tenga socio en algún club).
- Los 26 `set_updated_at` no cambian.

### 2.7 Tests de aislamiento

Objetivo: para cada tabla con `club_id`, cada rol relevante y cada bucket, un usuario del club A no lee, no inserta, no actualiza y no borra nada del club B; y ninguna RPC devuelve o modifica datos de B.

| Harness | A favor | En contra |
|---|---|---|
| **pgTAP con `supabase test db` (recomendado)** | Corre contra el stack local real (baseline + Auth + Storage, sin stubs); se puede recorrer el catálogo (`pg_policies`, `information_schema.columns`) y generar los casos por tabla; salida TAP para CI; aserciones `throws_ok`/`is`/`results_eq` | Aprender pgTAP; necesita el stack local (Docker) en CI; los 24 scripts actuales no corren tal cual (usan `\set`/`\ir`) |
| Reescribir los scripts psql de `supabase/tests/` | Convenciones conocidas (`t_fallos`, ROLLBACK, Postgres 17 en Docker) | Usan stubs de `auth`/`storage` y `\ir` de migraciones que ya no existen (`docs/SCRUB_REPORT.md`); hay que reescribirlos igual; no ejercitan el Storage real |

Recomendación: **pgTAP** para la suite nueva de aislamiento (`supabase/tests/database/aislamiento/*.test.sql`). Los 24 escenarios psql existentes se portan a pgTAP en un cambio aparte, priorizando los de roles (`guard_roles_subcomision`, `rol_*`), porque hoy no corren.

Estructura (ilustrativa):

1. **Fixture**: dos clubes (`demo-a`, `demo-b`) con al menos una fila en cada tabla con `club_id` y un usuario por rol en cada club (los 15 roles de `profiles_rol_check`).
2. **Estructural**: toda tabla con `club_id` tiene la restrictiva; ninguna tabla de negocio carece de `club_id` (lista blanca: 6 plataforma + 2 derivadas); toda DEFINER de la clase S tiene `p_club_id` como primer argumento; toda tabla con `club_id` tiene el trigger `impedir_cambio_club_id`.
3. **Lectura**: para cada rol de A y cada tabla, `select count(*) from <tabla> where club_id = <B>` = 0 (generado con SQL dinámico desde el catálogo).
4. **Escritura**: insert con `club_id = <B>` ⇒ error; update de una fila de A a `club_id = <B>` ⇒ error; delete de filas de B ⇒ 0 filas.
5. **RPC**: cada función U llamada como usuario de A con ids de B ⇒ error o vacío (tabla de casos por función, Anexo B).
6. **Storage**: como usuario de A, `storage.objects` con `foldername[1] = <B>` ⇒ 0 filas en los buckets privados; subir a `<B>/…` ⇒ error; `createSignedUrl` de un path de B ⇒ error.
7. **Edge Functions**: tests Deno contra el stack local por función (§3.4).

```sql
-- ilustrativo (pgTAP)
select tests.autenticar_como('entrenador', 'demo-a');
select is(tests.filas_de_otro_club('public.asistencias', 'demo-b'), 0::bigint,
          'entrenador de A no ve asistencias de B');
select throws_ok($$ insert into public.noticias (titulo, cuerpo, club_id)
                    values ('x', 'y', tests.club('demo-b')) $$, '42501');
```

### 2.8 Storage

Los 8 buckets se mantienen; cambia el path a `<club_id>/<path actual>` (`inventario.md` §5):

| Bucket | Path nuevo | Política |
|---|---|---|
| `beneficios` (público) | `<club_id>/<beneficio_id>/…` | restrictiva por prefijo para escribir; lectura pública por URL |
| `comprobantes` | `<club_id>/<socio_id>/…` | chequeos de `get_socio_id()` / `tutor_menores_ids()` pasan a `foldername[2]` |
| `fichajes` | `<club_id>/<jugador_id>/…` | **políticas nuevas** (hoy no tiene, §9) |
| `legales` (público) | `<club_id>/…` y `plataforma/…` | escribir: admin/subcomisión del club en su prefijo; super-admin en `plataforma/` |
| `noticias-imagenes` (público) | `<club_id>/<autor_id>/…` | chequeo de buffet pasa a `foldername[2] = auth.uid()` |
| `protocolos` | `<club_id>/<ts>.<ext>` | SELECT pasa a exigir prefijo del club (hoy abierto a todo `authenticated`) |
| `socios-fotos` | `<club_id>/<socio_id>/foto.jpg` | SELECT pasa a exigir prefijo del club y ser dueño, titular o tutor del menor (`dependientes_menores_13_ids()`, `tutor_menores_ids()`) o staff (hoy abierto) |
| `tenis-comprobantes` | `<club_id>/<reserva_id>/…` | sigue sin políticas (sólo `service_role`); `tenis_invitado_comprobante` valida `<club_id>/<reserva_id>/%` |
| `club-branding` (nuevo, público) | `<club_id>/logo.<ext>` | escribir admin del club / super-admin |

```sql
-- ilustrativo
create policy objetos_aislamiento_club on storage.objects as restrictive
  for all to authenticated
  using (bucket_id not in ('beneficios','comprobantes','fichajes','legales','noticias-imagenes',
                           'protocolos','socios-fotos','tenis-comprobantes','club-branding')
         or (storage.foldername(name))[1] = (select public.get_club_id())::text
         or (bucket_id = 'legales' and (storage.foldername(name))[1] = 'plataforma'))
  with check (bucket_id not in (/* misma lista */)
         or (storage.foldername(name))[1] = (select public.get_club_id())::text);
```

Buckets públicos: el prefijo ordena, pero la URL pública se sirve sin RLS. El `club_id` es un UUID (no adivinable) y el contenido de esos tres buckets está pensado para ser visto por socios; se acepta. Si un club exige privacidad de sus noticias, ese bucket pasa a privado con URLs firmadas (otro cambio).

Columnas que guardan paths (`socios.foto_path`, `noticias.imagenes`, `noticias.imagen_path`, `protocolos.storage_path`, `documentos_fichaje.storage_path`, `tenis_reservas.comprobante_path`, `terminos_versiones.pdf_path`, `beneficios.logo_url`/`imagen_url`): como no hay datos productivos, no hay que mover objetos; sólo cambiar el código que arma el path (`app/hooks/useSobre.ts`, `app/hooks/useFichajes.ts`, `app/hooks/useProtocolos.ts`, subida de noticias en app y web, `web/app/(beneficios)/beneficios/page.tsx`, `tenis-invitados`) y el seed.

## 3. Edge Functions con `service_role`: filtro manual por club

Las 21 funciones crean el cliente con `SUPABASE_SERVICE_ROLE_KEY` (`_shared/supabase-admin.ts`) y saltan la RLS y la restrictiva. Cada una resuelve el club por una de cinco vías:

- **jwt**: `auth.getUser(token)` → profile/membresía activa → `club_id`.
- **cron**: recorre `clubs where activo` (y con el módulo requerido) y procesa uno por vez.
- **slug**: flujo público; el club viene en la URL (`/c/<slug>/…`) o en el body, resuelto con `club_publico(slug)`.
- **token**: el club sale de la fila que el token identifica (p. ej. `tenis_reservas.club_id` por `confirmacion_token_hash`).
- **webhook**: el club sale de la metadata del pago (`external_reference`), nunca del body sin verificar.

### 3.1 Las 21 funciones

| # | Función | Auth hoy | Resolución del club | Riesgo si no filtra | Cambio |
|---|---|---|---|---|---|
| 1 | `actualizar-mi-mail` | JWT | jwt | bajo (sólo el usuario propio) | mail sintético con club (§5) |
| 2 | `admin-socios` | JWT secretaría/admin | jwt; validar `socios.club_id` del id recibido | alto: editar/validar foto de socio de otro club | `scoped()` + chequeo del id |
| 3 | `admin-usuarios` | JWT subcomisión/admin | jwt; validar club del usuario destino | crítico: crear, cambiar roles o borrar cuentas de otro club | `scoped()`; roles permitidos por plan (§4); alta de usuario con `club_id` |
| 4 | `aviso-inactividad-gimnasio` | cron | cron (clubes con `gimnasio`) | medio: mezcla de socios en un envío | `forEachClub('gimnasio')`; 20 días desde `club_parametros`; servicio por `servicios_opcionales.tipo` |
| 5 | `gimnasio-turnos` | JWT socio | jwt → socio del club | alto: reservar en franjas de otro club | RPC `gimnasio_*` con club; zona horaria del club |
| 6 | `gimnasio-turnos-admin` | JWT staff | jwt | alto: editar franjas/config de otro club | idem; `requireModulo('gimnasio')` |
| 7 | `gimnasio-turnos-fijos` | cron | cron (clubes con `gimnasio_turnero`) | medio: una config para todos | `p_club_id` a `gimnasio_materializar_fijos`/`gimnasio_procesar_faltas` |
| 8 | `importar-deuda` | JWT secretaría | jwt → `p_club_id` a `importar_deuda_nuvix` | crítico: matcheo por `cod_cliente`/`numero_socio` pisa otro club | `p_club_id`; categorías exentas por flag |
| 9 | `importar-servicios` | JWT secretaría | jwt | crítico: `numero_socio` no es único entre clubes | `scoped()` en todo lookup |
| 10 | `importar-socios` | JWT secretaría | jwt | crítico: matcheo por `dni`; mail sintético colisiona | `scoped()`; parser por integración del club (§6.3); mail sintético con club |
| 11 | `login-dni` | público | slug (A/C) o ninguna (B, DNI global) | alto: DNI ambiguo entre clubes | **depende de §5** |
| 12 | `notifications` | JWT | jwt | alto: push a destinatarios de otro club | `scoped()`; `FEATURE_LESIONES` → `club_tiene_modulo('lesiones')` |
| 13 | `recordatorio-debito` | cron | cron (clubes con `cobro_cuotas`) | medio: calendario de débito global | `fechas_debito_automatico` por club |
| 14 | `recordatorio-deuda` | cron | cron (clubes con `morosidad`) | alto: lookup por `numero_socio` mezcla clubes | `_shared/recordatorio-deuda.ts` con `club_id`; día de aviso y zona horaria por club |
| 15 | `recordatorio-eventos` | cron | cron, o RPC que devuelve `club_id` por fila | bajo/medio: agrupar sesiones de clubes distintos | agrupar por `(club_id, sesión)`; zona horaria por club |
| 16 | `registro-tutor` | público | slug del club (o el club del socio menor encontrado dentro de ese club) | alto: DNI del menor ambiguo; tutor global | **depende de §5** para el profile del tutor |
| 17 | `socios-pagos` | JWT + webhook MP | jwt; webhook → `external_reference` = `<club_id>:<pago_id>` verificado contra `pagos_socios` | alto: un token MP para todos | token MP por club (§7.4); sin rediseñar el flujo |
| 18 | `socios-qr` | JWT lector/socio | jwt del lector | crítico: un escáner validaría carnets de otro club | lookup de `socios` acotado al club del lector (un carnet de otro club da "no encontrado"); el QR puede llevar el `club_id` sólo para mostrar "carnet de otro club" |
| 19 | `tenis-cron` | cron | cron (clubes con `tenis`) | medio: `tenis_procesar` y outbox globales | `p_club_id` en `tenis_procesar` y `tenis_avisos_*`; `tenisNotificar.ts` lee `tenis_config` por club |
| 20 | `tenis-gestion` | JWT gestor/canchero + anon | jwt | alto: audiencia de novedades y comprobantes de otro club | RPC con `p_club_id = club del JWT`; paths `<club_id>/…` |
| 21 | `tenis-invitados` | público (web) | slug en la URL pública para grilla/reserva; token → `tenis_reservas.club_id` para confirmar y subir comprobante | alto: grilla y reservas sin club | `p_club_id` en `tenis_invitado_*`; alias de pago de `tenis_config` del club |

`_shared` con acceso a base (`inventario.md` §4): `recordatorio-deuda.ts`, `tenisNotificar.ts`, `tutores.ts` reciben `clubId` como parámetro obligatorio; `recupero-intentos.ts` sigue global; `club.ts` se elimina (§7); `email.ts`, `tenisReglas.ts`, `recupero-password.ts`, `parse-padron-socios.ts` reciben el club resuelto.

### 3.2 Helper compartido `_shared/club-scope.ts`

```ts
// ilustrativo
export type ClubCtx = { clubId: string; slug: string; via: 'jwt' | 'cron' | 'slug' | 'token' | 'webhook' }

export async function resolveClubFromUser(req: Request): Promise<{ user: User; ctx: ClubCtx; rol: string }>
export async function resolveClubFromSlug(slug: string): Promise<ClubCtx>          // 404 si no existe o inactivo
export async function forEachClub(modulo: string | null, fn: (ctx: ClubCtx) => Promise<void>): Promise<Resumen>
export function requireModulo(ctx: ClubCtx, modulo: string): Promise<void>         // 403 'modulo_inactivo'

// Cliente acotado: única forma permitida de tocar tablas con club_id desde service_role.
export function scoped(ctx: ClubCtx) {
  return {
    from: (tabla: TablaConClub) => /* select/update/delete con .eq('club_id', ctx.clubId);
                                       insert/upsert agrega club_id = ctx.clubId */,
    rpc: (fn: RpcConClub, args: object) => admin.rpc(fn, { p_club_id: ctx.clubId, ...args }),
    storagePath: (bucket: Bucket, ...partes: string[]) => [ctx.clubId, ...partes].join('/'),
  }
}
// Acceso global explícito y listado (auth.admin, push_tokens por usuario, recupero_intentos,
// tenis_invitados_intentos, clubs, catálogos de plataforma):
export const plataforma = { /* … */ }
```

`forEachClub` procesa cada club en un `try/catch` propio (un club con error no frena a los demás) y devuelve un resumen por club para los logs.

### 3.3 Chequeo estático (lint)

Script `scripts/check-club-scope.ts` (Deno) que corre en CI y como pre-commit:

1. Falla si algún archivo de `supabase/functions/**` (salvo `_shared/club-scope.ts` y `_shared/supabase-admin.ts`) importa el cliente `service_role` crudo.
2. Falla si hay `.from('<tabla>')` o `.rpc('<fn>')` fuera de `scoped(…)` / `plataforma.…`.
3. La lista `TablaConClub` se genera desde el catálogo (`information_schema.columns` con `club_id`) y la lista `RpcConClub` desde las funciones con `p_club_id`; un test compara ambas listas con la base local para que no se desincronicen.
4. Lista blanca explícita y comentada para los accesos globales.

Esto no reemplaza los tests: el filtro por tipo detecta el olvido; los tests de §3.4 detectan el filtro equivocado. Como red de seguridad en la base: con `service_role` `get_club_id()` es NULL, así que un insert en una tabla raíz sin `club_id` explícito viola el `NOT NULL` (falla cerrada) y las FK compuestas impiden referencias cruzadas.

### 3.4 Tests de Edge Functions

Tests Deno (`supabase/functions/<fn>/*.test.ts`) contra el stack local con los dos clubes del fixture: para cada función con JWT, un usuario de A pide ids de B ⇒ 403/404 y sin escrituras en B; para cada cron, una corrida con datos en A y B produce envíos separados y ninguno mezcla destinatarios; para los públicos, el slug de A con un token o DNI de B ⇒ no encontrado.

### 3.5 Crons (`inventario.md` §6)

Siguen siendo un job por función (no uno por club: se registran a mano por entorno). Cada uno itera clubes con `forEachClub`. Las reglas que dependen de la fecha local del club se evalúan dentro del loop con `clubs.zona_horaria`:

- `recordatorio-deuda-mensual` (`0 13 22 * *`) pasa a diario y envía sólo a los clubes cuyo `dia_aviso_deuda` es hoy en su zona horaria.
- `pase-de-temporada` (`5 3 1 1 *`, SQL) pasa a diario: `pase_de_temporada(p_club_id)` corre para cada club en su 1/1 local.
- `cobro-mensual-socios` está obsoleto: se da de baja en este cambio (tarea 5.9).

## 4. Planes y módulos (`club_modulos`)

### 4.1 Modelo de datos

| Tabla | Columnas | Contenido inicial |
|---|---|---|
| `planes` | `codigo PK`, `nombre`, `orden` | `socio`, `gestion`, `club_completo` |
| `modulos` | `codigo PK`, `nombre`, `tipo` (`base` / `extra` / `opcional`), `requiere text[]`, `disponible bool` (kill switch de plataforma) | ver 4.2 |
| `plan_modulos` | `(plan, modulo)` PK | qué trae cada plan |
| `club_modulos` | `(club_id, modulo)` PK, `habilitado bool`, `config jsonb`, `desde`, `hasta`, `motivo` | overrides por club: extras contratados, opcionales prendidos, o un módulo del plan apagado |

Módulo efectivo de un club: `modulos.disponible` **y** (override `club_modulos.habilitado` si existe y está vigente, si no `plan_modulos`) **y** todos sus `requiere` efectivos.

```sql
-- ilustrativo
create function public.club_tiene_modulo(p_modulo text, p_club uuid default null) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select cm.habilitado from club_modulos cm
      where cm.club_id = coalesce(p_club, get_club_id()) and cm.modulo = p_modulo
        and (cm.hasta is null or cm.hasta >= current_date)),
    exists (select 1 from plan_modulos pm join clubs c on c.plan = pm.plan
             where c.id = coalesce(p_club, get_club_id()) and pm.modulo = p_modulo))
  and exists (select 1 from modulos m where m.codigo = p_modulo and m.disponible)
  -- + chequeo recursivo de modulos.requiere
$$;
```

### 4.2 Catálogo de módulos

| Módulo | Tipo | Plan | Tablas / funciones / Edge Functions afectadas |
|---|---|---|---|
| `carnet` | base | socio | `socios`, `socios_secrets`, `accesos`, `socios-qr` |
| `calendario` | base | socio | `eventos` (lectura de socio), `agenda_socio` |
| `noticias` | base | socio | `noticias`, `notificaciones*`, `notifications` |
| `padron` | base | socio | `socios`, `categorias_socio`, `importar-socios`, `admin-socios` |
| `morosidad` | base | gestion | `importaciones_deuda`, `comprobantes_deuda`, `importar-deuda`, `recordatorio-deuda` |
| `secretaria` | base | gestion | panel `(secretaria)`, `servicios_opcionales`, `socio_servicios`, `importar-servicios` |
| `cobro_cuotas` | base | gestion | `cuotas`, `pagos_socios`, `fechas_debito_automatico`, `recordatorio-debito`, `socios-pagos` |
| `cuerpo_tecnico` | base | club_completo | `divisiones`, `jugadores`, `asistencias`, `equipos`, `mesas_de_partido`, `mesa_jugadores`, `resultados`, `recordatorio-eventos` |
| `eventos_financieros` | base | club_completo | `eventos_financieros*`, `cobranzas`, `egresos_evento`, `pedidos`, `items_pedido` |
| `fichajes` | base | club_completo | `fichajes`, `documentos_fichaje`, bucket `fichajes` |
| `control_acceso` | extra | — | roles `porteria`, `canchero`, `buffet`, `pileta`; escaneo en `socios-qr` |
| `personalizacion` | extra | — | `club_branding`, bucket `club-branding` |
| `tenis` | opcional | — | `tenis_*` (15 tablas, 104 funciones), `tenis-cron`, `tenis-gestion`, `tenis-invitados` |
| `gimnasio` | opcional | — | `gimnasio_*`, rol `cliente_gimnasio`, `aviso-inactividad-gimnasio` |
| `gimnasio_turnero` | opcional (`requiere gimnasio`) | — | `gimnasio-turnos`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos` |
| `beneficios` | opcional | — | `beneficios`, bucket `beneficios`, rol `beneficios` |
| `lesiones` | opcional, `disponible = false` | — | `lesiones`, `protocolos*`, `grtp_etapas` |

El reparto de roles por plan sigue la tabla de roles de `CLAUDE.md` (propuesta, no decidida): `admin-usuarios` y `guard_profile_role_update` rechazan asignar un rol cuyo módulo el club no tiene (p. ej. `entrenador` sin `cuerpo_tecnico`, `canchero` sin `control_acceso`). La administración de clubes sin "Club completo" (pregunta del PRD) queda en el rol `admin` del club (§6).

### 4.3 Enforcement en el servidor (no sólo UI)

- **Tablas con políticas** del módulo: una segunda RESTRICTIVE por tabla, `<tabla>_modulo`, con `using ((select club_tiene_modulo('<modulo>')))`. Al apagar un módulo, sus datos quedan intactos pero inaccesibles.
- **Funciones DEFINER** del módulo (las `tenis_*`, `gimnasio_*`): chequeo al inicio (`tenis_error('modulo_inactivo')` y equivalente en gimnasio), con `p_club` en las de clase S.
- **Edge Functions**: `requireModulo(ctx, …)` después de resolver el club; los crons sólo iteran clubes con el módulo.
- **Storage**: los buckets de módulo (`beneficios`, `fichajes`, `protocolos`, `tenis-comprobantes`) suman la condición del módulo en la restrictiva.

### 4.4 App y web

- Se elimina `FEATURES` (`app/constants/features.ts`, `web/lib/features.ts`). Los usos pasan a `useModulo('tenis')` (app) y `tieneModulo('tenis')` (web).
- RPC `mis_modulos()` → lista de módulos efectivos del club activo (y `config` de cada uno, p. ej. el turnero).
- **App**: el resultado se guarda en AsyncStorage con clave por `club_id` y se usa al arrancar (también sin conexión, coherente con la cola offline); se revalida al volver a primer plano, al cambiar de club y cada 12 h. Si el servidor rechaza con `modulo_inactivo`, se invalida la caché y se oculta la sección. La UI sólo esconde; quien decide es el servidor.
- **Web (Next.js 16)**: el layout del route group resuelve club y módulos en el servidor por request (cacheado por request; revalidación corta etiquetada por club) y oculta rutas; cada página de módulo valida además en el servidor y responde 404 si el módulo está apagado.
- Navegación por rol: un rol cuyo módulo está apagado no se ofrece en "VISTA ACTIVA".

## 5. Socio de más de un club — **Decisión pendiente del usuario**

Pregunta: ¿una misma persona (mismo DNI) puede ser socia, tutora o staff de dos clubes, y con qué cuenta? Hechos que se rompen hoy están en `inventario.md` §8. **No se decide acá**: se presentan tres alternativas y se marca qué partes del diseño dependen de la elección.

### 5.1 Alternativas

- **(A) Una cuenta por club.** Cada club tiene sus propios usuarios de Auth y su `profiles` (con `club_id`). La misma persona en dos clubes tiene dos cuentas independientes.
- **(B) Identidad global + membresías.** Un usuario de Auth y un `profiles` por persona (global, sin `club_id`); tabla `club_membresias (user_id, club_id, rol, roles[], divisiones[], deporte, activa)`; la sesión tiene un club activo y `get_club_id()` lo lee (de una tabla de sesión o de un claim, §2.2).
- **(C) Híbrido.** Persona global (`personas`: DNI, mail real, push tokens, credenciales) y un `profiles` por club que apunta a la persona; el login identifica a la persona y luego elige uno de sus profiles; RLS y `get_rol()` siguen usando el profile del club como hoy.

### 5.2 Impacto

| Aspecto | A — cuenta por club | B — identidad global + membresías | C — híbrido |
|---|---|---|---|
| Login por DNI (`login-dni`) | DNI es por club: hace falta el club en el pedido (selector de club en la app, link con slug, o app por club). Si se busca en todos los clubes y hay varios, mostrar la lista revela pertenencias | DNI identifica a la persona: login sin ambigüedad; después se elige el club activo | Igual que B para el login; después se elige el profile/club |
| Mails sintéticos | `socio-<slug>-<numero>@<dominio>` (el número se repite entre clubes; el slug lo desambigua) | uno por persona, `u-<uuid>@<dominio>`; ya no depende del número de socio | uno por persona (como B) |
| Mail real | Un mail real sólo puede estar en una cuenta de Auth: la segunda cuenta usa sintético o pide otro mail | Uno por persona, sin conflicto | Uno por persona |
| `profiles.rol/roles/divisiones/deporte` | Sin cambio (ya son por club porque el profile es del club) | Pasan a `club_membresias`; `get_rol()` y los helpers leen la membresía activa | Sin cambio en el profile del club |
| `socios.profile_id UNIQUE` | Sin cambio | `(club_id, profile_id)` | Sin cambio (profile por club) |
| `profiles_dni_unique` | `(club_id, dni)` | global (persona) | en `personas` (global); en `profiles` `(club_id, dni)` |
| Push tokens | Por cuenta: si la persona está logueada en un solo club, recibe sólo ese club | Por persona: recibe pushes de todos sus clubes (el push lleva `club_id` para abrir el club correcto) | Por persona (en `personas`), con `club_id` en cada push |
| Carnet TOTP (`socios_secrets`) | Por socio (= por club) | Por socio (= por club): la persona tiene un carnet por club | Por socio |
| Tutor (`tutores_menores`) | El tutor tiene una cuenta por club donde tiene menores | Un tutor, menores en varios clubes; `tutor_menores_ids()` filtra por club activo | Como B |
| Cambio de club en la UX | Cerrar sesión y entrar con la otra cuenta (o varias sesiones guardadas en la app) | Selector de club en Mi perfil (como hoy "VISTA ACTIVA"), sin re-login | Selector de club; por debajo cambia el profile |
| `get_club_id()` | `profiles.club_id` | membresía activa de la sesión | `profiles.club_id` del profile activo |
| Aislamiento | Máximo y simple: nada se comparte salvo Auth | Hay datos compartidos (profile, push tokens): más casos a testear | Compartido sólo `personas`; RLS igual que A |
| Costo de implementación | El menor | El mayor (helpers, `profiles` con 11 políticas, 3 Edge Functions de alta, app) | Medio-alto (tabla nueva + login + selector) |
| Riesgo de volver atrás | Pasar de A a B/C después requiere fusionar cuentas | Pasar de B a A requiere partir cuentas | Intermedio |

### 5.3 Qué no depende de la decisión

Todo lo de §1 salvo `profiles` y sus 3 unicidades, §2 salvo el cuerpo de `get_club_id()`/`get_rol()` y de `impedir_borrar_profile_de_socio`, §2.8 Storage, §3 salvo `login-dni`, `registro-tutor`, `importar-socios`/`actualizar-mi-mail` (mail sintético) y `admin-usuarios` (alta de cuenta), §4, §6 salvo "primer admin", §7.

### 5.4 Qué depende

`get_club_id()`, `get_rol()` y los helpers de §2.4; columnas de `profiles` y `club_membresias`; `profiles_dni_unique`, `socios_profile_id_key`, `solicitudes_baja_una_pendiente_por_perfil`; `login-dni`, `registro-tutor`, `importar-socios`, `admin-usuarios`, `actualizar-mi-mail`; formato del mail sintético; `push_tokens` (y si el push lleva `club_id`); selector de club en app y web. En `tasks.md` estas tareas llevan **[depende de #5]**.

Para que el resto avance sin decidir: el diseño define `get_club_id()` como la única fuente del club en SQL y `resolveClubFromUser()` como la única en Edge Functions; las dos se implementan primero con la forma de A/C (`profiles.club_id`), que es la más simple, y se reescriben sólo esas dos piezas si se elige B.

## 6. Super-admin y onboarding de un club nuevo

### 6.1 Super-admin de plataforma

- `plataforma_admins (user_id)` + `es_superadmin()` (DEFINER, lee esa tabla). **No** es un rol de `profiles.roles`: así no aparece en la RLS de ningún club ni puede asignarlo un admin de club.
- El super-admin no lee datos de clubes por RLS (la restrictiva no tiene excepción para él). Opera por una Edge Function `plataforma-admin` (JWT + `es_superadmin()` + `service_role`), con acciones acotadas: crear club, cambiar plan y overrides de módulos, crear o reemplazar el primer admin, desactivar un club, ver métricas agregadas (conteos, no datos personales).
- Cada acción queda en `plataforma_auditoria (actor, accion, club_id, detalle, created_at)`.
- Panel web nuevo `(plataforma)` en `web/` (guard: `es_superadmin()`), separado de los paneles de club.
- `admin` sigue siendo admin **del club** (hoy "transversal"): asigna `deporte`, `beneficios`, `pileta` y crea divisiones dentro de su club.

### 6.2 Alta de un club

Acción `crear-club` de `plataforma-admin`, que llama a `crear_club(...)` (DEFINER, sólo `service_role`) en una transacción:

1. Fila en `clubs` (slug, nombre, nombre corto, plan, zona horaria, `config` con contacto y alias de pago), `club_parametros` con los defaults actuales (13, 20, 3, 22, 20), `club_branding` vacío, `club_deportes`, `club_modulos` (extras y opcionales elegidos).
2. Singletons: `gimnasio_config` (si `gimnasio`), `division_automatica_config` (`activa = false`), `tenis_config` + `tenis_horarios` (7 filas) + `tenis_canchas` (si `tenis`, cantidad elegida), como hoy hace `supabase/seed.sql`.
3. Catálogos iniciales: categorías de socio por defecto con sus flags (`exenta`, `beca_deporte`, `es_cliente_gimnasio`), servicios por deporte con `deporte`/`tipo`, divisiones por deporte si el plan es Club completo (opcional, plantilla por deporte).
4. `club_contadores` (`numero_socio = 0`).
5. Primer admin: la Edge Function crea (o vincula, según §5) el usuario de Auth con `auth.admin.inviteUserByEmail` y su profile/membresía `admin` del club. **[depende de #5]**
6. Storage: no hay que crear carpetas (los prefijos de Storage son virtuales); el primer upload crea `<club_id>/…`.
7. Auditoría.

Desactivar un club (`clubs.activo = false`) hace que `get_club_id()` devuelva NULL para sus usuarios y que los crons lo salteen; no borra datos.

### 6.3 Carga del padrón

- **Importador CSV genérico** (default para clubes nuevos): plantilla con columnas `numero_socio` (opcional; si falta se numera con `club_contadores`), `dni`, `apellido`, `nombre`, `fecha_nacimiento`, `sexo`, `email`, `telefono`, `categoria`, `dni_titular_grupo` (para `cabecera_id`), `servicios` (separados por `;`). Usa el mismo flujo de `importar-socios` (vista previa / dry-run, reporte, aplicar) con un parser nuevo `_shared/parse-padron-generico.ts`.
- **NUVIX** queda como integración opcional por club: `clubs.config.integraciones.padron = 'generico' | 'nuvix'` elige el parser (`parse-padron-socios.ts`, `parse-padron-servicios.ts`) y habilita `importar-deuda` con el formato NUVIX. Los mapeos NUVIX hardcodeados quedan dentro de ese parser.
- **Auto-registro con aprobación**: tabla nueva `solicitudes_alta (club_id, dni, nombre, apellido, fecha_nacimiento, email, telefono, estado, revisado_por, created_at)` con RLS (insert sólo vía Edge Function pública `alta-socio` con slug y rate limit; lectura y resolución por secretaría/admin del club). Al aprobar se crea el socio y la cuenta con el mismo código que el importador. Se habilita por club con `clubs.config.auto_registro`.

### 6.4 Club demo y seed

`supabase/seed.sql` pasa a crear dos clubes: `demo` (el "Club Demo" actual, con todos sus datos) y `demo-b` (mínimo: un usuario por rol y una fila por tabla), usados por la suite de aislamiento. Un club demo comercial (para mostrar el producto) se crea con `crear_club` + un script de datos ficticios, nunca con datos reales.

## 7. Qué pasa de `CLUB_CONFIG`, feature flags y SQL hardcodeado a configuración por club

### 7.1 `CLUB_CONFIG` (`app/config/club.ts`, `web/config/club.ts`, `supabase/functions/_shared/club.ts`)

| Clave | Destino | Comentario |
|---|---|---|
| `appNombre` | constante de plataforma (`app/config/plataforma.ts` y equivalentes) | nombre del producto |
| `nombre` | `clubs.nombre` | |
| `nombreCorto` | `clubs.nombre_corto` | |
| `fundacion` | `club_branding.fundacion` | Personalización |
| `siteUrl` | constante de plataforma (env) + `clubs.slug` para armar `https://<plataforma>/c/<slug>/…` | URLs de mails y de tenis invitados |
| `appScheme` | constante de plataforma | una sola app |
| `syntheticEmailDomain` | constante de plataforma; el local-part incluye el club o el uuid de la persona (§5.2) | |
| `contacto.email` | `clubs.config.contacto.email` | |
| `contacto.whatsappSecretaria` | `clubs.config.contacto.whatsapp` | |
| `contacto.whatsappLegible` | `clubs.config.contacto.whatsapp_legible` | |
| `pagos.aliasTransferencia` | `clubs.config.pagos.alias_transferencia` | |
| `pagos.aliasTenis` | `tenis_config.alias_pago` (por club; ya existe) | se quita el default `club.demo.tenis` de la columna |
| `deportes` | `club_deportes` | y se quitan los CHECK fijos (§1.4) |

Los tres archivos se reemplazan por: constantes de plataforma (lo global) + un `ClubContext` (app: provider que carga `clubs`/`club_branding`/`mis_modulos()` y lo cachea; web: resuelto en el layout; Edge Functions: `ClubCtx` de §3.2 con los datos del club).

### 7.2 Feature flags

| Flag | Destino |
|---|---|
| `FEATURES.lesiones` (app y web) | módulo `lesiones` (`modulos.disponible = false` hasta decidir) |
| `FEATURES.tenis` (app y web) | módulo `tenis` |
| `FEATURES.turneroGimnasio` (app) | módulo `gimnasio_turnero` (requiere `gimnasio`) |
| secret `FEATURE_LESIONES` (`notifications`) | `club_tiene_modulo('lesiones', club)` |
| `division_automatica_config.activa` | ya es dato; fila por club |

### 7.3 Valores hardcodeados en SQL y Edge Functions (`inventario.md` §3.1 y §7)

| Valor | Dónde | Destino |
|---|---|---|
| Categorías exentas `'Vitalicio','Becado Rugby','Becado Hockey','Becado Tenis'` | `importar_deuda_nuvix` | `categorias_socio.exenta boolean` |
| `cs.nombre ILIKE 'becado%'` cuenta como servicio del deporte | `socio_habilitado_deporte` | `categorias_socio.beca_deporte text` (FK `deportes`) |
| Servicio del deporte por nombre `so.nombre ILIKE '%<deporte>%'` | `socio_habilitado_deporte` | `servicios_opcionales.deporte text` (FK `deportes`) |
| Servicios `'rugby'`/`'hockey'` por nombre exacto | `_deporte_de_servicio` | `servicios_opcionales.deporte` |
| `'Cliente Gimnasio'` (categoría) | `agenda_socio`, `tenis_buscar_jugadores`, `tenis_es_socio_activo`, `socios-qr`, `aviso-inactividad-gimnasio` | `categorias_socio.es_cliente_gimnasio boolean` |
| Servicio por rol `'%gimnasio%'`, `'%pileta%'`; `'gimnasio becado'` | `socios-qr` (`servicio-por-rol.ts`), `aviso-inactividad-gimnasio` | `servicios_opcionales.tipo` (`deporte` / `gimnasio` / `pileta` / `otro`) |
| Deportes `rugby`, `hockey`, `tenis` (CHECK y default `divisiones.deporte = 'rugby'`) | baseline | `deportes` + `club_deportes`; sin default |
| `'tenis'` como deporte del gestor y `accesos.punto` | `es_gestor_tenis`, `tenis_perfil_gestor`, `tenis_checkin`, `tenis_audiencia_novedades`, `tenis_cargo_jugador` | sin cambio (valor de dominio del módulo) |
| Zona horaria `America/Argentina/Buenos_Aires` | `_destino_division_por_servicio`, `asignar_division_por_servicio`, `asignar_divisiones_pendientes`, `pase_de_temporada`, `reclamar_recordatorios_eventos`, `tenis_local`, `tenis_ts`; `recordatorio-deuda` | `clubs.zona_horaria` (helper `club_ahora(club)`) |
| UTC−3 fijo | `gimnasio_ahora`, `gimnasio_procesar_faltas`; `_shared/accesosRango.ts`, `gimnasio-turnos*`, `tenisReglas.ts` (`-03:00`) | `clubs.zona_horaria` |
| Edad 13 (tutor / dependientes) | `es_menor_de_13` | `club_parametros.edad_menor_tutor` (la función pasa a `es_menor_tutelado(fecha, club)`) |
| Día de débito de respaldo 20 y margen 3 | `importar_deuda_nuvix` | `club_parametros.dia_debito_respaldo`, `margen_debito_dias` |
| Día 22 del aviso de deuda | `_shared/recordatorio-deuda.ts` (`DIA_AVISO_DEUDA`) y cron | `club_parametros.dia_aviso_deuda` |
| 20 días de inactividad del gimnasio | `aviso-inactividad-gimnasio` | `club_parametros.dias_inactividad_gimnasio` |
| Mapeos NUVIX | `_shared/parse-padron-socios.ts`, `_shared/parse-padron-servicios.ts` | quedan dentro de la integración NUVIX (§6.3) |
| Roles que gestiona subcomisión | `guard_profile_role_update` | global (modelo de roles), filtrado por módulos del club (§4.2) |
| Fecha ancla `'2026-11-22'`, texto `'Socio a designar'`, `accesos.punto = 'gimnasio'` | `tenis_horarios_guardar`, `tenis_nombre_persona`, `gimnasio_procesar_faltas` | sin cambio |

### 7.4 Secrets por club

`MERCADOPAGO_ACCESS_TOKEN` y `CLUB_EMAIL_FROM` dejan de ser secrets globales de Edge Functions: se guardan en Supabase Vault con nombre `club:<club_id>:<clave>` y los lee sólo `service_role` desde `club-scope.ts`. El remitente de mails pasa a ser de la plataforma con `Reply-To` del club, salvo que el club configure un dominio propio (fuera de alcance).

## 8. Estrategia de migración

El camino general sería **expand → backfill → contract**: (1) crear `clubs`, agregar `club_id` *nullable*, índices y triggers sin enforcement; (2) insertar el club por defecto y completar `club_id` en todas las filas; (3) pasar a `NOT NULL`, crear FK compuestas, unicidades nuevas y la restrictiva; (4) desplegar Edge Functions y app que mandan el club; (5) quitar las unicidades y singletons viejos.

**En este proyecto alcanza un camino más simple**: hay un único proyecto con el baseline schema-only y **sin datos productivos** (el seed es local). Se propone:

1. Una migración `…_multi_tenant_base.sql` que, en este orden: crea las tablas de tenancy y catálogos (§1.1, §4.1), crea `get_club_id()`/`es_superadmin()`/`club_tiene_modulo()`, agrega `club_id NOT NULL` (sin backfill: las tablas están vacías en cualquier entorno nuevo), FK compuestas, unicidades, triggers, restrictivas y las funciones reescritas.
2. Si alguna base local tiene datos del seed, se resetea (`supabase db reset`) en vez de migrar datos.
3. Para un entorno con datos (si apareciera antes de aplicar), la misma migración se parte en expand/backfill (club `demo`)/contract.
4. App y web se publican después de la migración; como no hay usuarios productivos, no hace falta compatibilidad hacia atrás con clientes viejos.

Orden de despliegue y rollback: la migración es una transacción (falla entera o se aplica entera); el rollback es `db reset` + baseline en entornos sin datos. La migración se puede partir en varias (tenancy, RLS, funciones, storage) para revisarla mejor, sin que eso cambie el resultado.

## 9. Hallazgos de seguridad existentes

| Hallazgo (`inventario.md`) | Riesgo | Dónde se resuelve |
|---|---|---|
| Bucket `fichajes` sin políticas en `storage.objects` (la app sube con el cliente del usuario) | Hoy la subida falla por RLS; si se "arregla" abriendo el bucket se exponen documentos | **En este cambio**: políticas nuevas por club y por rol (manager/subcomisión/admin de la división), tarea 3.3 |
| `socios_fotos_select` deja leer cualquier foto a cualquier `authenticated` | Fotos de socios visibles entre socios (y entre clubes) | **En este cambio**: prefijo de club + dueño o staff |
| `protocolos_storage_select` abierto a todo `authenticated` | Documentos de protocolos visibles a todos | **En este cambio**: prefijo de club + rol; además el módulo `lesiones` está apagado |
| 20 tablas con RLS y 0 políticas | No es una fuga (cerradas para `authenticated`), pero su seguridad depende 100 % de las funciones DEFINER y de `service_role` | **En este cambio**: restrictiva igual + estrategia S/U en todas sus funciones + tests de RPC |
| 9 políticas `USING (true)` | Dentro de un club se mantiene; entre clubes, abierto | **En este cambio** el cruce entre clubes (R); revisar por rol en un cambio aparte |
| Guards eximen `auth.uid() IS NULL` | `service_role` pasa sin control | **En este cambio**: chequeo de `club_id` antes de la exención; filtro manual en Edge Functions |
| Un único token de Mercado Pago | Pagos de un club acreditados a otro | **En este cambio**: token por club (§7.4); el flujo de pagos no se rediseña |

## 10. No objetivos

- Design system **Pizarra** (sólo el dato `club_branding`).
- Facturación del SaaS a los clubes (cobro de planes y extras, medios de pago de la plataforma).
- Rediseño de Mercado Pago o de la integración con un banco.
- Rol `lector` unificado (sólo se agrupa su gating en el extra `control_acceso`).
- Dominio o subdominio propio por club, mails con dominio propio.
- Portar los 24 scripts psql existentes a pgTAP (cambio aparte).
- Decidir si el módulo lesiones se borra.

## 11. Preguntas abiertas

1. **#5 Identidad multi-club**: A, B o C (§5). Bloquea las tareas marcadas **[depende de #5]**.
2. ¿Términos y condiciones por club, sólo de plataforma o ambos (§1.2)?
3. ¿Los protocolos de lesión (`protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas`) quedan como catálogo de plataforma?
4. ¿El reparto de roles por plan de `CLAUDE.md` es definitivo (en particular `buffet` y `beneficios`)?
5. ¿El auto-registro de socios entra en este cambio o en uno posterior (la tabla `solicitudes_alta` es nueva)?
6. ¿La URL pública por club es `/c/<slug>/…` (recomendado, un dominio) o subdominio por club?
