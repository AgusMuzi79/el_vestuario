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
5. Identidad multi-club — **Decisión: B** (identidad global + membresías)
6. Super-admin, onboarding de un club nuevo y URL por club
7. Qué pasa de `CLUB_CONFIG`, feature flags y SQL hardcodeado a configuración por club
8. Estrategia de migración
9. Hallazgos de seguridad existentes
10. No objetivos
11. Decisiones tomadas (2026-11-28) y preguntas abiertas

## 0. Decisiones en una tabla

| Tema | Recomendación | Alternativa descartada (motivo) |
|---|---|---|
| Columna de tenant | `club_id uuid NOT NULL` en 60 tablas (32 raíz + 28 hijo), FK a `clubs` | Derivar por JOIN (políticas lentas y frágiles; las 20 tablas sin políticas no tendrían dónde filtrar) |
| Integridad entre tablas | FK compuestas `(club_id, padre_id) → padre(club_id, id)` | Sólo trigger (no lo garantiza Postgres; un DEFINER podría cruzar clubes) |
| Aislamiento RLS | Una política **RESTRICTIVE** por tabla (`<tabla>_aislamiento_club`) + helpers club-aware | Editar cada una de las 321 políticas (más superficie, fácil olvidarlo en una política nueva) |
| `get_club_id()` | Club activo **por sesión** (`sesiones_club` por `session_id` del JWT) validado contra una membresía activa en cada sentencia, envuelto en `(select …)` (§2.2) | Claim en el JWT (se desactualiza hasta refrescar el token); `profiles.club_activo_id` (un club por cuenta: dos dispositivos se pisan); header por request (no llega a Realtime ni a Storage) |
| Funciones DEFINER | Estrategia por función (Anexo B): `get_club_id()` en RPC de usuario, `p_club_id` obligatorio en las de cron/`service_role` | Pasarlas a INVOKER (cambia semántica de 150 funciones, muchas existen justamente para saltar RLS) |
| Edge Functions | `_shared/club-scope.ts` con `resolveClub*` + cliente `scoped()` + chequeo estático en CI | Confiar en revisión manual |
| Storage | Mismos 8 buckets, prefijo `<club_id>/` y restrictiva por prefijo | Un bucket por club (alta de club más pesada, políticas duplicadas) |
| Planes | `planes` / `modulos` / `plan_modulos` / `club_modulos` + `club_tiene_modulo()` en RLS y funciones | Flags en `clubs.config` (no hay forma de exigirlos en la base) |
| Identidad multi-club | **B**: persona global (`profiles` sin `club_id`) + `club_membresias`; cambio de club sin re-login (§5) | A: una cuenta por club (mail real en una sola cuenta, re-login para cambiar); C: híbrido (dos tablas de identidad para el mismo resultado) |
| Roles | Sólo roles base (`admin` confirmado; `tutor` pasa a extra futuro) + `lector` único con puesto fijo por membresía (`club_membresias.puesto_id`) (§4.5) | Un rol por punto de acceso (`porteria`, `canchero`, `pileta`, `buffet`): no escala por club; elegir el puesto al iniciar sesión (extensión futura posible) |
| Datos personales | Nombre y DNI de la persona los corrige sólo ella o soporte de plataforma; el club edita membresía y socio (§2.3) | Secretaría corrige datos globales (un club cambiaría lo que ven los demás) |
| Push | Sólo del club activo en cada dispositivo: `push_tokens.session_id` → `sesiones_club` (§5.5) | Pushes de todos los clubes de la persona; `push_tokens.club_id` copiado (dos fuentes del club activo que hay que mantener iguales) |
| Términos y condiciones | Sólo de plataforma (`terminos_versiones` sin `club_id`) | Por club (cada club redacta y versiona; más superficie sin pedido del producto) |
| URL por club | `elvestuario.com/c/<slug>/…`; dominio propio = extra pago (`club_dominios`) (§6.5) | Subdominio por club (DNS/certificados por club sin necesidad) |
| Tests de aislamiento | pgTAP con `supabase test db` | Reescribir los scripts psql (posible, pero sin el stack real) |
| Migración | Una migración nueva sobre el baseline (no hay datos productivos) con club por defecto | Expand → backfill → contract en varios deploys (innecesario hoy, §8) |

## 1. Tabla `clubs` y `club_id NOT NULL` en todas las tablas de negocio

### 1.1 Tablas nuevas de tenancy

| Tabla | Columnas principales | Notas |
|---|---|---|
| `clubs` | `id uuid PK`, `slug text UNIQUE` (minúsculas, `^[a-z0-9-]{3,40}$`), `nombre`, `nombre_corto`, `plan` (FK `planes`), `zona_horaria text NOT NULL`, `activo bool`, `config jsonb NOT NULL`, `created_at` | `config` guarda lo que no lee el SQL caliente: contacto, pagos, integraciones (ver §7). Validado con un CHECK que llama a `clubs_config_valida(jsonb)` (claves y tipos). |
| `club_parametros` | `club_id PK/FK`, `edad_menor_a_cargo int` (13), `dia_debito_respaldo int` (20), `margen_debito_dias int` (3), `dia_aviso_deuda int` (22), `dias_inactividad_gimnasio int` (20) | Valores que hoy están fijos en SQL o en Edge Functions (§7.3). Columnas tipadas porque las leen funciones SQL; una fila por club. |
| `club_branding` | `club_id PK/FK`, `logo_path`, `color_primario`, `color_secundario`, `fundacion`, `actualizado_at` | Extra **Personalización**. Sin tokens de Pizarra (no objetivo). Logo en bucket `club-branding` (público, `<club_id>/…`). |
| `deportes` | `codigo PK` (`rugby`, `hockey`, `tenis`, …), `nombre` | Catálogo de plataforma; reemplaza los CHECK fijos de `divisiones.deporte` y `profiles.deporte`. |
| `club_deportes` | `(club_id, deporte)` PK | Deportes que maneja cada club (hoy `CLUB_CONFIG.deportes`). |
| `club_contadores` | `(club_id, clave)` PK, `valor bigint` | Reemplaza la secuencia global `socios_numero_seq` (`clave = 'numero_socio'`). |
| `planes`, `modulos`, `plan_modulos`, `club_modulos` | ver §4 | |
| `plataforma_admins` | `user_id PK/FK auth.users` | Super-admin (§6). |
| `club_membresias` | `id`, `user_id` (FK `profiles`), `club_id`, `rol` (vista activa en ese club), `roles text[]`, `divisiones uuid[]`, `deporte`, `puesto_id` (FK compuesta a `puestos_acceso`, obligatorio si `roles` incluye `lector`; puesto fijo que reasigna el admin del club, decisión 9), `activa bool`, `desde`, `hasta`, `created_at`; UNIQUE `(user_id, club_id)` | Identidad B (§5): lo que hoy es por persona en `profiles` y en realidad es por club. |
| `sesiones_club` | `session_id uuid PK` (claim `session_id` del JWT), `user_id`, `club_id`, `updated_at` | Club activo de cada sesión (dispositivo/navegador) (§2.2). Sin políticas: la escriben `cambiar_club_activo()` y el login. |
| `puestos_acceso` | `id`, `club_id`, `nombre`, `modo` (`autoservicio` = cámara frontal / `atendido` = cámara trasera), `servicio_requerido_id` (nullable, FK compuesta a `servicios_opcionales`), `modulo` (nullable: `tenis`, `gimnasio`), `activo` | Puntos de control del rol `lector` (§4.5). |
| `club_dominios` | `dominio text PK` (minúsculas), `club_id`, `principal bool`, `verificado_at`, `created_at` | Extra pago **Dominio propio** (§6.5). Sólo super-admin. |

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

RLS de las tablas nuevas: `clubs`, `club_parametros`, `club_branding`, `club_deportes`, `club_modulos`, `puestos_acceso` se leen sólo para el club propio (`id = get_club_id()` / `club_id = get_club_id()`); se escriben sólo por super-admin (vía Edge Function de plataforma, §6) o, para `club_branding` y parte de `config`, por `admin` del club. `planes`, `modulos`, `plan_modulos`, `deportes` son de lectura para `authenticated`. `club_contadores`, `sesiones_club`, `club_dominios` y `plataforma_admins` no tienen políticas (sólo DEFINER; el proxy de la web resuelve dominios con una RPC). `club_membresias` lleva la restrictiva de club como cualquier tabla con `club_id` (el staff ve y edita sólo las membresías de su club, con el guard de roles de §4.5); la persona ve **todas** sus membresías sólo a través de `mis_clubes()` (DEFINER), que devuelve club, nombre, logo y roles, para el selector de club.

Lectura pública mínima: los flujos sin sesión con URL de club (`tenis-invitados`, la página de entrada `/c/<slug>`; `registro-tutor` sólo cuando vuelva el extra `tutor`, §4.5) necesitan resolver `slug → club` y mostrar nombre/logo. Se expone con una RPC DEFINER `club_publico(p_slug)` que devuelve sólo `id, slug, nombre, nombre_corto, branding`, nunca `config`.

### 1.2 Clasificación de las 73 tablas

Sale de `inventario.md` §1. Regla: **raíz** = `club_id NOT NULL DEFAULT get_club_id()` (el default cubre inserts de usuarios; con `service_role` `get_club_id()` es NULL y el insert falla si la función no pasó el club: falla cerrada); **hijo** = `club_id NOT NULL` completado por trigger `asignar_club_id_desde_padre()` y protegido por FK compuesta al padre.

| Clase | Tablas |
|---|---|
| Raíz (32) | `accesos`, `beneficios`, `categorias_socio`, `division_automatica_config`, `divisiones`, `eventos`, `eventos_financieros`, `fechas_debito_automatico`, `gimnasio_config`, `gimnasio_franjas`, `gimnasio_franjas_excepciones`, `importaciones_deuda`, `importaciones_servicios`, `importaciones_socios`, `jugadores`, `noticias`, `notificaciones`, `reconciliaciones_socios`, `recordatorio_eventos_envios`, `recordatorios_deuda_envios`, `servicios_opcionales`, `socios`, `solicitudes_baja`, `tenis_bloques`, `tenis_canchas`, `tenis_config`, `tenis_horarios`, `tenis_infracciones`, `tenis_invitados`, `tenis_novedades`, `tenis_reservas`, `tenis_suspensiones` |
| Hijo, copia del padre (28) | `asistencias`, `categorias_socio_historial`, `cobranzas`, `comprobantes_deuda`, `cuotas`, `documentos_fichaje`, `egresos_evento`, `equipos`, `eventos_financieros_divisiones`, `fichajes`, `gimnasio_faltas_eventos`, `gimnasio_reservas`, `gimnasio_turnos_fijos`, `items_pedido`, `mesa_jugadores`, `mesas_de_partido`, `notificaciones_destinatarios`, `pagos_socios`, `pedidos`, `resultados`, `socio_servicios`, `tenis_avisos_gestores`, `tenis_avisos_jugadores`, `tenis_cobros_ajustes`, `tenis_reserva_jugadores`, `tenis_reservas_historial`, `tutor_verificaciones`, `tutores_menores` |
| Global por persona, sin columna (3) | `profiles` (identidad B, §5), `push_tokens` (por persona y dispositivo; `token` único global; columna nueva `session_id`: el club activo del token es el de esa sesión en `sesiones_club`, decisión 10, §5.5), `terminos_aceptaciones` (aceptación de los T&C de plataforma por persona) |
| Derivada por FK, sin columna (1) | `socios_secrets` (PK `socio_id`; sólo la tocan DEFINER/`service_role` que ya resuelven el socio dentro del club) |
| Plataforma, sin club (3) | `terminos_versiones` (T&C de El Vestuario, decisión 2), `recupero_intentos`, `tenis_invitados_intentos` (rate limits por clave HMAC/IP) |
| **Fuera de alcance**: módulo lesiones (6) | `lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas` (decisión 3). Quedan como están, sin `club_id`; cerradas por la restrictiva de módulo (§4.3) con `modulos.disponible = false` para `lesiones`, de modo que no se filtren entre clubes. Habilitar el módulo exige otro cambio que las clasifique (por club o catálogo de plataforma). |

**Términos y condiciones (decisión 2): sólo de plataforma.** Hay un único T&C de El Vestuario: `terminos_versiones` queda sin `club_id` (clase plataforma), sus dos unicidades siguen globales, el PDF vive en `legales/plataforma/…` y sólo el super-admin publica versiones. `terminos_aceptaciones` es por persona: quien acepta una versión la tiene aceptada en todos sus clubes; una versión nueva pide aceptar de nuevo una sola vez. Un reglamento propio del club no es parte de este cambio (puede publicarse como noticia o documento).

Total: 32 + 28 + 3 + 1 + 3 + 6 = 73 tablas del baseline; con `club_id` quedan 60.

`tutores_menores` y `tutor_verificaciones` (rol `tutor`, extra futuro por la decisión 7) siguen en el esquema como tablas hijo con `club_id`, para que no queden fuera de la restrictiva, pero en la base no se usan: no hay membresías `tutor` ni `registro-tutor` publicado.

Tablas hijo con dos padres posibles (`gimnasio_reservas`: `socio_id`/`franja_id`; `tenis_infracciones`, `tenis_suspensiones`: `socio_id`/`invitado_id`): el trigger copia del primero no nulo y la FK compuesta se declara contra cada padre, de modo que los dos tienen que ser del mismo club.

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

Las FK compuestas también se aplican entre tablas raíz que se referencian (`jugadores.division_id`, `eventos.division_id`, `noticias.division_id`, `socios.categoria_id`, `socios.cabecera_id`, `tenis_reservas.cancha_id`, `tenis_bloques.cancha_id`, `gimnasio_franjas_excepciones.franja_id`, `eventos_financieros.division_id`): así ninguna función, aunque sea DEFINER, puede guardar una referencia a una fila de otro club. Las FK a `profiles` (`creado_por`, `autor_id`, `subido_por`, …) quedan simples porque `profiles` es global (identidad B); que esa persona sea miembro del club no lo garantiza la FK: lo validan las funciones que escriben esas columnas con `auth.uid()` (siempre miembro del club activo).

### 1.3 Índices

- Toda columna `club_id` lleva índice (o es la primera columna de un índice compuesto o unicidad que ya la cubre).
- Las unicidades `(club_id, id)` que exigen las FK compuestas sirven también de índice para los JOIN de las políticas.
- Compuestos donde las consultas filtran por club y por otra columna (columnas verificadas en el baseline): `socios (club_id, numero_socio)` y `(club_id, dni)` (son las unicidades nuevas), `eventos (club_id, fecha)`, `noticias (club_id, created_at desc)`, `accesos (club_id, creado_en desc)`, `cuotas (club_id, periodo)`, `jugadores (club_id, division_id)`, `divisiones (club_id, deporte)`, `notificaciones (club_id, created_at desc)`, `tenis_reservas (club_id, inicio)`, `gimnasio_reservas (club_id, fecha)`, `club_membresias (user_id, club_id)` (unicidad) y `(club_id)`, `accesos (club_id, puesto_id, creado_en desc)`.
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
| `profiles_dni_unique (dni) WHERE dni IS NOT NULL` | sin cambio: **global** (el DNI identifica a la persona) | decidido (B) |
| `socios_profile_id_key (profile_id)` | `(club_id, profile_id)`: una persona es a lo sumo un socio por club | decidido (B) |
| `solicitudes_baja_una_pendiente_por_perfil (profile_id) WHERE …` | `(club_id, profile_id) WHERE …`: una baja pendiente por persona y club | decidido (B) |
| nueva `club_membresias_user_club_key` | `(user_id, club_id)`: una membresía por persona y club | decidido (B) |
| `grtp_etapas_numero_key (numero)` | sin cambio | fuera de alcance (lesiones) |
| `terminos_versiones_una_activa (activo) WHERE activo` | sin cambio (global) | decidido (T&C de plataforma) |
| `terminos_versiones_version_key (version)` | sin cambio (global) | decidido (T&C de plataforma) |
| `accesos_id_cola_uq`, `pagos_socios_mp_payment_id_key`, `push_tokens_token_key`, `tenis_reservas_token_uq` | sin cambio (globales a propósito) | — |

PK de los singleton (`inventario.md` §1.1): `gimnasio_config`, `division_automatica_config`, `tenis_config` pasan a PK `club_id` (se quitan `id` y su CHECK); `tenis_horarios` a PK `(club_id, dia_semana)`. Las funciones que hoy leen "la" fila (`gimnasio_*` con "gimnasio_config no tiene fila (id = 1)", `_division_automatica_activa`, `tenis_config_json`, `_shared/tenisNotificar.ts` con `maybeSingle()`) pasan a leer `where club_id = v_club`. El alta de club crea esas filas (§6).

CHECK con valores de dominio (`inventario.md` §1.2, último párrafo): `divisiones_deporte_check` y `profiles_deporte_check` (que pasa a `club_membresias.deporte`) pasan a FK a `deportes(codigo)` + validación de que el deporte está en `club_deportes` del club (trigger). `profiles_rol_check` / `profiles_roles_check` pasan a `club_membresias` con los roles base (§4.5). El resto (`divisiones.categoria/rama/linea`, `mesa_jugadores.rol_en_mesa`, `eventos_financieros.tipo`, `pagos_socios.forma_pago`, `beneficios.rubro`, `comprobantes_deuda.concepto`) queda como dominio de plataforma en este cambio.

## 2. `get_club_id()` y reescritura de todas las políticas RLS

### 2.1 El helper

Con la identidad B (§5) el club del llamador es **el club activo de su sesión**, siempre que tenga una membresía activa en ese club y que el club esté activo:

```sql
-- ilustrativo
create function public.get_club_id() returns uuid
language sql stable security definer set search_path = public as $$
  select s.club_id
    from public.sesiones_club s
    join public.club_membresias m on m.user_id = s.user_id and m.club_id = s.club_id and m.activa
    join public.clubs c on c.id = s.club_id and c.activo
   where s.session_id = (auth.jwt() ->> 'session_id')::uuid
     and s.user_id = auth.uid()
$$;

-- ilustrativo: una sola lectura para todo el contexto de la membresía activa
create function public.ctx() returns table (club_id uuid, rol text, roles text[],
                                            divisiones uuid[], deporte text, puesto_id uuid)
language sql stable security definer set search_path = public as $$
  select m.club_id, m.rol, m.roles, m.divisiones, m.deporte, m.puesto_id
    from public.club_membresias m
   where m.user_id = auth.uid() and m.activa and m.club_id = public.get_club_id()
$$;
-- get_rol() = (select rol from ctx()); los helpers de §2.4 leen ctx() del mismo modo.
```

Contrato: devuelve el club del llamador o NULL; NULL nunca matchea ninguna fila (`club_id = NULL` es NULL ⇒ falso), así que un usuario sin club activo, sin membresía vigente o de un club desactivado no ve nada. `service_role` y cron tienen `auth.uid()` NULL ⇒ `get_club_id()` NULL ⇒ las funciones que ellos llaman reciben el club por parámetro (§2.5).

Cambio de club: RPC `cambiar_club_activo(p_club_id)` (DEFINER) exige una membresía activa en `p_club_id`, hace upsert de `sesiones_club` para el `session_id` del JWT y guarda `profiles.ultimo_club_id` (sólo como valor por defecto de la próxima sesión). Al iniciar sesión, la app o la web llaman a `cambiar_club_activo` con el último club usado si sigue vigente, con el único club si hay uno, o con el elegido en el selector (§5.3). Las filas de `sesiones_club` de sesiones vencidas se borran con un job de limpieza (o FK a `auth.sessions` con `ON DELETE CASCADE`, a confirmar al implementar).

### 2.2 Fuente del club activo: por sesión, validada en cada sentencia

Se evaluaron cuatro fuentes para "el club activo". El criterio que manda es el de siempre en este diseño: **revocación inmediata** (quitar una membresía o desactivar un club corta el acceso en la sentencia siguiente, sin esperar a que venza un token).

| Criterio | (1) `profiles.club_activo_id` + membresía | (2) Claim en el JWT (Custom Access Token Hook) | (3) Header por request (`x-club-id`) | (4) **`sesiones_club` por `session_id` + membresía (recomendada)** |
|---|---|---|---|---|
| Costo por sentencia | 2 lecturas por PK (initPlan) | 0 lecturas para elegir el club; la membresía igual hay que leerla para revocar | 1–2 lecturas | 2–3 lecturas por PK (initPlan), del orden de lo que ya paga `get_rol()` |
| Revocación de membresía | inmediata | sólo si además se valida la membresía; si no, hasta 1 h | inmediata | inmediata |
| Cambio de club | inmediato | hay que refrescar el token y reconectar | inmediato | inmediato (sin refrescar token) |
| **Dos dispositivos con clubes distintos** | **se pisan**: cambiar en el teléfono cambia la web; peor, un insert con `DEFAULT get_club_id()` en la web cae en el otro club | cada sesión tiene su token: no se pisan | no se pisan | cada sesión (dispositivo/navegador) tiene su fila: no se pisan |
| Realtime y Storage | funcionan | funcionan | **no**: Realtime y Storage evalúan la RLS con los claims del JWT, no con los headers del cliente | funcionan (usan `session_id` del JWT, que llega a PostgREST, Realtime y Storage) |
| Superficie nueva | ninguna | un hook en Auth (si falla, falla el login) | cada llamada del cliente y de las Edge Functions tiene que mandar el header | una tabla y una RPC; limpieza de sesiones vencidas |

**Recomendación: (4).** Es la única que combina revocación inmediata (la membresía se valida en cada sentencia), cambio de club sin re-login ni refresco de token, y aislamiento entre dispositivos. Tradeoffs aceptados: una lectura más por sentencia que el lookup simple (mitigada con `(select …)` e índices por PK), depender del claim `session_id` de los tokens de Supabase Auth (verificarlo en la tarea 2.3) y limpiar filas de sesiones vencidas. Al cambiar de club el cliente re-suscribe sus canales de Realtime y recarga módulos y cachés.

Dos pestañas del mismo navegador comparten sesión y, por lo tanto, club activo. La web lo resuelve con la URL: cada página está bajo `/c/<slug>/…` (§6.5), el layout compara el club de la URL con `get_club_id()` y, si difiere y la persona es miembro, cambia el club activo antes de renderizar; las Server Actions vuelven a comparar antes de escribir y, si otra pestaña cambió el club, rechazan con "cambiaste de club en otra pestaña" en vez de escribir en el club equivocado.

La firma `get_club_id()` no cambia aunque algún día se pase a un claim: las políticas no se tocan, y la membresía se sigue validando igual (el claim sólo elegiría el club, nunca autoriza).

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
| **RESTRICTIVE por tabla (recomendada)** | 60 políticas nuevas en vez de 291 ediciones; una política permisiva nueva no puede "olvidarse" del club; se audita con una consulta a `pg_policies`; no cambia la lógica de rol existente | Semántica menos conocida; hay que testear que ninguna permisiva quede sin efecto |
| Agregar `club_id = get_club_id()` a cada política | Cada política se lee completa | 291 ediciones + 30 de Storage; cada política futura tiene que acordarse |

La lista completa, con su comando y acción, está en [`politicas-afectadas.md`](politicas-afectadas.md) (Anexo A): las 291 de `public` (113 SELECT, 60 INSERT, 54 UPDATE, 51 DELETE, 13 ALL) agrupadas por tabla y las 30 de `storage.objects` agrupadas por bucket. Cada una queda marcada con su mecanismo: **R** (cubierta por la restrictiva), **H** (usa helpers que pasan a ser club-aware), **T** (hoy `USING (true)`, queda abierta sólo dentro del club), **P** (plataforma: T&C), **S** (Storage), **G** (tabla global por persona: `profiles`, `push_tokens`, `terminos_aceptaciones`), **F** (fuera de alcance: módulo lesiones) y **X** (rol extra fuera de la base).

Cambios de texto que sí hacen falta, además de la restrictiva:

- Las 9 políticas `USING (true)` (`inventario.md` §2): quedan acotadas por R; se revisa si alguna debería además restringirse por rol (p. ej. `importaciones_deuda.authenticated_select_importaciones` deja ver las corridas a todo usuario del club).
- Las 2 políticas que leen `profiles` directo sin helper pasan a usar el helper (si no, leerían columnas de rol que ya no están en `profiles`).
- **Tablas globales por persona (G)**. `profiles` no tiene `club_id`: en lugar de la restrictiva de club lleva `profiles_visibles_en_club` (RESTRICTIVE, `using (id = auth.uid() or es_miembro_del_club_activo(id))`, donde `es_miembro_del_club_activo(p)` = existe una membresía de `p` en `get_club_id()`, activa o histórica, para que el staff siga viendo a ex socios en asistencias o pagos viejos). Cada club ve sólo a las personas que son o fueron miembros suyos, y nunca en qué otros clubes están. Las políticas de UPDATE y DELETE de staff sobre `profiles` (`profiles_update_admin`, `profiles_update_subcomision`, `profiles_delete_admin`, `profiles_delete_subcomision`) se reemplazan por políticas equivalentes sobre `club_membresias`: el staff edita la membresía (rol, roles, divisiones, deporte, `puesto_id`, `activa`), no el perfil global. **Datos globales de la persona (decisión 8)**: nombre y DNI los corrige **sólo la persona** (`profiles_update_own`) **o soporte de plataforma** (super-admin, acción `corregir-persona` de `plataforma-admin` con `plataforma_auditoria`, §6.1); nunca el staff del club (secretaría, `admin`, subcomisión). Ninguna política de staff permite `UPDATE` en `profiles`, y las Edge Functions de club (`admin-socios`, `admin-usuarios`, `importar-socios`) no escriben `profiles.nombre` ni `profiles.dni` de una persona existente (§3.1). El club edita sólo lo suyo: la membresía (arriba) y los campos del socio en su club (`socios`: categoría, servicios, estado, foto, número, grupo familiar). `socios.dni` de un socio vinculado a una persona no se cambia desde el club (`sync_profile_dni` valida que coincida con `profiles.dni`). Si secretaría detecta un dato mal cargado, lo informa a la persona o a soporte. Motivo: el dato es de la persona y se ve en todos sus clubes; un club no puede cambiar lo que ven los demás. Igual criterio en `push_tokens` y `terminos_aceptaciones` para las políticas de `admin`.
- **T&C de plataforma (P)**: `terminos_versiones_write_admin` pasa a `es_superadmin()`; la lectura sigue abierta a `authenticated`.
- **Fuera de alcance (F)**: las 25 políticas de las 6 tablas del módulo lesiones y las 3 del bucket `protocolos` no cambian de texto; esas tablas no reciben `club_id` en este cambio y quedan cerradas por la restrictiva de módulo (§4.3), siempre falsa porque `lesiones` tiene `modulos.disponible = false`. Es lo mínimo para que no se filtren datos entre clubes mientras el módulo esté apagado.
- **Roles extra (X)**: las 32 políticas que sólo aplican a un rol extra se conservan sin efecto (§4.5): 20 de `colaborador`, `buffet` o `beneficios` y 12 del rol `tutor` (decisión 7: `*_select_tutor`, `profiles_select_tutor_de_menor`, `tutores_menores_select_*`, `comprobantes_select_tutor`). En las que listan `porteria` o `tutor` junto a otros roles (`gimnasio_staff_select_*`, `profiles_select_secretaria`, `beneficios_select_socio`), ese rol sale de la lista.
- Las 20 tablas con RLS y 0 políticas reciben igual la restrictiva (sigue sin haber permisivas, así que siguen cerradas) y su protección real está en las funciones (§2.5).

Test estructural asociado (§2.7): toda tabla de `public` con columna `club_id` tiene exactamente una política restrictiva `*_aislamiento_club` con esa expresión, y toda tabla sin `club_id` está en la lista blanca (3 globales por persona, 1 derivada, 3 de plataforma, 6 fuera de alcance de lesiones, más las de tenancy/catálogos nuevas). Las 6 de lesiones además tienen que tener la restrictiva de módulo.

### 2.4 Helpers de rol club-aware (`inventario.md` §3.2)

| Helper | Cambio |
|---|---|
| `get_rol()` | rol (vista activa) de la membresía del club activo (`ctx()`) |
| `get_socio_id()` | `socios.id` por `profile_id = auth.uid()` **y** `club_id = get_club_id()` |
| `get_deporte_subcomision()`, `tiene_acceso_deporte(text)`, `deportes_del_usuario()` | deporte de la membresía del club activo; `deportes_del_usuario()` filtra `divisiones.club_id = get_club_id()` |
| `tiene_acceso_division(uuid)` | además exige `divisiones.club_id = get_club_id()` |
| `es_gestor_tenis()`, `tenis_perfil_gestor()` | rol y deporte de la membresía activa |
| `es_canchero()`, `tenis_perfil_staff()` | sin rol `canchero` (§4.5): membresía activa con rol `lector` y puesto con `modulo = 'tenis'`, más los roles de staff que ya incluyen |
| `tiene_rol_beneficios()` | rol extra: devuelve falso en la base; el módulo `beneficios` lo opera el `admin` del club |
| `tutor_menores_ids()` | **extra futuro** (decisión 7): sin rol `tutor` en la base devuelve vacío; conserva el filtro `tutores_menores.club_id = get_club_id()` para cuando vuelva el extra |
| `dependientes_menores_13_ids()` | hereda de `get_socio_id()` (titular del grupo familiar por `socios.cabecera_id`, sólo en el club activo); la edad sale de `club_parametros.edad_menor_a_cargo` |
| nuevos | `get_club_id()`, `ctx()`, `es_superadmin()`, `es_miembro_del_club_activo(uuid)`, `club_tiene_modulo(text)`, `cambiar_club_activo(uuid)`, `mis_clubes()` |

### 2.5 Funciones SECURITY DEFINER

Las 150 DEFINER saltan la RLS (la restrictiva no las protege). [`funciones-afectadas.md`](funciones-afectadas.md) (Anexo B) lista las 176 funciones con su estrategia; las DEFINER se reparten así: **U** 90 (RPC de usuario), **S** 29 (llamadas con `service_role` o cron), **HR** 13 (helpers de rol), **TG** 12 (triggers que propagan) y **TG (guard)** 6.

- **U**: al inicio `v_club := get_club_id(); if v_club is null then raise …`; cada `select/update/delete` lleva `and club_id = v_club`; los ids recibidos (`p_reserva_id`, `p_division_id`, …) se validan contra `v_club`. Con las FK compuestas (§1.2) un insert que mezcle clubes falla igual, pero las lecturas necesitan el filtro.
- **S**: firma nueva con `p_club_id uuid` obligatorio y primero. Si `auth.uid()` no es NULL (la llama también un usuario), se exige `p_club_id = get_club_id()`. Se revoca `EXECUTE` a `anon`/`authenticated` en las que sólo usa `service_role` (`tenis_procesar`, `pase_de_temporada`, `reclamar_recordatorios_eventos`, outbox de tenis, `importar_deuda_nuvix`, …).
- **TG**: `NEW.club_id` se copia a las filas que se insertan en otras tablas (`categorias_socio_log_precio`, `sync_eventos_financieros_division`, los `tenis_avisos_*`, `tenis_historial_*`, `trg_*_asignar_division`). `sync_profile_dni` deja de copiar: el DNI es de la persona (`profiles`, único global) y el trigger valida que `socios.dni` coincida con el de la persona vinculada.
- **TG (guard)**: los guards (`guard_cuota_update`, `guard_evento_financiero_update`, `guard_socio_nombre_padron_update`, `guard_socio_sexo_update`, `guard_socio_update`) rechazan `NEW.club_id <> OLD.club_id`. `guard_profile_role_update` pasa a `club_membresias` (`guard_membresia_update`): sólo roles base (§4.5), sólo roles cuyo módulo el club tiene, nadie se asigna roles a sí mismo, y `lector` exige `puesto_id` del mismo club.
- Las INVOKER que insertan (`crear_evento_financiero`, `fichar_jugador`, `guardar_mesa`) quedan cubiertas por el default/trigger de `club_id`; `registrar_intento_recupero` escribe en una tabla de plataforma (sin cambio).

La clasificación U/S se tomó del inventario (§4 y §6, detección por regex); la tarea 4.1 la confirma leyendo cada invocación antes de cambiar firmas.

### 2.6 Triggers

- **Nuevo** `impedir_cambio_club_id()` como `BEFORE UPDATE OF club_id` en las 60 tablas con `club_id`: rechaza el cambio para cualquier rol (incluido `service_role`); mover datos entre clubes no es una operación del producto. Si algún día hace falta, se hace con una función de plataforma que desactiva el trigger dentro de una transacción auditada.
- **Nuevo** `asignar_club_id_desde_padre(tabla, columna)` en las 28 tablas hijo (`BEFORE INSERT`), más la FK compuesta.
- Los 6 guards anti-escalada ya eximen `auth.uid() IS NULL` (`inventario.md` §3.3): esa exención sigue, pero el chequeo de `club_id` se pone **antes** de la exención.
- `impedir_borrar_profile_de_socio`: el perfil global no se borra mientras tenga socio en algún club; dar de baja a una persona de un club es dar de baja su membresía (y su socio de ese club), no borrar el perfil.
- Los 26 `set_updated_at` no cambian.

### 2.7 Tests de aislamiento

Objetivo: para cada tabla con `club_id`, cada rol relevante y cada bucket, un usuario del club A no lee, no inserta, no actualiza y no borra nada del club B; y ninguna RPC devuelve o modifica datos de B.

| Harness | A favor | En contra |
|---|---|---|
| **pgTAP con `supabase test db` (recomendado)** | Corre contra el stack local real (baseline + Auth + Storage, sin stubs); se puede recorrer el catálogo (`pg_policies`, `information_schema.columns`) y generar los casos por tabla; salida TAP para CI; aserciones `throws_ok`/`is`/`results_eq` | Aprender pgTAP; necesita el stack local (Docker) en CI; los 24 scripts actuales no corren tal cual (usan `\set`/`\ir`) |
| Reescribir los scripts psql de `supabase/tests/` | Convenciones conocidas (`t_fallos`, ROLLBACK, Postgres 17 en Docker) | Usan stubs de `auth`/`storage` y `\ir` de migraciones que ya no existen (`docs/SCRUB_REPORT.md`); hay que reescribirlos igual; no ejercitan el Storage real |

Recomendación: **pgTAP** para la suite nueva de aislamiento (`supabase/tests/database/aislamiento/*.test.sql`). Los 24 escenarios psql existentes se portan a pgTAP en un cambio aparte, priorizando los de roles (`guard_roles_subcomision`, `rol_*`), porque hoy no corren.

Estructura (ilustrativa):

1. **Fixture**: dos clubes (`demo-a`, `demo-b`) con al menos una fila en cada tabla con `club_id` y un usuario por rol en cada club (los 8 roles base de §4.5, con un lector por cada modo de puesto), más una persona con membresía en los dos clubes (socio en A y entrenador en B) y un titular de grupo familiar con un dependiente menor (`socios.cabecera_id`) en cada club.
2. **Estructural**: toda tabla con `club_id` tiene la restrictiva; ninguna tabla de negocio carece de `club_id` (lista blanca de §2.3); toda DEFINER de la clase S tiene `p_club_id` como primer argumento; toda tabla con `club_id` tiene el trigger `impedir_cambio_club_id`.
3. **Lectura**: para cada rol de A y cada tabla, `select count(*) from <tabla> where club_id = <B>` = 0 (generado con SQL dinámico desde el catálogo).
4. **Escritura**: insert con `club_id = <B>` ⇒ error; update de una fila de A a `club_id = <B>` ⇒ error; delete de filas de B ⇒ 0 filas.
5. **RPC**: cada función U llamada como usuario de A con ids de B ⇒ error o vacío (tabla de casos por función, Anexo B).
6. **Storage**: como usuario de A, `storage.objects` con `foldername[1] = <B>` ⇒ 0 filas en los buckets privados; subir a `<B>/…` ⇒ error; `createSignedUrl` de un path de B ⇒ error.
7. **Edge Functions**: tests Deno contra el stack local por función (§3.4).
8. **Identidad B**: la persona con membresía en A y B ve sólo datos de A con A activo y sólo de B con B activo; dos sesiones de la misma persona con clubes activos distintos no se pisan; desactivar su membresía en A hace que la sentencia siguiente de la sesión con A activo no vea nada; el staff de A no ve el perfil de una persona que sólo es miembro de B ni puede cambiar su nombre o DNI; `tokens_push_club(A)` devuelve sólo los tokens de las sesiones con A activo.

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
| `comprobantes` | `<club_id>/<socio_id>/…` | el chequeo de `get_socio_id()` pasa a `foldername[2]`; el de `tutor_menores_ids()` queda sin efecto (rol extra futuro, decisión 7) |
| `fichajes` | `<club_id>/<jugador_id>/…` | **políticas nuevas** (hoy no tiene, §9) |
| `legales` (público) | sólo `plataforma/…` (T&C de plataforma, decisión 2) | escribir: sólo super-admin; queda fuera de la restrictiva por club |
| `noticias-imagenes` (público) | `<club_id>/<autor_id>/…` | chequeo de buffet pasa a `foldername[2] = auth.uid()` |
| `protocolos` | sin cambio (fuera de alcance: módulo lesiones) | cerrado por la condición de módulo `club_tiene_modulo('lesiones')` (falsa); el SELECT abierto (§9) se corrige en el cambio que habilite el módulo |
| `socios-fotos` | `<club_id>/<socio_id>/foto.jpg` | SELECT pasa a exigir prefijo del club y ser dueño, titular del menor a cargo (`dependientes_menores_13_ids()`) o staff (hoy abierto) |
| `tenis-comprobantes` | `<club_id>/<reserva_id>/…` | sigue sin políticas (sólo `service_role`); `tenis_invitado_comprobante` valida `<club_id>/<reserva_id>/%` |
| `club-branding` (nuevo, público) | `<club_id>/logo.<ext>` | escribir admin del club / super-admin |

```sql
-- ilustrativo
create policy objetos_aislamiento_club on storage.objects as restrictive
  for all to authenticated
  using (bucket_id not in ('beneficios','comprobantes','fichajes','noticias-imagenes',
                           'socios-fotos','tenis-comprobantes','club-branding')
         or (storage.foldername(name))[1] = (select public.get_club_id())::text)
  with check (bucket_id not in (/* misma lista */)
         or (storage.foldername(name))[1] = (select public.get_club_id())::text);
-- 'protocolos' (lesiones): restrictiva aparte con (select public.club_tiene_modulo('lesiones'))
-- 'legales': escritura sólo es_superadmin() bajo 'plataforma/'
```

Buckets públicos: el prefijo ordena, pero la URL pública se sirve sin RLS. El `club_id` es un UUID (no adivinable) y el contenido de los buckets públicos está pensado para ser visto por socios; se acepta. Si un club exige privacidad de sus noticias, ese bucket pasa a privado con URLs firmadas (otro cambio).

Columnas que guardan paths (`socios.foto_path`, `noticias.imagenes`, `noticias.imagen_path`, `documentos_fichaje.storage_path`, `tenis_reservas.comprobante_path`, `terminos_versiones.pdf_path`, `beneficios.logo_url`/`imagen_url`): como no hay datos productivos, no hay que mover objetos; sólo cambiar el código que arma el path (`app/hooks/useSobre.ts`, `app/hooks/useFichajes.ts`, subida de noticias en app y web, `web/app/(beneficios)/beneficios/page.tsx`, `tenis-invitados`) y el seed.

## 3. Edge Functions con `service_role`: filtro manual por club

Las 21 funciones crean el cliente con `SUPABASE_SERVICE_ROLE_KEY` (`_shared/supabase-admin.ts`) y saltan la RLS y la restrictiva. Cada una resuelve el club por una de cinco vías:

- **jwt**: con el JWT del usuario, `get_club_id()` / `ctx()` por RPC con ese token (club activo de **esa sesión**, §2.2) → `club_id` y rol de la membresía. La Edge Function nunca toma el club del body sin validarlo contra la membresía.
- **cron**: recorre `clubs where activo` (y con el módulo requerido) y procesa uno por vez.
- **slug**: flujo público; el club viene en la URL (`elvestuario.com/c/<slug>/…` o el dominio propio del club, §6.5) o en el body, resuelto con `club_publico(slug)`.
- **token**: el club sale de la fila que el token identifica (p. ej. `tenis_reservas.club_id` por `confirmacion_token_hash`).
- **webhook**: el club sale de la metadata del pago (`external_reference`), nunca del body sin verificar.

### 3.1 Las 21 funciones

| # | Función | Auth hoy | Resolución del club | Riesgo si no filtra | Cambio |
|---|---|---|---|---|---|
| 1 | `actualizar-mi-mail` | JWT | ninguna: actúa sobre la persona global | bajo (sólo el usuario propio) | sin club: cambia el mail de la persona (vale para todos sus clubes); reconoce sintéticos por el patrón `u-<uuid>@<dominio>` |
| 2 | `admin-socios` | JWT secretaría/admin | jwt; validar `socios.club_id` del id recibido | alto: editar/validar foto de socio de otro club | `scoped()` + chequeo del id; edita sólo campos del socio en el club, nunca `profiles.nombre` ni `profiles.dni` (decisión 8) |
| 3 | `admin-usuarios` | JWT subcomisión/admin | jwt; validar que la membresía destino sea del club | crítico: crear, cambiar roles o borrar cuentas de otro club | alta de cuenta = **crear o reutilizar la persona** (por DNI o mail) + crear la membresía en el club; cambiar roles = editar la membresía; baja = desactivar la membresía (nunca borra la persona ni su usuario de Auth); roles base y permitidos por plan (§4.5); `lector` con `puesto_id`, que el admin reasigna editando la membresía (decisión 9); al reutilizar una persona no toca su nombre ni su DNI (decisión 8) |
| 4 | `aviso-inactividad-gimnasio` | cron | cron (clubes con `gimnasio`) | medio: mezcla de socios en un envío | `forEachClub('gimnasio')`; 20 días desde `club_parametros`; servicio por `servicios_opcionales.tipo` |
| 5 | `gimnasio-turnos` | JWT socio | jwt → socio del club | alto: reservar en franjas de otro club | RPC `gimnasio_*` con club; zona horaria del club |
| 6 | `gimnasio-turnos-admin` | JWT staff | jwt | alto: editar franjas/config de otro club | idem; `requireModulo('gimnasio')` |
| 7 | `gimnasio-turnos-fijos` | cron | cron (clubes con `gimnasio_turnero`) | medio: una config para todos | `p_club_id` a `gimnasio_materializar_fijos`/`gimnasio_procesar_faltas` |
| 8 | `importar-deuda` | JWT secretaría | jwt → `p_club_id` a `importar_deuda_nuvix` | crítico: matcheo por `cod_cliente`/`numero_socio` pisa otro club | `p_club_id`; categorías exentas por flag |
| 9 | `importar-servicios` | JWT secretaría | jwt | crítico: `numero_socio` no es único entre clubes | `scoped()` en todo lookup |
| 10 | `importar-socios` | JWT secretaría | jwt | crítico: matcheo por `dni`; mail sintético colisiona | `scoped()`; parser por integración del club (§6.3); por fila: si el DNI ya es una persona, **crea membresía `socio` y socio en este club** sin tocar su usuario, mail ni datos globales; si no, crea persona (mail real si está libre, si no sintético `u-<uuid>@<dominio>`) + membresía + socio. Si el nombre del padrón no coincide con el de la persona, **no se aplica**: la fila queda en el reporte como "dato distinto al de la persona" (decisión 8). El reporte no distingue "persona nueva" de "persona existente" (no revela pertenencias a otros clubes) |
| 11 | `login-dni` | público | ninguna: el DNI identifica a la persona (único global) | medio: enumeración de DNIs (rate limit actual) | sin slug: DNI → persona → mail → `signInWithPassword`; la respuesta no depende de cuántos clubes tenga. Después del login, el cliente fija el club activo (§5.3) |
| 12 | `notifications` | JWT | jwt | alto: push a destinatarios de otro club | `scoped()`; destinatarios = personas con membresía activa en el club; tokens sólo de dispositivos con ese club activo (`tokens_push_club`, §5.5); cada push lleva `club_id` en `data`; `FEATURE_LESIONES` → `club_tiene_modulo('lesiones')` (falso) |
| 13 | `recordatorio-debito` | cron | cron (clubes con `cobro_cuotas`) | medio: calendario de débito global | `fechas_debito_automatico` por club |
| 14 | `recordatorio-deuda` | cron | cron (clubes con `morosidad`) | alto: lookup por `numero_socio` mezcla clubes | `_shared/recordatorio-deuda.ts` con `club_id`; día de aviso y zona horaria por club |
| 15 | `recordatorio-eventos` | cron | cron, o RPC que devuelve `club_id` por fila | bajo/medio: agrupar sesiones de clubes distintos | agrupar por `(club_id, sesión)`; zona horaria por club |
| 16 | `registro-tutor` | público | **extra futuro / fuera de la base** (decisión 7) | alto si se publicara sin club: DNI del menor ambiguo | no se publica en la base (sin rol `tutor`); el código queda en el repo sin desplegar. Diseño para cuando vuelva el extra: slug del club, menor buscado sólo en ese club, tutor existente inicia sesión y recibe la membresía del extra, `tutores_menores` con `club_id` |
| 17 | `socios-pagos` | JWT + webhook MP | jwt; webhook → `external_reference` = `<club_id>:<pago_id>` verificado contra `pagos_socios` | alto: un token MP para todos | token MP por club (§7.4); sin rediseñar el flujo |
| 18 | `socios-qr` | JWT lector/socio | jwt del lector → membresía → **puesto** (`puestos_acceso`) | crítico: un escáner validaría carnets de otro club | lookup de `socios` acotado al club del lector (un carnet de otro club da "no encontrado"; el QR puede llevar el `club_id` sólo para mostrar "carnet de otro club"); la regla de servicio y el modo de cámara salen del puesto, no del rol (reemplaza `servicio-por-rol.ts`, §4.5); el acceso se registra con `puesto_id` |
| 19 | `tenis-cron` | cron | cron (clubes con `tenis`) | medio: `tenis_procesar` y outbox globales | `p_club_id` en `tenis_procesar` y `tenis_avisos_*`; `tenisNotificar.ts` lee `tenis_config` por club |
| 20 | `tenis-gestion` | JWT gestor/lector de tenis + anon | jwt | alto: audiencia de novedades y comprobantes de otro club | RPC con `p_club_id = club del JWT`; paths `<club_id>/…`; el "canchero" pasa a ser un lector con puesto del módulo `tenis` |
| 21 | `tenis-invitados` | público (web) | slug en la URL pública para grilla/reserva; token → `tenis_reservas.club_id` para confirmar y subir comprobante | alto: grilla y reservas sin club | `p_club_id` en `tenis_invitado_*`; alias de pago de `tenis_config` del club |

**Push (decisión 10)**: todas las funciones que envían push lo hacen por `_shared/expoPush.ts` y obtienen los tokens sólo con `tokens_push_club(ctx.clubId, destinatarios)` (§5.5), nunca leyendo `push_tokens` por usuario: `notifications`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `aviso-inactividad-gimnasio`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos`, `socios-pagos` (las que hoy leen `push_tokens` o usan `expoPush.ts`) y las de tenis por `_shared/tenisNotificar.ts` (`tenis-cron`, `tenis-gestion`, `tenis-invitados`). En la base dejan de sumar como destinatarios a los tutores (`_shared/tutores.ts`, rol extra futuro); el aviso de un menor va a la cuenta del menor y, donde ya se hace (`aviso-inactividad-gimnasio`), al titular del grupo familiar.

`_shared` con acceso a base (`inventario.md` §4): `recordatorio-deuda.ts`, `tenisNotificar.ts` reciben `clubId` como parámetro obligatorio; `tutores.ts` queda sin uso en la base (extra futuro); `recupero-intentos.ts` sigue global; `club.ts` se elimina (§7); `email.ts`, `tenisReglas.ts`, `recupero-password.ts`, `parse-padron-socios.ts` reciben el club resuelto.

### 3.2 Helper compartido `_shared/club-scope.ts`

```ts
// ilustrativo
export type ClubCtx = { clubId: string; slug: string; via: 'jwt' | 'cron' | 'slug' | 'token' | 'webhook' }

export async function resolveClubFromUser(req: Request): Promise<{ user: User; ctx: ClubCtx; rol: string }> // club activo de la sesión del token + membresía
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
| `carnet` | base | socio | `socios`, `socios_secrets`, `socios-qr` (mostrar y validar el carnet propio) |
| `calendario` | base | socio | `eventos` (lectura de socio), `agenda_socio` |
| `noticias` | base | socio | `noticias`, `notificaciones*`, `notifications` |
| `padron` | base | socio | `socios`, `categorias_socio`, `importar-socios`, `admin-socios` |
| `morosidad` | base | gestion | `importaciones_deuda`, `comprobantes_deuda`, `importar-deuda`, `recordatorio-deuda` |
| `secretaria` | base | gestion | panel `(secretaria)`, `servicios_opcionales`, `socio_servicios`, `importar-servicios` |
| `cobro_cuotas` | base | gestion | `cuotas`, `pagos_socios`, `fechas_debito_automatico`, `recordatorio-debito`, `socios-pagos` |
| `cuerpo_tecnico` | base | club_completo | `divisiones`, `jugadores`, `asistencias`, `equipos`, `mesas_de_partido`, `mesa_jugadores`, `resultados`, `recordatorio-eventos` |
| `eventos_financieros` | base | club_completo | `eventos_financieros*`, `cobranzas`, `egresos_evento`, `pedidos`, `items_pedido` |
| `fichajes` | base | club_completo | `fichajes`, `documentos_fichaje`, bucket `fichajes` |
| `control_acceso` | extra | — | rol `lector`, `puestos_acceso`, `accesos`, escaneo en `socios-qr` (§4.5) |
| `personalizacion` | extra | — | `club_branding`, bucket `club-branding` |
| `tenis` | opcional | — | `tenis_*` (15 tablas, 104 funciones), `tenis-cron`, `tenis-gestion`, `tenis-invitados` |
| `gimnasio` | opcional | — | `gimnasio_*`, `aviso-inactividad-gimnasio`; el control de entrada es un puesto `autoservicio` con servicio de gimnasio (requiere `control_acceso` para escanear) |
| `gimnasio_turnero` | opcional (`requiere gimnasio`) | — | `gimnasio-turnos`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos` |
| `beneficios` | opcional | — | `beneficios`, bucket `beneficios`; lo carga el `admin` del club (el rol `beneficios` es extra futuro) |
| `lesiones` | **fuera de alcance**, `disponible = false` | — | `lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas`, bucket `protocolos`: sin `club_id` en este cambio, cerrados por la restrictiva de módulo (decisión 3) |

El reparto de roles por plan está en §4.5: `admin-usuarios` y `guard_membresia_update` rechazan asignar un rol que no es base o cuyo módulo el club no tiene (p. ej. `entrenador` sin `cuerpo_tecnico`, `lector` sin `control_acceso`). La administración de clubes sin "Club completo" queda en el rol `admin` del club (§6).

### 4.3 Enforcement en el servidor (no sólo UI)

- **Tablas con políticas** del módulo: una segunda RESTRICTIVE por tabla, `<tabla>_modulo`, con `using ((select club_tiene_modulo('<modulo>')))`. Al apagar un módulo, sus datos quedan intactos pero inaccesibles.
- **Funciones DEFINER** del módulo (las `tenis_*`, `gimnasio_*`): chequeo al inicio (`tenis_error('modulo_inactivo')` y equivalente en gimnasio), con `p_club` en las de clase S.
- **Edge Functions**: `requireModulo(ctx, …)` después de resolver el club; los crons sólo iteran clubes con el módulo.
- **Storage**: los buckets de módulo (`beneficios`, `fichajes`, `tenis-comprobantes`) suman la condición del módulo en la restrictiva; `protocolos` (lesiones) queda cerrado sólo por la condición de módulo.
- **Tablas del módulo lesiones** (fuera de alcance): reciben **sólo** la restrictiva `<tabla>_modulo` (sin `club_id`, sin restrictiva de club). Con `disponible = false` es siempre falsa: nadie lee ni escribe, ningún club ve datos de otro.

### 4.4 App y web

- Se elimina `FEATURES` (`app/constants/features.ts`, `web/lib/features.ts`). Los usos pasan a `useModulo('tenis')` (app) y `tieneModulo('tenis')` (web).
- RPC `mis_modulos()` → lista de módulos efectivos del club activo (y `config` de cada uno, p. ej. el turnero).
- **App**: el resultado se guarda en AsyncStorage con clave por `club_id` y se usa al arrancar (también sin conexión, coherente con la cola offline); se revalida al volver a primer plano, al cambiar de club y cada 12 h. Si el servidor rechaza con `modulo_inactivo`, se invalida la caché y se oculta la sección. La UI sólo esconde; quien decide es el servidor.
- **Web (Next.js 16)**: el layout del route group resuelve club y módulos en el servidor por request (cacheado por request; revalidación corta etiquetada por club) y oculta rutas; cada página de módulo valida además en el servidor y responde 404 si el módulo está apagado.
- Navegación por rol: un rol cuyo módulo está apagado no se ofrece en "VISTA ACTIVA".

### 4.5 Roles del producto base y rol `lector` (decisiones 4, 7 y 9)

El producto base tiene sólo estos 8 roles (decisión 7: `admin` confirmado; `tutor` no es base). Viven en `club_membresias.rol` / `roles[]` (§5), no en `profiles`:

| Rol | Plan mínimo / módulo | Responsabilidad |
|---|---|---|
| `socio` | Socio (`carnet`) | Carnet QR, cuotas, noticias, calendario, agenda, servicios |
| `admin` | todos los planes | Administrador **del club**: usuarios de staff, puestos (y su asignación a lectores), divisiones, configuración, beneficios si el club tiene el módulo |
| `secretaria` | Gestión (`secretaria`) | Socios, importadores, deuda, noticias |
| `subcomision` | Club completo (`cuerpo_tecnico`) | Visión global, usuarios de staff, recaudaciones, noticias, informes |
| `coordinador` | Club completo | Calendario de sus divisiones, actividades, mueve jugadores |
| `entrenador` | Club completo | Asistencia, partidos y resultados |
| `manager` | Club completo (`eventos_financieros`, `fichajes`) | Cobranzas de viajes y tercer tiempos, egresos, fichajes |
| `lector` | extra Control de acceso (`control_acceso`) | Escanea carnets en un puesto de acceso |

```sql
-- ilustrativo
alter table public.club_membresias
  add constraint club_membresias_rol_check check (rol = any (array[
    'socio','admin','secretaria','subcomision','coordinador','entrenador','manager','lector'])),
  add constraint club_membresias_roles_check check (roles <@ array[
    'socio','admin','secretaria','subcomision','coordinador','entrenador','manager','lector']),
  add constraint club_membresias_lector_puesto check (not ('lector' = any(roles)) or puesto_id is not null);
```

**Rol `lector` único, atado a un puesto.** `puestos_acceso (id, club_id, nombre, modo, servicio_requerido_id, modulo, activo)` describe cada punto de control del club: `modo = 'autoservicio'` (cámara frontal; el socio acerca su carnet, como hoy `porteria`) o `'atendido'` (cámara trasera; un operador escanea, como hoy `canchero`/`pileta`/`buffet`); `servicio_requerido_id` es el servicio que el socio tiene que tener para pasar (gimnasio, pileta) o NULL (sólo socio activo); `modulo` liga el puesto a un módulo opcional (`tenis`, `gimnasio`) cuando el puesto opera funciones de ese módulo. **Decisión 9 (2026-11-28): puesto fijo por membresía (`club_membresias.puesto_id`)**, reasignable por el `admin` del club desde el panel web (ABM de puestos y edición de la membresía `lector`). Se aceptó la recomendación porque el usuario no tenía preferencia. Motivo: los lectores suelen ser dispositivos fijos o personas con un único puesto, y así la regla de acceso queda en el servidor sin depender de una elección del cliente guardada por sesión. Tradeoff: una persona que cubre dos puestos necesita que el admin la cambie. **Extensión futura posible**: elegir el puesto al iniciar sesión (lista de puestos permitidos + elección por sesión en `sesiones_club`); no entra en este cambio.

`socios-qr` deja de usar `servicio-por-rol.ts`: resuelve la membresía del lector → su puesto → valida que el socio sea del club, esté activo y tenga `servicio_requerido_id` si el puesto lo pide; el modo de cámara también sale del puesto. `accesos` registra `puesto_id` (FK compuesta a `puestos_acceso`) en vez de `punto`; `tenis_checkin` escribe el puesto del lector y `gimnasio_procesar_faltas` lee los accesos de puestos con `modulo = 'gimnasio'`.

Migración de los roles actuales a la base:

| Hoy | En la base | Qué se pierde (pasa a módulo o extra futuro) |
|---|---|---|
| `porteria` (escaneo autoservicio, exige gimnasio) | `lector` + puesto `autoservicio` con servicio de gimnasio y `modulo = 'gimnasio'` | El panel web `(porteria)` de accesos y turnos pasa a ser parte del módulo `gimnasio` para `admin` |
| `canchero` (escaneo atendido + check-in y cobros de tenis) | `lector` + puesto `atendido` con `modulo = 'tenis'` | El check-in y los cobros de tenis son funciones del módulo `tenis` para el lector con puesto de tenis, no un rol |
| `pileta` (escaneo atendido, exige servicio Pileta) | `lector` + puesto `atendido` con servicio de pileta | nada |
| `buffet` (escaneo + promociones) | `lector` + puesto `atendido` para el escaneo | Las promociones a socios pasan a un módulo futuro; en la base las publica el staff como noticias |

**Roles extra (a futuro, con valor agregado).** No forman parte del producto base, el CHECK no los admite y sus políticas quedan sin efecto (mecanismo X del Anexo A). Se pueden reintroducir como extra o como parte de un módulo:

| Rol | Qué hacía | Cómo volvería |
|---|---|---|
| `colaborador` | Ayudante de una división: sólo toma asistencia y recibe el recordatorio de eventos | Extra de Club completo |
| `porteria` | Escaneo autoservicio de gimnasio y panel web de accesos y turnos | Cubierto por `lector` + puesto; el panel, como función del módulo `gimnasio` |
| `canchero` | Escaneo atendido, check-in de reservas y cobros de tenis | Cubierto por `lector` + puesto de tenis |
| `buffet` | Escaneo y promociones a socios (app y panel `(buffet)`) | Escaneo con `lector`; promociones como módulo extra |
| `pileta` | Escaneo atendido con servicio Pileta | Cubierto por `lector` + puesto |
| `beneficios` | Sólo web: carga los comercios del club de beneficios | Rol propio del módulo `beneficios` si el club no quiere dárselo al `admin` |
| `cliente_gimnasio` | No socio con carnet del gimnasio y agenda | Rol del módulo `gimnasio` (cliente sin cuota social) |
| `tutor` (decisión 7) | Adulto no socio vinculado a menores de 13: se autoregistra con `registro-tutor` (verificación en `tutor_verificaciones`, vínculo en `tutores_menores`), ve los datos del menor en sólo lectura (`tutor_menores_ids()` y 12 políticas X) y recibe sus pushes (`_shared/tutores.ts`) | Extra con valor agregado: vuelve con `registro-tutor` por slug de club, `tutores_menores.club_id` y una membresía `tutor` por club (diseño ya resuelto en §3.1 y en el Anexo B) |

**Menores en la base, sin `tutor`.** La cuenta de un menor se maneja como la de cualquier socio (su membresía `socio`, su carnet, sus pushes). Además sigue vigente el vínculo de grupo familiar del padrón (`socios.cabecera_id`): el titular ve a sus dependientes menores de `club_parametros.edad_menor_a_cargo` años (hoy 13) por `dependientes_menores_13_ids()` (políticas `socios_select_titular_de_menor13` y `profiles_select_titular_de_menor13`, y fotos en `socios-fotos`), y `aviso-inactividad-gimnasio` ya manda el aviso de un menor de 18 al titular. `registro-tutor`, `tutores_menores`, `tutor_verificaciones`, `tutor_menores_ids()`, `tutor_verificacion_consumir_intento()` y las políticas de tutor quedan como **extra futuro / fuera de la base** (mecanismo X del Anexo A).

## 5. Identidad multi-club — **Decisión: B** (identidad global + membresías)

Pregunta original: ¿una misma persona (mismo DNI) puede ser socia, tutora o staff de dos clubes, y con qué cuenta? Hechos de partida en `inventario.md` §8. **Decisión del usuario (2026-11-28): alternativa B.**

### 5.1 Alternativas

- **(B) Identidad global + membresías — elegida.** Un usuario de Auth y un `profiles` por persona (global, sin `club_id`); `club_membresias (user_id, club_id, rol, roles[], divisiones[], deporte, puesto_id, activa, …)`; la sesión tiene un club activo (§2.2) y la persona cambia de club desde Mi perfil sin volver a iniciar sesión.
- (A) Una cuenta por club — **descartada**: el mail real sólo puede estar en una cuenta y cambiar de club obliga a cerrar sesión.
- (C) Híbrido (`personas` + un `profiles` por club) — **descartada**: dos tablas de identidad para llegar al mismo resultado que B, con más superficie.

### 5.2 Modelo de datos

| Tabla | Qué guarda | Qué sale |
|---|---|---|
| `profiles` (global) | `id` (= `auth.users.id`), `nombre`, `dni` (único global), `mail_sintetico_omitido`, `activo` (cuenta habilitada en la plataforma), `ultimo_club_id`, `created_at`, `updated_at` | `rol`, `roles[]`, `divisiones[]`, `deporte` pasan a `club_membresias` |
| `club_membresias` (por club) | ver §1.1; UNIQUE `(user_id, club_id)`; `activa` y `hasta` para bajas | — |
| `sesiones_club` | club activo por sesión (§2.2) | — |
| `socios` | `(club_id, profile_id)` único: la persona tiene un socio (y un carnet) por club | `profile_id` deja de ser único global |
| `tutores_menores` | `club_id` copiado del socio menor; sin uso en la base (rol `tutor` extra futuro, decisión 7) | — |
| `push_tokens` | por persona y dispositivo, sin `club_id`; `session_id` del dispositivo (decisión 10, §5.5) | — |

Reglas:

- **Revocación inmediata**: `get_club_id()` valida la membresía activa en cada sentencia (§2.1); desactivar una membresía o un club corta el acceso en la sentencia siguiente, en todos los dispositivos.
- **Qué ve cada club de una persona**: sólo si tiene (o tuvo) membresía en ese club (`profiles_visibles_en_club`, §2.3), y nunca en qué otros clubes está. El staff edita la membresía y el socio de su club, no el perfil global; nombre y DNI los corrige sólo la persona o soporte de plataforma (decisión 8, §2.3).
- **Mail sintético**: `u-<uuid>@<dominio de plataforma>` por persona (uuid aleatorio), independiente del número de socio y del club. Lo usan `importar-socios` y `admin-usuarios` (y `registro-tutor` cuando vuelva el extra) cuando no hay mail real libre; `actualizar-mi-mail` reconoce sintéticos por ese patrón.
- **Carnet TOTP**: `socios_secrets` sigue por socio, o sea por club; una persona en dos clubes tiene dos carnets y la app muestra el del club activo.
- **Super-admin**: sin cambios; `plataforma_admins` es independiente de las membresías (§6.1).

### 5.3 Flujos

| Flujo | Comportamiento |
|---|---|
| **Login por DNI** (`login-dni`) | El DNI identifica a la persona: DNI → `profiles` → mail → contraseña. Sin slug ni club en el pedido, y la respuesta no cambia según cuántos clubes tenga. Después del login el cliente llama a `mis_clubes()` y fija el club activo con `cambiar_club_activo()`: (1) si llegó por una URL o link de club (`/c/<slug>`) y es miembro, ese club; (2) si no, `ultimo_club_id` si sigue vigente; (3) si tiene una sola membresía, ésa; (4) si no, selector de club. Sin membresías activas: pantalla "no tenés clubes activos". |
| **Cambio de club** | Selector en Mi perfil (junto a "VISTA ACTIVA") en app y web; `cambiar_club_activo()`; el cliente invalida cachés por club, recarga `mis_modulos()`, branding y vista activa, y re-suscribe Realtime. Sin re-login. |
| **Importar socios** (`importar-socios`) | Por fila: si el DNI ya es una persona, se crea la membresía `socio` y el socio en este club (sin tocar su usuario, mail ni datos globales); si no, se crea la persona. Un nombre distinto al de la persona no se aplica: se informa en el reporte (decisión 8). El reporte no revela si la persona ya existía. |
| **Corrección de nombre o DNI** | La persona desde Mi perfil, o soporte de plataforma con `corregir_persona(...)` desde `plataforma-admin` (auditado). El staff del club no puede (decisión 8). |
| **Alta de cuenta de staff** (`admin-usuarios`) | Crear o reutilizar la persona (por DNI o mail) + crear o actualizar la membresía con sus roles; la baja desactiva la membresía. Sólo el super-admin puede deshabilitar una persona en la plataforma. |
| **Menor de edad** | Cuenta de socio normal; el titular del grupo familiar (`cabecera_id`) ve sus datos (§4.5). El registro de tutor (`registro-tutor`) es extra futuro (decisión 7). |
| **Push** | Sólo del club activo en cada dispositivo (decisión 10, §5.5). |
| **Mail** (`actualizar-mi-mail`) | Cambia el mail de la persona (vale para todos sus clubes). |

### 5.4 Qué cambia respecto de la versión con alternativas abiertas

Las tareas antes marcadas como dependientes de esta decisión ahora son tareas concretas de B (`tasks.md` grupos 2, 4, 5, 8 y 9). La fuente única del club sigue siendo `get_club_id()` en SQL y `resolveClubFromUser()` en Edge Functions; no hay una implementación provisoria "A/C" que después se reescriba.

### 5.5 Push: sólo del club activo en cada dispositivo (decisión 10)

**Decisión del usuario (2026-11-28)**: una persona recibe push **sólo del club activo en cada dispositivo**, no de todos sus clubes. Los tokens siguen siendo por persona y dispositivo (`push_tokens` global, sin `club_id`); lo que cambia es cómo se sabe el club activo de cada token.

| Criterio | (a) `push_tokens.club_id` actualizado al cambiar de club | (b) **`push_tokens.session_id` + club derivado de `sesiones_club` (recomendada)** |
|---|---|---|
| Fuente del club activo | una copia más, que hay que mantener igual a `sesiones_club` | la misma que usa `get_club_id()` (§2.2): una sola fuente |
| Cambio de club | `cambiar_club_activo()` tiene que actualizar el token del dispositivo (y para saber cuál es, igual necesita el `session_id`) | nada extra: cambia la fila de `sesiones_club` y el token la sigue |
| Cierre o vencimiento de sesión | el token conserva un club viejo hasta que alguien lo limpie | se borra la fila de `sesiones_club` y el token deja de recibir |
| Revocación de membresía | hay que validar la membresía igual al enviar | idem (join con la membresía activa) |

**Recomendación: (b).** Es coherente con §2.2 (el club activo es de la sesión) y no agrega estado que se desincronice. Tradeoff: depende del claim `session_id` (tarea 2.3), igual que `get_club_id()`, y un dispositivo cuya sesión venció no recibe push hasta volver a iniciar sesión (lo que también es correcto).

```sql
-- ilustrativo
alter table public.push_tokens add column session_id uuid;  -- claim session_id del JWT al registrar
-- register_push_token(p_token): upsert por token con usuario_id = auth.uid()
--   y session_id = (auth.jwt() ->> 'session_id')::uuid (el mismo token en una sesión nueva se reasigna)

create function public.tokens_push_club(p_club_id uuid, p_user_ids uuid[])
returns setof text language sql stable security definer set search_path = public as $$
  select t.token
    from public.push_tokens t
    join public.sesiones_club s on s.session_id = t.session_id
                               and s.user_id = t.usuario_id and s.club_id = p_club_id
    join public.club_membresias m on m.user_id = t.usuario_id
                                 and m.club_id = p_club_id and m.activa
   where t.usuario_id = any (p_user_ids)
$$;
-- revoke execute ... from anon, authenticated: sólo service_role
```

Reglas:

- **Registro**: la app registra (o re-registra) su token con `register_push_token()` después de cada inicio de sesión; el cambio de club no re-registra nada. Al cerrar sesión la app borra su token (`push_tokens_delete_own`).
- **Envío**: las Edge Functions que mandan push (§3.1, párrafo "Push") arman primero los destinatarios del club (`ctx.clubId`, membresía activa) y piden los tokens sólo con `tokens_push_club(ctx.clubId, destinatarios)`. Ninguna lee `push_tokens` por usuario directamente (lo exige el chequeo de §3.3). Cada push lleva `data.club_id`.
- **Varios dispositivos**: cada dispositivo recibe sólo los pushes de su propio club activo; la web no recibe push.
- **Notificaciones de un club no activo**: **no se entregan como push** a ese dispositivo y no se reintentan al cambiar de club. Hoy no hay una bandeja de notificaciones para el socio en la app (`notificaciones` sólo la lee la crónica de subcomisión), así que tampoco quedan en una bandeja. El contenido que originó el aviso (la noticia, el evento, la cuota o la deuda, la reserva de tenis) sí se ve en las secciones de ese club al cambiar a él. Una bandeja en la app sería otro cambio.
- **Al tocar un push**: el club del push coincide con el activo del dispositivo; si no coincide (cambió de club entre el envío y el toque), la app llama a `cambiar_club_activo()` antes de navegar y, si la membresía ya no está activa, muestra un aviso y no cambia.
- **Tutores**: en la base no se suman tutores como destinatarios (decisión 7); el aviso de un menor va a la cuenta del menor y, donde ya se hace, al titular del grupo familiar.

## 6. Super-admin, onboarding de un club nuevo y URL por club

### 6.1 Super-admin de plataforma

- `plataforma_admins (user_id)` + `es_superadmin()` (DEFINER, lee esa tabla). **No** es un rol de `club_membresias.roles`: así no aparece en la RLS de ningún club ni puede asignarlo un admin de club. No cambia con la identidad B.
- El super-admin no lee datos de clubes por RLS (la restrictiva no tiene excepción para él). Opera por una Edge Function `plataforma-admin` (JWT + `es_superadmin()` + `service_role`), con acciones acotadas: crear club, cambiar plan y overrides de módulos, crear o reemplazar el primer admin, desactivar un club, publicar versiones de los T&C de plataforma, dar de alta dominios propios (§6.5), corregir nombre o DNI de una persona a pedido (`corregir-persona` → `corregir_persona(...)`, decisión 8; valida que el DNI nuevo no exista), ver métricas agregadas (conteos, no datos personales).
- Cada acción queda en `plataforma_auditoria (actor, accion, club_id, detalle, created_at)`.
- Panel web nuevo `(plataforma)` en `web/` (guard: `es_superadmin()`), en `elvestuario.com/plataforma`, fuera de las rutas `/c/<slug>`.
- `admin` es admin **del club** (hoy "transversal"): gestiona usuarios de staff y puestos de acceso, asigna `deporte`, crea divisiones y carga beneficios dentro de su club.

### 6.2 Alta de un club

Acción `crear-club` de `plataforma-admin`, que llama a `crear_club(...)` (DEFINER, sólo `service_role`) en una transacción:

1. Fila en `clubs` (slug, nombre, nombre corto, plan, zona horaria, `config` con contacto y alias de pago), `club_parametros` con los defaults actuales (13, 20, 3, 22, 20), `club_branding` vacío, `club_deportes`, `club_modulos` (extras y opcionales elegidos).
2. Singletons: `gimnasio_config` (si `gimnasio`), `division_automatica_config` (`activa = false`), `tenis_config` + `tenis_horarios` (7 filas) + `tenis_canchas` (si `tenis`, cantidad elegida), como hoy hace `supabase/seed.sql`.
3. Catálogos iniciales: categorías de socio por defecto con sus flags (`exenta`, `beca_deporte`, `es_cliente_gimnasio`), servicios por deporte con `deporte`/`tipo`, divisiones por deporte si el plan es Club completo (opcional, plantilla por deporte); si el club tiene `control_acceso`, un puesto de acceso inicial.
4. `club_contadores` (`numero_socio = 0`).
5. Primer admin: la Edge Function busca la persona por mail (o DNI); si existe, le crea la membresía `admin` del club (y la persona lo ve en su selector de clubes); si no, crea el usuario con `auth.admin.inviteUserByEmail`, su `profiles` global y la membresía `admin`.
6. Storage: no hay que crear carpetas (los prefijos de Storage son virtuales); el primer upload crea `<club_id>/…`.
7. Auditoría.

Los términos y condiciones **no** se crean por club: hay un único T&C de plataforma (§1.2) y el primer ingreso de cada persona pide aceptarlo si no aceptó la versión vigente.

Desactivar un club (`clubs.activo = false`) hace que `get_club_id()` devuelva NULL para sus sesiones y que los crons lo salteen; no borra datos.

### 6.3 Carga del padrón

- **Importador CSV genérico** (default para clubes nuevos): plantilla con columnas `numero_socio` (opcional; si falta se numera con `club_contadores`), `dni`, `apellido`, `nombre`, `fecha_nacimiento`, `sexo`, `email`, `telefono`, `categoria`, `dni_titular_grupo` (para `cabecera_id`), `servicios` (separados por `;`). Usa el mismo flujo de `importar-socios` (vista previa / dry-run, reporte, aplicar) con un parser nuevo `_shared/parse-padron-generico.ts`, y la regla de identidad B de §5.3 (persona existente por DNI ⇒ sólo membresía y socio).
- **NUVIX** queda como integración opcional por club: `clubs.config.integraciones.padron = 'generico' | 'nuvix'` elige el parser (`parse-padron-socios.ts`, `parse-padron-servicios.ts`) y habilita `importar-deuda` con el formato NUVIX. Los mapeos NUVIX hardcodeados quedan dentro de ese parser.
- **Auto-registro de socios: fuera de alcance, change posterior** (decisión 5). En este cambio el padrón se carga sólo con el importador. El flujo público de solicitud de alta con aprobación (y su tabla `solicitudes_alta`) se diseña en otro cambio.

### 6.4 Club demo y seed

`supabase/seed.sql` pasa a crear dos clubes: `demo` (el "Club Demo" actual, con todos sus datos) y `demo-b` (mínimo: un usuario por rol base y una fila por tabla), más una persona con membresía en los dos y un titular de grupo familiar con un dependiente menor en cada uno, usados por la suite de aislamiento. Un club demo comercial (para mostrar el producto) se crea con `crear_club` + un script de datos ficticios, nunca con datos reales.

### 6.5 URL por club y dominio propio (decisión 6)

**Un solo sitio, `elvestuario.com`, con path por club**: `elvestuario.com/c/<slug>/…` para todo lo que es de un club (página de entrada con nombre y logo, login con preselección del club, paneles web de staff, grilla pública de tenis invitados, links de mails; el registro de tutor cuando vuelva el extra). El panel de plataforma vive en `elvestuario.com/plataforma`.

- **Web (Next.js 16)**: las rutas de club pasan a un segmento `app/c/[slug]/…` que contiene los route groups actuales (`(subcomision)`, `(secretaria)`, …). El layout del segmento resuelve `club_publico(slug)` (404 si no existe o está inactivo) y, con sesión, compara con `get_club_id()` (§2.2): si la persona es miembro, fija ese club como activo; si no, 404 en las páginas privadas.
- **Dominio propio del club = extra pago** (`modulos.codigo = 'dominio_propio'`, tipo extra). Tabla `club_dominios (dominio PK, club_id, principal, verificado_at)` en lugar de una columna `clubs.dominio_propio`: admite apex + `www`, guarda el estado de verificación y permite cambiar de dominio sin perder el anterior. El proxy de Next.js 16 (`proxy.ts`, antes `middleware.ts`) mira el host: si no es `elvestuario.com`, busca el dominio (RPC `club_por_dominio(host)`, cacheada con revalidación corta) y reescribe la request a `/c/<slug>/…`; un host desconocido responde 404.
- **Vercel**: cada dominio propio se agrega al proyecto de la web (API de dominios de Vercel, desde la acción de `plataforma-admin`); el club configura su DNS (CNAME o A según Vercel) y el certificado lo emite Vercel. A confirmar al implementar: límite de dominios por proyecto del plan contratado.
- **Auth con dominio propio**: las cookies de sesión son por host, así que la sesión de `elvestuario.com` no viaja al dominio del club (se inicia sesión de nuevo ahí); cada dominio tiene que estar en la lista de URLs de redirección de Supabase Auth (paso operativo de `docs/SETUP_INFRA.md`).
- **Mails**: los links usan el dominio principal del club si tiene uno verificado; si no, `elvestuario.com/c/<slug>/…` (`siteUrl` de plataforma, §7.1). El remitente sigue siendo de la plataforma (§7.4); mails con dominio propio quedan fuera de alcance.
- **App (deep links)**: scheme `elvestuario://c/<slug>/…` y universal links / app links sobre `https://elvestuario.com/c/<slug>/…` (archivos `apple-app-site-association` y `assetlinks.json` servidos por la web). Al abrir un link de club, si la persona es miembro, la app llama a `cambiar_club_activo()` y navega; si no, muestra la página pública del club o abre la web. Los dominios propios **no** se asocian a la app (los dominios asociados se fijan en el build); sus links abren la web.

## 7. Qué pasa de `CLUB_CONFIG`, feature flags y SQL hardcodeado a configuración por club

### 7.1 `CLUB_CONFIG` (`app/config/club.ts`, `web/config/club.ts`, `supabase/functions/_shared/club.ts`)

| Clave | Destino | Comentario |
|---|---|---|
| `appNombre` | constante de plataforma (`app/config/plataforma.ts` y equivalentes) | nombre del producto |
| `nombre` | `clubs.nombre` | |
| `nombreCorto` | `clubs.nombre_corto` | |
| `fundacion` | `club_branding.fundacion` | Personalización |
| `siteUrl` | constante de plataforma (env, `https://elvestuario.com`) + `clubs.slug` para armar `/c/<slug>/…`, o el dominio principal de `club_dominios` si el club tiene el extra (§6.5) | URLs de mails, de tenis invitados y deep links |
| `appScheme` | constante de plataforma | una sola app |
| `syntheticEmailDomain` | constante de plataforma; local-part `u-<uuid>` por persona (§5.2) | independiente del número de socio y del club |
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
| `FEATURES.lesiones` (app y web) | módulo `lesiones` (`modulos.disponible = false`; fuera de alcance, decisión 3) |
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
| Servicio por rol `'%gimnasio%'`, `'%pileta%'`; `'gimnasio becado'` | `socios-qr` (`servicio-por-rol.ts`), `aviso-inactividad-gimnasio` | `servicios_opcionales.tipo` (`deporte` / `gimnasio` / `pileta` / `otro`) y `puestos_acceso.servicio_requerido_id` (§4.5): la regla es del puesto, no del rol |
| Deportes `rugby`, `hockey`, `tenis` (CHECK y default `divisiones.deporte = 'rugby'`) | baseline | `deportes` + `club_deportes`; sin default |
| `'tenis'` como deporte del gestor y `accesos.punto` | `es_gestor_tenis`, `tenis_perfil_gestor`, `tenis_checkin`, `tenis_audiencia_novedades`, `tenis_cargo_jugador` | deporte del gestor: sin cambio (valor de dominio del módulo); `accesos.punto` → `accesos.puesto_id` (§4.5) |
| Zona horaria `America/Argentina/Buenos_Aires` | `_destino_division_por_servicio`, `asignar_division_por_servicio`, `asignar_divisiones_pendientes`, `pase_de_temporada`, `reclamar_recordatorios_eventos`, `tenis_local`, `tenis_ts`; `recordatorio-deuda` | `clubs.zona_horaria` (helper `club_ahora(club)`) |
| UTC−3 fijo | `gimnasio_ahora`, `gimnasio_procesar_faltas`; `_shared/accesosRango.ts`, `gimnasio-turnos*`, `tenisReglas.ts` (`-03:00`) | `clubs.zona_horaria` |
| Edad 13 (dependientes a cargo del titular) | `es_menor_de_13` | `club_parametros.edad_menor_a_cargo` (la función pasa a `es_menor_a_cargo(fecha, club)`) |
| Día de débito de respaldo 20 y margen 3 | `importar_deuda_nuvix` | `club_parametros.dia_debito_respaldo`, `margen_debito_dias` |
| Día 22 del aviso de deuda | `_shared/recordatorio-deuda.ts` (`DIA_AVISO_DEUDA`) y cron | `club_parametros.dia_aviso_deuda` |
| 20 días de inactividad del gimnasio | `aviso-inactividad-gimnasio` | `club_parametros.dias_inactividad_gimnasio` |
| Mapeos NUVIX | `_shared/parse-padron-socios.ts`, `_shared/parse-padron-servicios.ts` | quedan dentro de la integración NUVIX (§6.3) |
| Roles que gestiona subcomisión | `guard_profile_role_update` | global (modelo de roles), filtrado por módulos del club (§4.2) |
| Fecha ancla `'2026-11-22'`, texto `'Socio a designar'` | `tenis_horarios_guardar`, `tenis_nombre_persona` | sin cambio |
| `accesos.punto = 'gimnasio'` | `gimnasio_procesar_faltas` | accesos de puestos con `modulo = 'gimnasio'` (§4.5) |

### 7.4 Secrets por club

`MERCADOPAGO_ACCESS_TOKEN` y `CLUB_EMAIL_FROM` dejan de ser secrets globales de Edge Functions: se guardan en Supabase Vault con nombre `club:<club_id>:<clave>` y los lee sólo `service_role` desde `club-scope.ts`. El remitente de mails pasa a ser de la plataforma con `Reply-To` del club, también cuando el club tiene dominio propio web (§6.5): mails con dominio propio quedan fuera de alcance.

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
| `protocolos_storage_select` abierto a todo `authenticated` | Documentos de protocolos visibles a todos | **En este cambio** sólo se cierra: el bucket queda detrás de la condición de módulo `lesiones` (apagado). Corregir la política es requisito del cambio que habilite el módulo (fuera de alcance) |
| 20 tablas con RLS y 0 políticas | No es una fuga (cerradas para `authenticated`), pero su seguridad depende 100 % de las funciones DEFINER y de `service_role` | **En este cambio**: restrictiva igual + estrategia S/U en todas sus funciones + tests de RPC |
| 9 políticas `USING (true)` | Dentro de un club se mantiene; entre clubes, abierto | **En este cambio** el cruce entre clubes (R); revisar por rol en un cambio aparte |
| Guards eximen `auth.uid() IS NULL` | `service_role` pasa sin control | **En este cambio**: chequeo de `club_id` antes de la exención; filtro manual en Edge Functions |
| Un único token de Mercado Pago | Pagos de un club acreditados a otro | **En este cambio**: token por club (§7.4); el flujo de pagos no se rediseña |

## 10. No objetivos

- Design system **Pizarra** (sólo el dato `club_branding`).
- Facturación del SaaS a los clubes (cobro de planes y extras, medios de pago de la plataforma); el extra `dominio_propio` se modela como módulo pero su cobro no.
- Rediseño de Mercado Pago o de la integración con un banco.
- **Módulo lesiones** (decisión 3): no se diseñan lesiones por club ni catálogos de protocolos. `lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas` y el bucket `protocolos` quedan como están (sin `club_id`), con sus 28 políticas sin cambio de texto, cerrados por la restrictiva de módulo con `modulos.disponible = false` para todos los clubes. Habilitarlo requiere otro cambio.
- **Auto-registro de socios** (decisión 5): change posterior. No se crean `solicitudes_alta` ni la Edge Function `alta-socio`.
- **Términos y condiciones por club** (decisión 2): sólo hay T&C de plataforma; un reglamento propio del club no se modela.
- **Roles extra** (`colaborador`, `porteria`, `canchero`, `buffet`, `pileta`, `beneficios`, `cliente_gimnasio`, decisión 4; `tutor` con `registro-tutor`, decisión 7): no forman parte de la base; se pueden sumar después como extras o módulos (§4.5). Tampoco se diseña el módulo de promociones que reemplazaría a `buffet`.
- Subdominio por club; mails con dominio propio del club (el dominio propio web sí está, como extra, §6.5).
- Portar los 24 scripts psql existentes a pgTAP (cambio aparte).
- Elegir el puesto del lector al iniciar sesión (extensión futura posible, decisión 9).
- Bandeja de notificaciones en la app para avisos de clubes no activos (decisión 10).

## 11. Decisiones tomadas (2026-11-28) y preguntas abiertas

### 11.1 Decisiones tomadas

| # | Tema | Decisión | Dónde se aplica |
|---|---|---|---|
| 1 | Identidad multi-club | **B**: persona global (`profiles` sin `club_id`) + `club_membresias`; club activo por sesión; cambio de club sin re-login | §2.1, §2.2, §2.3, §2.4, §5, §6.2, `specs/identidad-multi-club` |
| 2 | Términos y condiciones | **Sólo de plataforma**: `terminos_versiones` sin `club_id`, aceptación por persona | §1.2, §1.4, §2.8, §6.2, `specs/onboarding-club` |
| 3 | Lesiones | **Fuera de alcance por ahora**: tablas sin cambio, cerradas por el kill switch del módulo | §1.2, §2.3, §4.2, §4.3, §10, Anexo A (F), Anexo B |
| 4 | Roles | **Sólo roles base**; `lector` único con `puestos_acceso`; el resto, extras futuros (lista final en la decisión 7) | §4.5, `specs/planes-modulos` |
| 5 | Auto-registro de socios | **Posterior**: fuera de este cambio | §6.3, §10 |
| 6 | URL | **Un sitio, `elvestuario.com/c/<slug>/…`**; dominio propio = extra pago (`club_dominios`) | §6.5, §7.1, `specs/onboarding-club` |
| 7 | Roles base confirmados | **`admin` del club confirmado**; roles base: `socio`, `admin`, `secretaria`, `subcomision`, `coordinador`, `entrenador`, `manager`, `lector`. **`tutor` no es base**: pasa a rol extra a futuro; el menor se maneja como cuenta de socio y el titular del grupo familiar (`cabecera_id`) sigue viendo a sus dependientes; `registro-tutor`, `tutores_menores`, `tutor_menores_ids()` y las 12 políticas de tutor quedan fuera de la base (X) | §1.2, §2.3, §2.4, §3.1, §4.5, §5.3, §10, Anexo A (X), Anexo B, `specs/planes-modulos`, `specs/identidad-multi-club` |
| 8 | Corrección de datos personales | **Nombre y DNI sólo los corrige la persona o soporte de plataforma** (super-admin, auditado); nunca el staff del club. El club edita membresía y campos del socio; los importadores no pisan nombre ni DNI de una persona existente y reportan las diferencias | §2.3, §3.1, §5.2, §5.3, §6.1, Anexo A (G), Anexo B, `specs/identidad-multi-club`, `specs/edge-functions-club-scope` |
| 9 | Puesto del lector | **Puesto fijo por membresía** (`club_membresias.puesto_id`), reasignable por el admin del club desde el panel web; elegir el puesto al iniciar sesión queda como extensión futura. Se aceptó la recomendación porque el usuario no tenía preferencia | §1.1, §4.5, §10, `specs/planes-modulos` |
| 10 | Push con varios clubes | **Sólo del club activo en cada dispositivo**: `push_tokens.session_id` → `sesiones_club`; los envíos piden tokens con `tokens_push_club()`; los avisos de un club no activo no se entregan como push (el contenido se ve al cambiar de club) | §1.2, §3.1, §5.5, §10, Anexo A (G), Anexo B, `specs/identidad-multi-club`, `specs/edge-functions-club-scope` |

### 11.2 Preguntas abiertas

Ninguna. Las cuatro preguntas que quedaban (confirmación de roles base, corrección de datos personales, puesto del lector y push con varios clubes) se respondieron el 2026-11-28 y son las decisiones 7 a 10. Quedan sólo verificaciones técnicas de implementación, que no son decisiones de producto: el claim `session_id` (tarea 2.3), la limpieza de `sesiones_club` (§2.1) y el límite de dominios por proyecto en Vercel (§6.5).
