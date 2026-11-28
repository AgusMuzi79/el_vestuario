# Inventario multi-tenant — base para el diseño

Cambio: `multi-tenant-base` (Fase 4, sólo diseño). Estado de partida: `supabase/migrations/00000000000000_baseline.sql` (schema-only, sin columna de tenant), `supabase/seed.sql`, `supabase/functions/**`, `app/**`, `web/**`. Los conteos salen de parsear el baseline con scripts estáticos; la detección de lecturas/escrituras en funciones es por regex y puede omitir SQL dinámico. No incluye datos, secretos ni PII.

Objetivo del diseño que este inventario alimenta: tabla `clubs`, `club_id NOT NULL` en las tablas de negocio, helper `get_club_id()` leído de `profiles`, reescritura de todas las políticas RLS para filtrar por club, prefijo `<club_id>/` en Storage y filtro manual por club en las Edge Functions con `service_role`.

## Contenido

1. Tablas de negocio
2. Políticas RLS
3. Funciones SQL y triggers
4. Edge Functions
5. Storage
6. Crons
7. CLUB_CONFIG y feature flags
8. Auth e identidad
9. Conteos finales

## 1. Tablas de negocio (`public`)

Fuente: `supabase/migrations/00000000000000_baseline.sql`, parseado estáticamente. 73 tablas, todas con RLS habilitado. No hay vistas. Ninguna tiene columna de tenant hoy.

Leyenda de propuesta: **directo** = columna `club_id NOT NULL` con FK a `clubs` e índice; **hijo: copiar del padre** = columna directa cuyo valor se toma del padre (por trigger o FK compuesta `(club_id, padre_id)`), para que la RLS no dependa de un JOIN; **derivado** = sin columna, el club se resuelve por la FK; **global** = tabla de plataforma, sin club.

| Tabla | Propósito | Tipo | FK para derivar el club | RLS | Políticas | Propuesta |
|---|---|---|---|---|---|---|
| `accesos` | Escaneos QR por punto de control | log/auditoría-por-club | socio_id (nullable: invitados) | sí | 1 | `club_id NOT NULL` directo |
| `asistencias` | Asistencia por evento y jugador | negocio-por-club | evento_id / division_id | sí | 12 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `beneficios` | Comercios adheridos al club de beneficios | catálogo-por-club | — (sin FK) | sí | 9 | `club_id NOT NULL` directo |
| `categorias_socio` | Categorías de socio y monto mensual | catálogo-por-club | — (sin FK) | sí | 4 | `club_id NOT NULL` directo |
| `categorias_socio_historial` | Historial de precios por categoría | log/auditoría-por-club | categoria_id | sí | 1 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `cobranzas` | Cobros a jugadores por evento financiero | negocio-por-club | evento_financiero_id | sí | 11 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `comprobantes_deuda` | Detalle de deuda NUVIX importada | negocio-por-club | importacion_id | sí | 3 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `cuotas` | Cuotas mensuales del socio | negocio-por-club | socio_id | sí | 6 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `division_automatica_config` | Interruptor de división automática | config-singleton-por-club | — (singleton id=true) | sí | 0 | `club_id NOT NULL` directo |
| `divisiones` | Divisiones deportivas (edad, rama, línea) | catálogo-por-club | — (sin FK al club) | sí | 5 | `club_id NOT NULL` directo |
| `documentos_fichaje` | Documentos adjuntos de un fichaje | negocio-por-club | fichaje_id | sí | 9 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `egresos_evento` | Gastos de un evento financiero | negocio-por-club | evento_financiero_id | sí | 6 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `equipos` | Subequipos de una división | negocio-por-club | division_id | sí | 8 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `eventos` | Calendario: entrenamiento, partido, actividad | negocio-por-club | division_id | sí | 14 | `club_id NOT NULL` directo |
| `eventos_financieros` | Viajes, tercer tiempo, recaudaciones | negocio-por-club | division_id (nullable: global) | sí | 13 | `club_id NOT NULL` directo |
| `eventos_financieros_divisiones` | Divisiones de cada evento financiero | unión/puente | evento_financiero_id | sí | 5 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `fechas_debito_automatico` | Fechas de débito bancario del mes | catálogo-por-club | — (sólo creado_por) | sí | 1 | `club_id NOT NULL` directo |
| `fichajes` | Fichaje federativo del jugador | negocio-por-club | jugador_id | sí | 8 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `gimnasio_config` | Configuración del turnero del gimnasio | config-singleton-por-club | — (singleton id=1) | sí | 1 | `club_id NOT NULL` directo |
| `gimnasio_faltas_eventos` | Avisos y bajas por faltas | log/auditoría-por-club | socio_id | sí | 1 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `gimnasio_franjas` | Franjas semanales con cupo | catálogo-por-club | — (sin FK) | sí | 1 | `club_id NOT NULL` directo |
| `gimnasio_franjas_excepciones` | Cierres o excepciones por fecha | catálogo-por-club | franja_id (nullable: cierre general) | sí | 1 | `club_id NOT NULL` directo |
| `gimnasio_reservas` | Reservas de turno del gimnasio | negocio-por-club | socio_id / franja_id | sí | 1 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `gimnasio_turnos_fijos` | Turnos fijos recurrentes | negocio-por-club | socio_id / franja_id | sí | 1 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `grtp_etapas` | Etapas de retorno gradual al juego | global/plataforma | — | sí | 2 | sin `club_id` (global) |
| `importaciones_deuda` | Corridas del importador de deuda | log/auditoría-por-club | — (sólo importado_por) | sí | 2 | `club_id NOT NULL` directo |
| `importaciones_servicios` | Corridas del importador de servicios | log/auditoría-por-club | — (sólo importado_por) | sí | 2 | `club_id NOT NULL` directo |
| `importaciones_socios` | Corridas del importador de padrón | log/auditoría-por-club | — (sólo importado_por) | sí | 1 | `club_id NOT NULL` directo |
| `items_pedido` | Ítems de un pedido | negocio-por-club | pedido_id | sí | 9 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `jugadores` | Jugador por (DNI, división) | negocio-por-club | division_id | sí | 11 | `club_id NOT NULL` directo |
| `lesiones` | Lesiones de jugadores | negocio-por-club | jugador_id / division_id | sí | 10 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `mesa_jugadores` | Jugadores de la mesa de partido | unión/puente | mesa_id | sí | 10 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `mesas_de_partido` | Planilla de un partido por equipo | negocio-por-club | evento_id | sí | 9 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `noticias` | Noticias y promociones | negocio-por-club | division_id (nullable) | sí | 12 | `club_id NOT NULL` directo |
| `notificaciones` | Notificaciones manuales o del sistema | negocio-por-club | origen_usuario_id (nullable) | sí | 8 | `club_id NOT NULL` directo |
| `notificaciones_destinatarios` | Destinatarios de una notificación | unión/puente | notificacion_id | sí | 9 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `pagos_socios` | Pagos registrados del socio | negocio-por-club | socio_id / cuota_id | sí | 5 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `pedidos` | Pedidos de un evento financiero | negocio-por-club | evento_financiero_id | sí | 9 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `profiles` | Cuenta: rol, roles[], divisiones, deporte, DNI | identidad (pendiente §8) | id -> auth.users | sí | 11 | `club_id NOT NULL` directo |
| `protocolo_alertas` | Alertas de un protocolo de lesión | global/plataforma | protocolo_id | sí | 2 | sin `club_id` (global) |
| `protocolo_pasos` | Pasos de un protocolo de lesión | global/plataforma | protocolo_id | sí | 2 | sin `club_id` (global) |
| `protocolos` | Documentos de protocolo subidos | catálogo-por-club | — (sólo subido_por) | sí | 7 | `club_id NOT NULL` directo |
| `protocolos_lesion` | Protocolos de lesión estructurados | global/plataforma | — | sí | 2 | sin `club_id` (global) |
| `push_tokens` | Tokens push por dispositivo | global/plataforma | usuario_id -> profiles | sí | 8 | derivado vía FK (sin columna) |
| `reconciliaciones_socios` | Corridas de reconciliación de socios | log/auditoría-por-club | — (sólo ejecutado_por) | sí | 1 | `club_id NOT NULL` directo |
| `recordatorio_eventos_envios` | Registro del cron de recordatorios | log/auditoría-por-club | — (sin FK) | sí | 0 | `club_id NOT NULL` directo |
| `recordatorios_deuda_envios` | Registro del aviso mensual de deuda | log/auditoría-por-club | — (sin FK) | sí | 1 | `club_id NOT NULL` directo |
| `recupero_intentos` | Rate limit del recupero de contraseña | global/plataforma | — (clave HMAC) | sí | 0 | sin `club_id` (global) |
| `resultados` | Resultado de partido por equipo | negocio-por-club | evento_id | sí | 12 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `servicios_opcionales` | Catálogo de servicios (deportes, gimnasio, pileta) | catálogo-por-club | — (sin FK) | sí | 2 | `club_id NOT NULL` directo |
| `socio_servicios` | Servicios contratados por socio | unión/puente | socio_id | sí | 3 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `socios` | Padrón de socios | negocio-por-club | profile_id / categoria_id | sí | 8 | `club_id NOT NULL` directo |
| `socios_secrets` | Secreto TOTP del carnet | negocio-por-club | socio_id (PK) | sí | 0 | derivado vía FK (sin columna) |
| `solicitudes_baja` | Pedidos de baja de cuenta | negocio-por-club | profile_id / socio_id | sí | 4 | `club_id NOT NULL` directo |
| `tenis_avisos_gestores` | Outbox push a gestores de tenis | log/auditoría-por-club | reserva_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tenis_avisos_jugadores` | Outbox push a jugadores de tenis | log/auditoría-por-club | reserva_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tenis_bloques` | Bloqueos de cancha (clase, torneo) | catálogo-por-club | cancha_id (nullable: todas) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_canchas` | Canchas de tenis | catálogo-por-club | — (sin FK) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_cobros_ajustes` | Ajustes de cobro al editar reserva | negocio-por-club | reserva_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tenis_config` | Reglas y precios de tenis | config-singleton-por-club | — (singleton id=true) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_horarios` | Horario de apertura por día | config-singleton-por-club | — (PK dia_semana) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_infracciones` | Infracciones de tenis (no-show) | negocio-por-club | socio_id / invitado_id / reserva_id (nullables) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_invitados` | Invitados no socios de tenis | negocio-por-club | — (sin FK) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_invitados_intentos` | Rate limit de reservas de invitados | global/plataforma | — (clave) | sí | 0 | sin `club_id` (global) |
| `tenis_novedades` | Cartelera de tenis | negocio-por-club | — (sólo creado_por) | sí | 0 | `club_id NOT NULL` directo |
| `tenis_reserva_jugadores` | Jugadores por reserva (cargo, cobro) | unión/puente | reserva_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tenis_reservas` | Reservas de cancha de tenis | negocio-por-club | cancha_id | sí | 0 | `club_id NOT NULL` directo |
| `tenis_reservas_historial` | Historial versionado de reservas | log/auditoría-por-club | reserva_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tenis_suspensiones` | Suspensiones de jugadores de tenis | negocio-por-club | socio_id / invitado_id (nullables) | sí | 0 | `club_id NOT NULL` directo |
| `terminos_aceptaciones` | Aceptaciones de términos por usuario | unión/puente | version_id / profile_id | sí | 3 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `terminos_versiones` | Versiones de términos y condiciones | catálogo-por-club | — (sólo publicado_por) | sí | 2 | `club_id NOT NULL` directo |
| `tutor_verificaciones` | Verificación de alta de tutor | negocio-por-club | socio_id | sí | 0 | `club_id NOT NULL` directo (hijo: copiar del padre) |
| `tutores_menores` | Vínculo tutor y menor | unión/puente | socio_id | sí | 2 | `club_id NOT NULL` directo (hijo: copiar del padre) |

Notas de clasificación (decisiones abiertas, no tomadas):

- `profiles` depende del modelo de identidad (§8): si una persona puede estar en dos clubes, `rol`/`roles`/`divisiones`/`deporte` no pueden vivir en `profiles` 1:1 con `auth.users` y harían falta membresías por club.
- `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas` y `grtp_etapas` son contenido estándar de rugby (UAR): candidatos a catálogo global de plataforma. Si cada club los edita, pasan a catálogo-por-club.
- `push_tokens` es por usuario/dispositivo (`token` único global); queda global mientras `profiles` sea global. `terminos_versiones` puede ser de plataforma (T&C del producto) o por club (reglamento propio).
- `recupero_intentos` y `tenis_invitados_intentos` son rate limits por clave HMAC/IP: globales salvo que se quiera límite por club.
- Tablas cuya FK no alcanza para derivar el club (sin FK o con FK nullable): `accesos`, `beneficios`, `categorias_socio`, `divisiones`, `eventos_financieros`, `fechas_debito_automatico`, `gimnasio_franjas`, `gimnasio_franjas_excepciones`, `importaciones_*`, `noticias`, `notificaciones`, `protocolos`, `reconciliaciones_socios`, `recordatorio*_envios`, `servicios_opcionales`, `tenis_bloques`, `tenis_canchas`, `tenis_infracciones`, `tenis_invitados`, `tenis_novedades`, `tenis_suspensiones`, `terminos_versiones` y los singletons. Ahí `club_id` directo es obligatorio.

### 1.1 Tablas singleton de configuración

| Tabla | Clave actual | Restricción singleton | Cambio propuesto |
|---|---|---|---|
| `gimnasio_config` | `id smallint DEFAULT 1` (PK) | `CHECK (id = 1)` | PK `club_id`; quitar `id` y su CHECK. Las funciones `gimnasio_*` fallan con "gimnasio_config no tiene fila (id = 1)". |
| `division_automatica_config` | `id boolean DEFAULT true` (PK) | `CHECK (id)` | PK `club_id`; quitar `id` y su CHECK. Lee `_division_automatica_activa()`. |
| `tenis_config` | `id boolean DEFAULT true` (PK) | `CHECK (id)` | PK `club_id`; quitar `id`. `alias_pago` default `club.demo.tenis` pasa a dato del club. |
| `tenis_horarios` | `dia_semana` (PK) | una fila por día (1..7) | PK `(club_id, dia_semana)`. |
| `fechas_debito_automatico` | `id` (PK) | `UNIQUE (fecha)` | `UNIQUE (club_id, fecha)`. No es singleton, pero hoy hay un único calendario global. |

El seed (`supabase/seed.sql`) inserta las filas singleton (`gimnasio_config`, `division_automatica_config`, `tenis_config`, `tenis_horarios`, `tenis_canchas`): en multi-club el alta de un club debe crearlas.

### 1.2 Restricciones UNIQUE / PK / EXCLUDE

Hay 120 restricciones de unicidad (73 PK, 29 UNIQUE, 16 UNIQUE INDEX, 2 EXCLUDE). Las PK son `id uuid` salvo los singletons (§1.1), `socios_secrets (socio_id)` y `recupero_intentos (clave)`: no cambian. Resto:

| Tabla | Restricción | Tipo | Columnas | Cambio propuesto |
|---|---|---|---|---|
| `accesos` | `accesos_id_cola_uq` | UNIQUE INDEX | `(id_cola)` | Mantener global (UUID de cola offline generado en el dispositivo) |
| `asistencias` | `asistencias_evento_id_jugador_id_key` | UNIQUE | `(evento_id, jugador_id)` | Sin cambio (ids ya pertenecen a un club) |
| `cobranzas` | `cobranzas_evento_financiero_id_jugador_id_key` | UNIQUE | `(evento_financiero_id, jugador_id)` | Sin cambio |
| `cuotas` | `cuotas_socio_id_periodo_key` | UNIQUE | `(socio_id, periodo)` | Sin cambio |
| `divisiones` | `divisiones_recibe_adultos_unico` | UNIQUE INDEX | `(deporte, rama) WHERE (activa AND recibe_adultos)` | `(club_id, deporte, rama) WHERE activa AND recibe_adultos` |
| `equipos` | `equipos_division_nombre_key` | UNIQUE INDEX | `(division_id, nombre)` | Sin cambio (division_id ya es de un club) |
| `eventos_financieros_divisiones` | `eventos_financieros_divisione_evento_financiero_id_division_key` | UNIQUE | `(evento_financiero_id, division_id)` | Sin cambio |
| `fechas_debito_automatico` | `fechas_debito_automatico_fecha_key` | UNIQUE | `(fecha)` | `(club_id, fecha)` |
| `gimnasio_faltas_eventos` | `gimnasio_faltas_eventos_uq` | UNIQUE | `(socio_id, franja_id, tipo, fecha_ref)` | Sin cambio |
| `gimnasio_franjas` | `gimnasio_franjas_sin_solape` | EXCLUDE | `gist (dia_semana WITH =, tsrange(('2000-01-01'::date + hora_desde), ('2000-01-01'::date + hora_hasta), '[)') W…` | Agregar `club_id WITH =` al EXCLUDE (hoy dos clubes no podrían tener franjas superpuestas) |
| `gimnasio_franjas_excepciones` | `gimnasio_excepciones_fecha_franja_uq` | UNIQUE INDEX | `(fecha, franja_id) WHERE (franja_id IS NOT NULL)` | Sin cambio (franja_id es de un club) |
| `gimnasio_franjas_excepciones` | `gimnasio_excepciones_fecha_general_uq` | UNIQUE INDEX | `(fecha) WHERE (franja_id IS NULL)` | `(club_id, fecha) WHERE franja_id IS NULL` |
| `gimnasio_reservas` | `gimnasio_reservas_activa_uq` | UNIQUE INDEX | `(socio_id, franja_id, fecha) WHERE (estado <> 'cancelada')` | Sin cambio |
| `gimnasio_turnos_fijos` | `gimnasio_turnos_fijos_activo_uq` | UNIQUE INDEX | `(socio_id, franja_id) WHERE activo` | Sin cambio |
| `grtp_etapas` | `grtp_etapas_numero_key` | UNIQUE | `(numero)` | Global si el catálogo es de plataforma; `(club_id, numero)` si es por club |
| `importaciones_deuda` | `importaciones_deuda_fecha_corte_key` | UNIQUE | `(fecha_corte)` | `(club_id, fecha_corte)` |
| `jugadores` | `jugadores_dni_division_id_key` | UNIQUE | `(dni, division_id)` | Sin cambio (division_id es de un club) |
| `mesa_jugadores` | `mesa_jugadores_mesa_id_jugador_id_key` | UNIQUE | `(mesa_id, jugador_id)` | Sin cambio |
| `mesas_de_partido` | `mesas_de_partido_evento_equipo_unique` | UNIQUE | `(evento_id, equipo_id)` | Sin cambio |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_notificacion_id_usuario_id_key` | UNIQUE | `(notificacion_id, usuario_id)` | Sin cambio |
| `pagos_socios` | `pagos_socios_mp_payment_id_key` | UNIQUE | `(mp_payment_id)` | Mantener global (id de pago de Mercado Pago es único en MP); revisar si cada club tiene su cuenta MP |
| `profiles` | `profiles_dni_unique` | UNIQUE INDEX | `(dni) WHERE (dni IS NOT NULL)` | Rompe si una persona está en 2 clubes o si 2 clubes cargan el mismo DNI: depende de §8 |
| `protocolo_pasos` | `protocolo_pasos_protocolo_id_orden_key` | UNIQUE | `(protocolo_id, orden)` | Sin cambio |
| `push_tokens` | `push_tokens_token_key` | UNIQUE | `(token)` | Mantener global (token de dispositivo) |
| `recordatorios_deuda_envios` | `recordatorios_deuda_envios_un_envio_por_mes` | UNIQUE INDEX | `(mes) WHERE (estado = ANY (ARRAY['enviando', 'enviado']))` | `(club_id, mes) WHERE estado IN (enviando, enviado)` |
| `resultados` | `resultados_evento_equipo_unique` | UNIQUE | `(evento_id, equipo_id)` | Sin cambio |
| `socio_servicios` | `socio_servicios_socio_id_servicio_id_key` | UNIQUE | `(socio_id, servicio_id)` | Sin cambio |
| `socios` | `socios_dni_key` | UNIQUE | `(dni)` | `(club_id, dni)` |
| `socios` | `socios_numero_socio_key` | UNIQUE | `(numero_socio)` | `(club_id, numero_socio)`; la secuencia global `socios_numero_seq` (default `lpad(nextval, 4)`) debe pasar a numeración por club |
| `socios` | `socios_profile_id_key` | UNIQUE | `(profile_id)` | `(club_id, profile_id)` si un profile puede ser socio en 2 clubes; si no, sin cambio |
| `solicitudes_baja` | `solicitudes_baja_una_pendiente_por_perfil` | UNIQUE INDEX | `(profile_id) WHERE (estado = 'pendiente')` | `(club_id, profile_id)` si profile es multi-club |
| `tenis_avisos_gestores` | `tenis_avisos_gestores_uq` | UNIQUE | `(reserva_id, profile_id, motivo)` | Sin cambio |
| `tenis_avisos_jugadores` | `tenis_avisos_jugadores_agregado_uq` | UNIQUE INDEX | `(reserva_id, socio_id) WHERE (motivo = 'agregado')` | Sin cambio |
| `tenis_avisos_jugadores` | `tenis_avisos_jugadores_cambio_pendiente_uq` | UNIQUE INDEX | `(reserva_id, socio_id) WHERE ((motivo = 'cambio') AND (enviado_at IS NULL) AND (descartado_at IS NULL))` | Sin cambio |
| `tenis_canchas` | `tenis_canchas_nombre_key` | UNIQUE | `(nombre)` | `(club_id, nombre)` |
| `tenis_cobros_ajustes` | `tenis_cobros_ajustes_cambio_abierto_uq` | UNIQUE INDEX | `(reserva_id, COALESCE(socio_id, invitado_id)) WHERE ((motivo = 'cambio_turno') AND (resuelto_at IS NULL))` | Sin cambio |
| `tenis_invitados` | `tenis_invitados_dni_key` | UNIQUE | `(dni)` | `(club_id, dni)` |
| `tenis_reserva_jugadores` | `tenis_jugadores_invitado_uq` | UNIQUE | `(reserva_id, invitado_id)` | Sin cambio |
| `tenis_reserva_jugadores` | `tenis_jugadores_socio_uq` | UNIQUE | `(reserva_id, socio_id)` | Sin cambio |
| `tenis_reserva_jugadores` | `tenis_jugadores_titular_uq` | UNIQUE INDEX | `(reserva_id) WHERE es_titular` | Sin cambio |
| `tenis_reservas` | `tenis_reservas_sin_solape` | EXCLUDE | `gist (cancha_id WITH =, rango WITH &&) WHERE ((estado = ANY (ARRAY['pendiente_confirmacion', 'pendiente_compro…` | Sin cambio (cancha_id es de un club) |
| `tenis_reservas` | `tenis_reservas_token_uq` | UNIQUE INDEX | `(confirmacion_token_hash) WHERE (confirmacion_token_hash IS NOT NULL)` | Mantener global (hash de token aleatorio) |
| `tenis_reservas_historial` | `tenis_reservas_historial_version_uq` | UNIQUE | `(reserva_id, version)` | Sin cambio |
| `terminos_aceptaciones` | `terminos_aceptaciones_profile_id_version_id_key` | UNIQUE | `(profile_id, version_id)` | Sin cambio |
| `terminos_versiones` | `terminos_versiones_una_activa` | UNIQUE INDEX | `(activo) WHERE activo` | `(club_id) WHERE activo` si los términos son por club |
| `terminos_versiones` | `terminos_versiones_version_key` | UNIQUE | `(version)` | `(club_id, version)` si los términos son por club |
| `tutores_menores` | `tutores_menores_tutor_profile_id_socio_id_key` | UNIQUE | `(tutor_profile_id, socio_id)` | Sin cambio |

Resumen: 10 pasan a incluir `club_id`, 6 dependen de una decisión (identidad o términos por club), 4 quedan globales a propósito, el resto no cambia porque sus columnas ya referencian filas de un único club.

CHECK con valores del club o del dominio (pasan a configuración o a tabla de catálogo si los deportes/roles varían por club): `divisiones_deporte_check` y `profiles_deporte_check` (`rugby`, `hockey`, `tenis`), `divisiones.categoria`, `divisiones.rama`, `divisiones.linea`, `profiles_rol_check` / `profiles_roles_check` (15 roles fijos), `mesa_jugadores.rol_en_mesa`, `protocolos_lesion.tipo`, `eventos_financieros.tipo`, `comprobantes_deuda.concepto` (NUVIX), `pagos_socios.forma_pago`, `beneficios.rubro`. `accesos.punto` no tiene CHECK, default `gimnasio`; el código escribe `tenis`, `buffet`, `pileta`.

## 2. Políticas RLS

Total 321: 291 en `public` y 30 en `storage.objects`. Todas PERMISSIVE (0 RESTRICTIVE). En `public`: SELECT 113, INSERT 60, UPDATE 54, DELETE 51, ALL 13.

Helpers SQL usados por políticas (nº de políticas): `get_rol()` 277, `tiene_acceso_division()` 44, `tiene_acceso_deporte()` 28, `get_socio_id()` 9, `tiene_rol_beneficios()` 8, `tutor_menores_ids()` 7, `cobranza_permitida_subcomision()` 4, `evento_financiero_visible_subcomision()` 4, `jugador_en_evento_financiero()` 2, `egreso_evento_editable_por_manager()` 2, `egreso_evento_editable_por_subcomision()` 2, `deportes_del_usuario()` 2, `evento_financiero_toca_mis_divisiones()` 2, `dependientes_menores_13_ids()` 2, `evento_financiero_es_global()` 1.

Políticas que leen `profiles` directo (sin helper): 2. Políticas `USING (true)` o equivalentes sin filtro: `importaciones_deuda.authenticated_select_importaciones`, `categorias_socio.categorias_socio_select_all`, `grtp_etapas.grtp_etapas_select_all`, `protocolo_alertas.protocolo_alertas_select_all`, `protocolo_pasos.protocolo_pasos_select_all`, `protocolos_lesion.protocolos_lesion_select_all`, `protocolos.protocolos_select_all`, `terminos_versiones.terminos_versiones_select_authenticated`, `servicios_opcionales.todos_leen_servicios_opcionales`.

Regla general de la acción multi-tenant: con `club_id` directo, cada política suma `club_id = get_club_id()` (en una política RESTRICTIVE por tabla o en cada política). Los helpers de rol (§3.2) además tienen que leer el rol del club activo.

### 2.1 `public`

| Tabla | Política | Cmd | TO | Resumen USING | Resumen WITH CHECK | Helpers | Acción multi-tenant |
|---|---|---|---|---|---|---|---|
| `accesos` | `admin_subcomision_select_accesos` | SELECT | authenticated | rol ∈ {admin,subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `asistencias` | `asistencias_insert_colaborador` | INSERT | authenticated |  | rol ∈ {colaborador}; uid propio; vía eventos | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `asistencias` | `asistencias_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador}; uid propio | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `asistencias` | `asistencias_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_select_colaborador` | SELECT | authenticated | rol ∈ {colaborador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `asistencias` | `asistencias_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `asistencias` | `asistencias_update_colaborador` | UPDATE | authenticated | rol ∈ {colaborador} | rol ∈ {colaborador}; uid propio; vía eventos | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `asistencias` | `asistencias_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `beneficios` | `beneficios_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `beneficios` | `beneficios_delete_rol_beneficios` | DELETE | authenticated | expresión de columnas propias |  | `tiene_rol_beneficios` | USING `club_id = get_club_id()` |
| `beneficios` | `beneficios_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `beneficios` | `beneficios_insert_rol_beneficios` | INSERT | authenticated |  | expresión de columnas propias | `tiene_rol_beneficios` | WITH CHECK `club_id = get_club_id()` |
| `beneficios` | `beneficios_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `beneficios` | `beneficios_select_rol_beneficios` | SELECT | authenticated | expresión de columnas propias |  | `tiene_rol_beneficios` | USING `club_id = get_club_id()` |
| `beneficios` | `beneficios_select_socio` | SELECT | authenticated | rol ∈ {socio,tutor}; activo/publicada |  | `get_rol` | USING `club_id = get_club_id()` |
| `beneficios` | `beneficios_update_admin` | UPDATE | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `beneficios` | `beneficios_update_rol_beneficios` | UPDATE | authenticated | expresión de columnas propias | expresión de columnas propias | `tiene_rol_beneficios` | USING y WITH CHECK `club_id = get_club_id()` |
| `categorias_socio` | `categorias_socio_delete_staff` | DELETE | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `categorias_socio` | `categorias_socio_insert_staff` | INSERT | authenticated |  | rol ∈ {admin,secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `categorias_socio` | `categorias_socio_select_all` | SELECT | authenticated | true (todos) |  |  | USING `club_id = get_club_id()` |
| `categorias_socio` | `categorias_socio_update_staff` | UPDATE | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `categorias_socio_historial` | `secretaria_admin_leen_categorias_historial` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `cobranza_permitida_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio; vía jugadores,eventos_financieros; activo/publicada | `get_rol`, `jugador_en_evento_financiero`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision}; uid propio | `cobranza_permitida_subcomision`, `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_select_division` | SELECT | authenticated | rol ∈ {coordinador,manager}; vía jugadores |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `cobranza_permitida_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_update_manager` | UPDATE | authenticated | rol ∈ {manager}; vía jugadores,eventos_financieros; activo/publicada | rol ∈ {manager}; vía jugadores,eventos_financieros; activo/publicada | `get_rol`, `jugador_en_evento_financiero`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `cobranzas` | `cobranzas_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision} |  | `cobranza_permitida_subcomision`, `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `comprobantes_deuda` | `comprobantes_deuda_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `comprobantes_deuda` | `secretaria_admin_all_comprobantes` | ALL | authenticated | rol ∈ {admin,secretaria} | rol ∈ {admin,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `comprobantes_deuda` | `socio_select_own_comprobantes` | SELECT | authenticated | uid propio; vía socios |  |  | USING `club_id = get_club_id()` |
| `cuotas` | `cuotas_insert_staff` | INSERT | authenticated |  | rol ∈ {admin,secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `cuotas` | `cuotas_select_own` | SELECT | authenticated | rol ∈ {socio} |  | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` |
| `cuotas` | `cuotas_select_staff` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `cuotas` | `cuotas_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `cuotas` | `cuotas_update_own_comprobante` | UPDATE | authenticated | expresión de columnas propias | expresión de columnas propias | `get_socio_id` | USING y WITH CHECK `club_id = get_club_id()` |
| `cuotas` | `cuotas_update_staff` | UPDATE | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `divisiones` | `divisiones_delete` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `divisiones` | `divisiones_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `divisiones` | `divisiones_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `divisiones` | `divisiones_select` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `divisiones` | `divisiones_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_delete_manager` | DELETE | authenticated | rol ∈ {manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_insert_manager` | INSERT | authenticated |  | rol ∈ {manager} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `documentos_fichaje` | `documentos_fichaje_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_all_admin` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_delete_manager` | DELETE | authenticated | rol ∈ {manager} |  | `egreso_evento_editable_por_manager`, `get_rol` | USING `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `egreso_evento_editable_por_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio | `egreso_evento_editable_por_manager`, `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision}; uid propio | `egreso_evento_editable_por_subcomision`, `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `egresos_evento` | `egresos_evento_select` | SELECT | authenticated | rol ∈ {subcomision,manager}; vía eventos_financieros |  | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `equipos` | `equipos_delete_entrenador` | DELETE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `equipos` | `equipos_delete_subcomision_admin` | DELETE | authenticated | rol ∈ {admin,subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `equipos` | `equipos_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `equipos` | `equipos_insert_subcomision_admin` | INSERT | authenticated |  | rol ∈ {admin,subcomision} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `equipos` | `equipos_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `equipos` | `equipos_select_subcomision_admin` | SELECT | authenticated | rol ∈ {admin,subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `equipos` | `equipos_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `equipos` | `equipos_update_subcomision_admin` | UPDATE | authenticated | rol ∈ {admin,subcomision} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_insert_colaborador` | INSERT | authenticated |  | rol ∈ {colaborador}; uid propio | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_insert_coordinador_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision,coordinador}; vía divisiones | `get_rol`, `tiene_acceso_deporte`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_select_colaborador` | SELECT | authenticated | rol ∈ {colaborador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_select_socio` | SELECT | authenticated | rol ∈ {socio} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos` | `eventos_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos` | `eventos_update_coordinador_subcomision` | UPDATE | authenticated | rol ∈ {subcomision,coordinador}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_insert_coordinador` | INSERT | authenticated |  | rol ∈ {coordinador} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio; vía divisiones | `deportes_del_usuario`, `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision}; vía divisiones | `get_rol`, `tiene_acceso_deporte` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager}; uid propio |  | `evento_financiero_es_global`, `evento_financiero_toca_mis_divisiones`, `get_rol` | USING `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_update_coordinador` | UPDATE | authenticated | rol ∈ {coordinador} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_update_manager` | UPDATE | authenticated | rol ∈ {manager}; uid propio | rol ∈ {manager}; uid propio | `evento_financiero_toca_mis_divisiones`, `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros` | `eventos_financieros_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision} | rol ∈ {subcomision}; vía divisiones | `evento_financiero_visible_subcomision`, `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros_divisiones` | `eventos_financieros_divisiones_all_admin` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros_divisiones` | `eventos_financieros_divisiones_insert_coordinador` | INSERT | authenticated |  | rol ∈ {coordinador}; vía eventos_financieros | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros_divisiones` | `eventos_financieros_divisiones_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio; vía eventos_financieros,divisiones; activo/publicada | `deportes_del_usuario`, `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros_divisiones` | `eventos_financieros_divisiones_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision}; vía eventos_financieros,divisiones | `get_rol`, `tiene_acceso_deporte` | WITH CHECK `club_id = get_club_id()` |
| `eventos_financieros_divisiones` | `eventos_financieros_divisiones_select` | SELECT | authenticated | vía eventos_financieros |  |  | USING `club_id = get_club_id()` |
| `fechas_debito_automatico` | `secretaria_admin_all_fechas_debito` | ALL | authenticated | rol ∈ {admin,secretaria} | rol ∈ {admin,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `fichajes` | `fichajes_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `fichajes` | `fichajes_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `fichajes` | `fichajes_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `fichajes` | `fichajes_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio; vía jugadores | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `fichajes` | `fichajes_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `fichajes` | `fichajes_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager}; vía jugadores |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `fichajes` | `fichajes_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `fichajes` | `fichajes_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `gimnasio_config` | `gimnasio_staff_select_config` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `gimnasio_faltas_eventos` | `gimnasio_staff_select_faltas_eventos` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `gimnasio_franjas` | `gimnasio_staff_select_franjas` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `gimnasio_franjas_excepciones` | `gimnasio_staff_select_excepciones` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `gimnasio_reservas` | `gimnasio_staff_select_reservas` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `gimnasio_turnos_fijos` | `gimnasio_staff_select_turnos_fijos` | SELECT | authenticated | rol ∈ {admin,subcomision,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `grtp_etapas` | `grtp_etapas_admin_all` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | política de plataforma (sin club) |
| `grtp_etapas` | `grtp_etapas_select_all` | SELECT | authenticated | true (todos) |  |  | política de plataforma (sin club) |
| `importaciones_deuda` | `authenticated_select_importaciones` | SELECT | authenticated | true (todos) |  |  | USING `club_id = get_club_id()` |
| `importaciones_deuda` | `secretaria_admin_all_importaciones` | ALL | authenticated | rol ∈ {admin,secretaria} | rol ∈ {admin,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `importaciones_servicios` | `secretaria_admin_insert_importaciones_servicios` | INSERT | authenticated |  | rol ∈ {admin,secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `importaciones_servicios` | `secretaria_admin_select_importaciones_servicios` | SELECT | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `importaciones_socios` | `secretaria_admin_all_importaciones_socios` | ALL | authenticated | rol ∈ {admin,secretaria} | rol ∈ {admin,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_delete_manager` | DELETE | authenticated | rol ∈ {manager}; uid propio; vía pedidos |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio; vía pedidos | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_select_own` | SELECT | authenticated | rol ∈ {manager}; uid propio; vía pedidos |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `items_pedido` | `items_pedido_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `jugadores` | `jugadores_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `jugadores` | `jugadores_insert_manager` | INSERT | authenticated |  | rol ∈ {manager} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `jugadores` | `jugadores_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_select_colaborador` | SELECT | authenticated | rol ∈ {colaborador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `jugadores` | `jugadores_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `jugadores` | `jugadores_update_manager` | UPDATE | authenticated | rol ∈ {manager} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `jugadores` | `jugadores_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` |
| `lesiones` | `lesiones_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `lesiones` | `lesiones_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `lesiones` | `lesiones_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `lesiones` | `lesiones_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador}; uid propio | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `lesiones` | `lesiones_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `lesiones` | `lesiones_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `lesiones` | `lesiones_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `lesiones` | `lesiones_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `lesiones` | `lesiones_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `lesiones` | `lesiones_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision}; vía divisiones |  | `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_delete_entrenador` | DELETE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador} | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager} |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `mesa_jugadores` | `mesa_jugadores_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador} |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador}; vía eventos | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager}; vía eventos |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `mesas_de_partido` | `mesas_de_partido_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador}; vía eventos |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `noticias` | `noticias_delete_buffet_own` | DELETE | authenticated | rol ∈ {buffet}; uid propio |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_delete_staff` | DELETE | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_insert_buffet` | INSERT | authenticated |  | rol ∈ {buffet}; uid propio | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `noticias` | `noticias_insert_secretaria` | INSERT | authenticated |  | rol ∈ {secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `noticias` | `noticias_insert_staff` | INSERT | authenticated |  | rol ∈ {admin,subcomision} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `noticias` | `noticias_select_buffet_own` | SELECT | authenticated | rol ∈ {buffet}; uid propio |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_select_cuerpo_tecnico` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager}; activo/publicada |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_select_socio` | SELECT | authenticated | rol ∈ {socio}; activo/publicada |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_select_staff` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_select_tutor` | SELECT | authenticated | rol ∈ {tutor}; activo/publicada |  | `get_rol` | USING `club_id = get_club_id()` |
| `noticias` | `noticias_update_buffet_own` | UPDATE | authenticated | rol ∈ {buffet}; uid propio | uid propio | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `noticias` | `noticias_update_staff` | UPDATE | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_select_destinatario` | SELECT | authenticated | uid propio; vía notificaciones_destinatarios |  |  | USING `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones` | `notificaciones_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_select_own` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `notificaciones_destinatarios` | `notificaciones_destinatarios_update_own` | UPDATE | authenticated | uid propio |  |  | USING y WITH CHECK `club_id = get_club_id()` |
| `pagos_socios` | `pagos_socios_insert_staff` | INSERT | authenticated |  | rol ∈ {admin,secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `pagos_socios` | `pagos_socios_select_own` | SELECT | authenticated | rol ∈ {socio} |  | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` |
| `pagos_socios` | `pagos_socios_select_staff` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `pagos_socios` | `pagos_socios_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `pagos_socios` | `pagos_socios_update_staff` | UPDATE | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `pedidos` | `pedidos_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `pedidos` | `pedidos_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `pedidos` | `pedidos_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `pedidos` | `pedidos_insert_manager` | INSERT | authenticated |  | rol ∈ {manager}; uid propio | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `pedidos` | `pedidos_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `pedidos` | `pedidos_select_own` | SELECT | authenticated | rol ∈ {manager}; uid propio |  | `get_rol` | USING `club_id = get_club_id()` |
| `pedidos` | `pedidos_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `pedidos` | `pedidos_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `pedidos` | `pedidos_update_own` | UPDATE | authenticated | rol ∈ {manager}; uid propio |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `profiles` | `profiles_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_own` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_secretaria` | SELECT | authenticated | rol ∈ {secretaria,porteria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_titular_de_menor13` | SELECT | authenticated | vía socios |  | `dependientes_menores_13_ids` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_select_tutor_de_menor` | SELECT | authenticated | rol ∈ {tutor}; vía socios |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `profiles` | `profiles_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `profiles` | `profiles_update_own` | UPDATE | authenticated | uid propio |  |  | USING y WITH CHECK `club_id = get_club_id()` |
| `profiles` | `profiles_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `protocolo_alertas` | `protocolo_alertas_admin_all` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | política de plataforma (sin club) |
| `protocolo_alertas` | `protocolo_alertas_select_all` | SELECT | authenticated | true (todos) |  |  | política de plataforma (sin club) |
| `protocolo_pasos` | `protocolo_pasos_admin_all` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | política de plataforma (sin club) |
| `protocolo_pasos` | `protocolo_pasos_select_all` | SELECT | authenticated | true (todos) |  |  | política de plataforma (sin club) |
| `protocolos` | `protocolos_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `protocolos` | `protocolos_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `protocolos` | `protocolos_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `protocolos` | `protocolos_insert_subcomision` | INSERT | authenticated |  | rol ∈ {subcomision} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `protocolos` | `protocolos_select_all` | SELECT | authenticated | true (todos) |  |  | USING `club_id = get_club_id()` |
| `protocolos` | `protocolos_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `protocolos` | `protocolos_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `protocolos_lesion` | `protocolos_lesion_admin_all` | ALL | authenticated | rol ∈ {admin} | rol ∈ {admin} | `get_rol` | política de plataforma (sin club) |
| `protocolos_lesion` | `protocolos_lesion_select_all` | SELECT | authenticated | true (todos) |  |  | política de plataforma (sin club) |
| `push_tokens` | `push_tokens_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_delete_own` | DELETE | authenticated | uid propio |  |  | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_insert_own` | INSERT | authenticated |  | uid propio |  | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_select_own` | SELECT | authenticated | uid propio |  |  | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | ya derivado vía FK (usuario propio); revisar con §8 |
| `push_tokens` | `push_tokens_update_own` | UPDATE | authenticated | uid propio | uid propio |  | ya derivado vía FK (usuario propio); revisar con §8 |
| `reconciliaciones_socios` | `secretaria_admin_leen_reconciliaciones` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `recordatorios_deuda_envios` | `secretaria_admin_subcomision_select_recordatorios_deuda_envios` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_delete_admin` | DELETE | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_delete_subcomision` | DELETE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_insert_admin` | INSERT | authenticated |  | rol ∈ {admin} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `resultados` | `resultados_insert_entrenador` | INSERT | authenticated |  | rol ∈ {entrenador}; uid propio; vía eventos | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` |
| `resultados` | `resultados_select_admin` | SELECT | authenticated | rol ∈ {admin} |  | `get_rol` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_select_division` | SELECT | authenticated | rol ∈ {coordinador,entrenador,manager}; vía eventos |  | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_select_socio` | SELECT | authenticated | rol ∈ {socio} |  | `get_rol` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_select_subcomision` | SELECT | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol` | USING `club_id = get_club_id()` |
| `resultados` | `resultados_update_admin` | UPDATE | authenticated | rol ∈ {admin} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `resultados` | `resultados_update_entrenador` | UPDATE | authenticated | rol ∈ {entrenador}; vía eventos |  | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` |
| `resultados` | `resultados_update_subcomision` | UPDATE | authenticated | rol ∈ {subcomision} |  | `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` |
| `servicios_opcionales` | `secretaria_modifica_servicios_opcionales` | ALL | authenticated | rol ∈ {admin,subcomision,secretaria} | rol ∈ {admin,subcomision,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `servicios_opcionales` | `todos_leen_servicios_opcionales` | SELECT | authenticated | true (todos) |  |  | USING `club_id = get_club_id()` |
| `socio_servicios` | `secretaria_gestiona_socio_servicios` | ALL | authenticated | rol ∈ {admin,subcomision,secretaria} | rol ∈ {admin,subcomision,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `socio_servicios` | `socio_lee_propios_servicios` | SELECT | authenticated | rol ∈ {socio} |  | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` |
| `socio_servicios` | `socio_servicios_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `socios` | `socios_delete_staff` | DELETE | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `socios` | `socios_insert_staff` | INSERT | authenticated |  | rol ∈ {admin,secretaria} | `get_rol` | WITH CHECK `club_id = get_club_id()` |
| `socios` | `socios_select_own` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `socios` | `socios_select_staff` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `socios` | `socios_select_titular_de_menor13` | SELECT | authenticated | expresión de columnas propias |  | `dependientes_menores_13_ids` | USING `club_id = get_club_id()` |
| `socios` | `socios_select_tutor` | SELECT | authenticated | rol ∈ {tutor} |  | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()` |
| `socios` | `socios_update_own_foto` | UPDATE | authenticated | uid propio |  |  | USING y WITH CHECK `club_id = get_club_id()` |
| `socios` | `socios_update_staff` | UPDATE | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `solicitudes_baja` | `secretaria_admin_select_solicitudes_baja` | SELECT | authenticated | rol ∈ {admin,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |
| `solicitudes_baja` | `secretaria_admin_update_solicitudes_baja` | UPDATE | authenticated | rol ∈ {admin,secretaria} | rol ∈ {admin,secretaria} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `solicitudes_baja` | `usuario_inserta_su_solicitud_baja` | INSERT | authenticated |  | uid propio; vía socios |  | WITH CHECK `club_id = get_club_id()` |
| `solicitudes_baja` | `usuario_lee_sus_solicitudes_baja` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `terminos_aceptaciones` | `terminos_aceptaciones_insert_own` | INSERT | authenticated |  | uid propio |  | WITH CHECK `club_id = get_club_id()` |
| `terminos_aceptaciones` | `terminos_aceptaciones_select_admin` | SELECT | authenticated | rol ∈ {admin,subcomision} |  | `get_rol` | USING `club_id = get_club_id()` |
| `terminos_aceptaciones` | `terminos_aceptaciones_select_own` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `terminos_versiones` | `terminos_versiones_select_authenticated` | SELECT | authenticated | true (todos) |  |  | USING `club_id = get_club_id()` |
| `terminos_versiones` | `terminos_versiones_write_admin` | ALL | authenticated | rol ∈ {admin,subcomision} | rol ∈ {admin,subcomision} | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` |
| `tutores_menores` | `tutores_menores_select_own` | SELECT | authenticated | uid propio |  |  | USING `club_id = get_club_id()` |
| `tutores_menores` | `tutores_menores_select_staff` | SELECT | authenticated | rol ∈ {admin,subcomision,secretaria} |  | `get_rol` | USING `club_id = get_club_id()` |

### 2.2 `storage.objects`

| Bucket | Política | Cmd | TO | Resumen | Helpers | Acción multi-tenant |
|---|---|---|---|---|---|---|
| `beneficios` | `beneficios_storage_delete_admin` | DELETE | authenticated | rol ∈ {admin} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_delete_rol_beneficios` | DELETE | authenticated | expresión de columnas propias | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_insert_admin` | INSERT | authenticated | rol ∈ {admin} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_insert_rol_beneficios` | INSERT | authenticated | expresión de columnas propias | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_select_admin` | SELECT | authenticated | rol ∈ {admin} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_select_rol_beneficios` | SELECT | authenticated | expresión de columnas propias | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_update_admin` | UPDATE | authenticated | rol ∈ {admin} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `beneficios` | `beneficios_storage_update_rol_beneficios` | UPDATE | authenticated | expresión de columnas propias | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `comprobantes` | `comprobantes_delete_staff` | DELETE | authenticated | rol ∈ {admin,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `comprobantes` | `comprobantes_insert_own` | INSERT | authenticated | rol ∈ {socio}; carpeta[1] | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `comprobantes` | `comprobantes_select_own` | SELECT | authenticated | rol ∈ {socio}; carpeta[1] | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `comprobantes` | `comprobantes_select_staff` | SELECT | authenticated | rol ∈ {admin,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `comprobantes` | `comprobantes_select_tutor` | SELECT | authenticated | rol ∈ {tutor}; carpeta[1] | `get_rol`, `tutor_menores_ids` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `comprobantes` | `comprobantes_update_own` | UPDATE | authenticated | rol ∈ {socio}; carpeta[1] | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `legales` | `legales_delete_admin` | DELETE | authenticated | rol ∈ {admin,subcomision} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `legales` | `legales_insert_admin` | INSERT | authenticated | rol ∈ {admin,subcomision} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `noticias-imagenes` | `noticias_imagenes_delete_buffet` | DELETE | authenticated | rol ∈ {buffet}; uid propio; carpeta[1] | `get_rol` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `noticias-imagenes` | `noticias_imagenes_delete_staff` | DELETE | authenticated | rol ∈ {admin,subcomision,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `noticias-imagenes` | `noticias_imagenes_insert_buffet` | INSERT | authenticated | rol ∈ {buffet}; uid propio; carpeta[1] | `get_rol` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `noticias-imagenes` | `noticias_imagenes_insert_staff` | INSERT | authenticated | rol ∈ {admin,subcomision,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `noticias-imagenes` | `noticias_imagenes_update_staff` | UPDATE | authenticated | rol ∈ {admin,subcomision,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `protocolos` | `protocolos_storage_delete` | DELETE | authenticated | rol ∈ {subcomision}; uid propio; vía profiles |  | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `protocolos` | `protocolos_storage_insert` | INSERT | authenticated | rol ∈ {subcomision}; uid propio; vía profiles |  | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `protocolos` | `protocolos_storage_select` | SELECT | authenticated | expresión de columnas propias |  | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `socios-fotos` | `socios_fotos_delete_staff` | DELETE | authenticated | rol ∈ {admin,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `socios-fotos` | `socios_fotos_insert_own` | INSERT | authenticated | carpeta[1] | `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `socios-fotos` | `socios_fotos_insert_staff` | INSERT | authenticated | rol ∈ {admin,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `socios-fotos` | `socios_fotos_select` | SELECT | authenticated | expresión de columnas propias |  | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |
| `socios-fotos` | `socios_fotos_update_own` | UPDATE | authenticated | carpeta[1] | `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` |
| `socios-fotos` | `socios_fotos_update_staff` | UPDATE | authenticated | rol ∈ {admin,secretaria} | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` |

### 2.3 Tablas con RLS y 0 políticas (20)

Acceso sólo por `service_role` (Edge Functions) o por funciones SECURITY DEFINER. La RLS no las protege entre clubes: el filtro por club tiene que estar en cada función o Edge Function que las toca.

`division_automatica_config`, `recordatorio_eventos_envios`, `recupero_intentos`, `socios_secrets`, `tenis_avisos_gestores`, `tenis_avisos_jugadores`, `tenis_bloques`, `tenis_canchas`, `tenis_cobros_ajustes`, `tenis_config`, `tenis_horarios`, `tenis_infracciones`, `tenis_invitados`, `tenis_invitados_intentos`, `tenis_novedades`, `tenis_reserva_jugadores`, `tenis_reservas`, `tenis_reservas_historial`, `tenis_suspensiones`, `tutor_verificaciones`.

Nota: `docs/SCRUB_REPORT.md` §8.5 dice "17 tablas `tenis_*`" (y el pedido de mapeo, 22 tablas). El baseline tiene 15 tablas `tenis_*` sin políticas y 20 en total; el conteo de este documento sale del baseline.

## 3. Funciones SQL

176 funciones en `public` (150 SECURITY DEFINER, 26 INVOKER; 26 son funciones de trigger). 104 son `tenis_*` y 14 `gimnasio_*`. Lectura/escritura detectada por regex sobre el cuerpo (FROM/JOIN/INSERT/UPDATE/DELETE), sin literales; es aproximada para SQL dinámico.

Criterio "¿filtrar por club?": **sí** = SECURITY DEFINER que toca tablas de negocio (salta la RLS, tiene que filtrar o validar el club a mano); **set** = INVOKER que inserta filas (la RLS filtra, pero tiene que poner `club_id`); **propagar** = trigger que inserta en otra tabla (copiar `club_id` de `NEW`); **no** = helper puro sin tablas o INVOKER de sólo lectura bajo RLS.

| Función | DEFINER | Trigger | Lee | Escribe | ¿Filtrar por club? | Valores del club hardcodeados |
|---|---|---|---|---|---|---|
| `_deporte_de_servicio` | sí |  | servicios_opcionales |  | sí | deportes 'rugby'/'hockey' |
| `_destino_division_por_servicio` | sí |  | divisiones, jugadores, socios |  | sí |  |
| `_division_automatica_activa` | sí |  | division_automatica_config |  | sí |  |
| `_mover_jugador_division` | sí |  |  | jugadores | sí |  |
| `agenda_socio` | sí |  | categorias_socio, divisiones, eventos, jugadores, servicios_opcionales, socio_servicios, socios |  | sí | 'Cliente Gimnasio' |
| `asignar_division_por_servicio` | sí |  | divisiones, profiles, socios | jugadores | sí | zona horaria America/Argentina/Buenos_Aires |
| `asignar_divisiones_pendientes` | sí |  | socio_servicios |  | sí | zona horaria America/Argentina/Buenos_Aires |
| `buscar_socios_por_nombre` | no |  | profiles, socios |  | no |  |
| `cobranza_permitida_subcomision` | sí |  | divisiones, eventos_financieros, jugadores |  | sí |  |
| `consumir_paso_totp` | sí |  |  | socios_secrets | sí |  |
| `crear_evento_financiero` | no |  |  | eventos_financieros, eventos_financieros_divisiones | set |  |
| `dependientes_menores_13_ids` | sí |  | socios |  | sí (helper de rol) |  |
| `deportes_del_usuario` | sí |  | divisiones, profiles |  | sí (helper de rol) |  |
| `egreso_evento_editable_por_manager` | sí |  | eventos_financieros |  | sí |  |
| `egreso_evento_editable_por_subcomision` | sí |  | eventos_financieros |  | sí |  |
| `es_canchero` | sí |  | profiles |  | sí (helper de rol) |  |
| `es_gestor_tenis` | sí |  | profiles |  | sí (helper de rol) | deporte/punto 'tenis' |
| `es_menor_de_13` | no |  |  |  | no | edad 13 años |
| `evento_financiero_es_global` | sí |  | eventos_financieros, eventos_financieros_divisiones |  | sí |  |
| `evento_financiero_toca_mis_divisiones` | sí |  | eventos_financieros_divisiones, profiles |  | sí |  |
| `evento_financiero_visible_subcomision` | sí |  | divisiones, eventos_financieros, eventos_financieros_divisiones, profiles |  | sí |  |
| `eventos_rearmar_recordatorio` | no | sí |  |  | no |  |
| `fichar_jugador` | no |  | socios | fichajes, jugadores | set |  |
| `get_deporte_subcomision` | sí |  | profiles |  | sí (helper de rol) |  |
| `get_rol` | sí |  | profiles |  | sí (helper de rol) |  |
| `get_socio_id` | sí |  | socios |  | sí (helper de rol) |  |
| `gimnasio_ahora` | no |  |  |  | no | UTC−3 fijo |
| `gimnasio_cancelar_por_cierre` | sí |  | gimnasio_franjas | gimnasio_reservas | sí |  |
| `gimnasio_cierre_afectadas` | sí |  | gimnasio_franjas, gimnasio_franjas_excepciones, gimnasio_reservas |  | sí |  |
| `gimnasio_config_faltas_desde` | no | sí |  |  | no |  |
| `gimnasio_disponibilidad` | sí |  | gimnasio_franjas, gimnasio_reservas |  | sí |  |
| `gimnasio_estado_franja` | sí |  | gimnasio_franjas, gimnasio_franjas_excepciones |  | sí |  |
| `gimnasio_fallo` | no |  |  |  | no |  |
| `gimnasio_importar_franjas` | sí |  | gimnasio_reservas, gimnasio_turnos_fijos | gimnasio_franjas | sí |  |
| `gimnasio_liberar_fijo` | sí |  |  | gimnasio_reservas, gimnasio_turnos_fijos | sí |  |
| `gimnasio_materializar_fijos` | sí |  | gimnasio_config, gimnasio_franjas, gimnasio_reservas, gimnasio_turnos_fijos |  | sí |  |
| `gimnasio_procesar_faltas` | sí |  | accesos, gimnasio_config, gimnasio_franjas, socios | gimnasio_faltas_eventos, gimnasio_reservas, gimnasio_turnos_fijos | sí | UTC−3 fijo; accesos.punto 'gimnasio' |
| `gimnasio_rachas` | sí |  | gimnasio_config, gimnasio_faltas_eventos, gimnasio_franjas, gimnasio_reservas |  | sí |  |
| `gimnasio_reservar` | sí |  | gimnasio_config, gimnasio_franjas, socios | gimnasio_reservas | sí |  |
| `gimnasio_turno_actual` | sí |  | gimnasio_config, gimnasio_franjas, gimnasio_reservas |  | sí |  |
| `guard_cuota_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guard_evento_financiero_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guard_profile_role_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guard_socio_nombre_padron_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guard_socio_sexo_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guard_socio_update` | sí | sí |  |  | sí (vía funciones que llama) |  |
| `guardar_mesa` | no |  | equipos, eventos | mesa_jugadores, mesas_de_partido | set |  |
| `impedir_borrar_profile_de_socio` | no | sí | socios |  | no |  |
| `importar_deuda_nuvix` | sí |  | categorias_socio, fechas_debito_automatico | comprobantes_deuda, importaciones_deuda, socios | sí | categorías 'Vitalicio'/'Becado …'; día de débito 20 (+3 días) |
| `jugador_en_evento_financiero` | sí |  | eventos_financieros_divisiones, jugadores |  | sí |  |
| `liberar_aviso_noticia` | sí |  |  | noticias | sí |  |
| `log_categoria_precio_anterior` | no | sí |  | categorias_socio_historial | propagar |  |
| `mover_jugador_division` | sí |  | divisiones, jugadores |  | sí |  |
| `noticias_proteger_notificada_at` | no | sí |  |  | no |  |
| `pase_de_temporada` | sí |  | divisiones, jugadores |  | sí |  |
| `reclamar_aviso_noticia` | sí |  |  | noticias | sí |  |
| `reclamar_recordatorios_eventos` | sí |  | divisiones, jugadores, profiles | eventos | sí | zona horaria America/Argentina/Buenos_Aires |
| `register_push_token` | sí |  |  | push_tokens | sí |  |
| `registrar_intento_recupero` | no |  |  | recupero_intentos | set |  |
| `resumen_cobranzas_eventos` | sí |  | cobranzas, divisiones, eventos_financieros, eventos_financieros_divisiones, jugadores, profiles |  | sí |  |
| `resumen_egresos_evento` | sí |  | cobranzas, egresos_evento, eventos_financieros |  | sí |  |
| `set_updated_at` | no | sí |  |  | no |  |
| `socio_habilitado_deporte` | sí |  | categorias_socio, servicios_opcionales, socio_servicios, socios |  | sí | categoría ILIKE 'becado%' |
| `sync_evento_financiero_division` | sí | sí |  | eventos_financieros_divisiones | propagar |  |
| `sync_profile_dni` | sí | sí |  | profiles | propagar |  |
| `tenis_ahora` | no |  |  |  | no |  |
| `tenis_audiencia_novedades` | sí |  | socios, tenis_reserva_jugadores, tenis_reservas |  | sí | deporte/punto 'tenis' |
| `tenis_aviso` | sí |  | socios, tenis_canchas, tenis_invitados, tenis_reservas |  | sí |  |
| `tenis_avisos_gestores_marcar` | sí |  |  | tenis_avisos_gestores | sí |  |
| `tenis_avisos_gestores_reclamar` | sí |  | tenis_canchas, tenis_reservas | tenis_avisos_gestores | sí |  |
| `tenis_avisos_gestores_tg_cancelada` | sí | sí | profiles, tenis_config | tenis_avisos_gestores | propagar |  |
| `tenis_avisos_jugadores_encolar` | sí |  | tenis_reserva_jugadores, tenis_reservas | tenis_avisos_jugadores | sí |  |
| `tenis_avisos_jugadores_marcar` | sí |  |  | tenis_avisos_jugadores | sí |  |
| `tenis_avisos_jugadores_reclamar` | sí |  | tenis_canchas, tenis_reserva_jugadores, tenis_reservas | tenis_avisos_jugadores | sí |  |
| `tenis_avisos_jugadores_tg_cambio` | sí | sí | tenis_reserva_jugadores | tenis_avisos_jugadores | propagar |  |
| `tenis_avisos_jugadores_tg_confirmada` | sí | sí |  |  | propagar (vía funciones que llama) |  |
| `tenis_avisos_jugadores_tg_delete` | sí | sí |  | tenis_avisos_jugadores | propagar |  |
| `tenis_avisos_jugadores_tg_insert` | sí | sí |  |  | propagar (vía funciones que llama) |  |
| `tenis_bloque_borrar` | sí |  |  | tenis_bloques | sí |  |
| `tenis_bloque_guardar` | sí |  | tenis_canchas | tenis_bloques | sí |  |
| `tenis_bloqueo_puntual` | sí |  | tenis_canchas | tenis_bloques, tenis_reservas | sí |  |
| `tenis_bloqueo_puntual_editar` | sí |  | tenis_canchas | tenis_bloques, tenis_reservas | sí |  |
| `tenis_bloques_dia` | sí |  | tenis_bloques, tenis_canchas |  | sí |  |
| `tenis_buscar_jugadores` | sí |  | categorias_socio, profiles, socios, tenis_config |  | sí | 'Cliente Gimnasio' |
| `tenis_cancelacion_tg` | no | sí |  |  | no |  |
| `tenis_canceladas_listar` | sí |  | tenis_reservas |  | sí |  |
| `tenis_cancelado_por_tipo` | sí |  | socios |  | sí |  |
| `tenis_cancelar` | sí |  | tenis_config | tenis_reservas | sí |  |
| `tenis_cancelar_varias` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_cargo_jugador` | sí |  | tenis_reserva_jugadores, tenis_reservas |  | sí | deporte/punto 'tenis' |
| `tenis_checkin` | sí |  | socios, tenis_invitados, tenis_reservas | accesos, tenis_reserva_jugadores | sí | deporte/punto 'tenis' |
| `tenis_cobro_ajuste_resolver` | sí |  |  | tenis_cobros_ajustes | sí |  |
| `tenis_cobro_ajuste_sincronizar` | sí |  | tenis_reserva_jugadores | tenis_cobros_ajustes | sí |  |
| `tenis_cobro_marcar` | sí |  |  | tenis_reserva_jugadores | sí |  |
| `tenis_cobros_ajustes_pendientes` | sí |  | socios, tenis_canchas, tenis_cobros_ajustes, tenis_invitados, tenis_reservas |  | sí |  |
| `tenis_cobros_ajustes_tg_jugador_quitado` | sí | sí | socios, tenis_invitados, tenis_reservas | tenis_cobros_ajustes | propagar |  |
| `tenis_comprobante_resolver` | sí |  |  | tenis_reserva_jugadores, tenis_reservas | sí |  |
| `tenis_comprobantes_pendientes` | sí |  | tenis_invitados, tenis_reservas |  | sí |  |
| `tenis_config_guardar` | sí |  |  | tenis_config | sí |  |
| `tenis_config_json` | sí |  | tenis_config |  | sí |  |
| `tenis_cotizar` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_crear_reserva` | sí |  | tenis_config | tenis_reserva_jugadores, tenis_reservas | sí |  |
| `tenis_dias_vista` | sí |  | tenis_config |  | sí |  |
| `tenis_disponibilidad` | sí |  | tenis_canchas, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_disponibilidad_semana` | sí |  | tenis_canchas, tenis_config, tenis_reservas |  | sí |  |
| `tenis_editar_reserva` | sí |  | tenis_config | tenis_reserva_jugadores, tenis_reservas | sí |  |
| `tenis_en_grilla` | no |  |  |  | no |  |
| `tenis_error` | no |  |  |  | no |  |
| `tenis_es_socio_activo` | sí |  | categorias_socio, socios |  | sí | 'Cliente Gimnasio' |
| `tenis_extension` | sí |  |  | tenis_reserva_jugadores, tenis_reservas | sí |  |
| `tenis_grilla` | sí |  | tenis_bloques, tenis_canchas, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_historial_registrar` | sí |  | tenis_reservas | tenis_reservas_historial | sí |  |
| `tenis_historial_snapshot` | sí |  | tenis_canchas, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_historial_tg_jugador` | sí | sí |  |  | propagar (vía funciones que llama) |  |
| `tenis_historial_tg_reserva` | sí | sí |  |  | propagar (vía funciones que llama) |  |
| `tenis_horario_dia` | sí |  | tenis_config, tenis_horarios |  | sí |  |
| `tenis_horario_json` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_horarios_guardar` | sí |  |  | tenis_horarios | sí | fecha ancla '2026-11-22' |
| `tenis_horarios_json` | sí |  | tenis_config, tenis_horarios |  | sí |  |
| `tenis_hoy` | no |  |  |  | no |  |
| `tenis_infraccion_crear` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_infraccion_perdonar` | sí |  |  | tenis_infracciones | sí |  |
| `tenis_infracciones_listar` | sí |  | tenis_infracciones, tenis_reservas, tenis_suspensiones |  | sí |  |
| `tenis_invitado_comprobante` | sí |  |  | tenis_reservas | sí |  |
| `tenis_invitado_confirmar` | sí |  | tenis_config | tenis_reservas | sí |  |
| `tenis_invitado_reservar` | sí |  | tenis_config |  | sí |  |
| `tenis_jugador_turno_seguido` | sí |  | tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_jugadores_corregir` | sí |  | tenis_reservas | tenis_reserva_jugadores | sí |  |
| `tenis_jugadores_sincronizar` | sí |  |  | tenis_reserva_jugadores | sí |  |
| `tenis_jugadores_tg_monto_cobrado` | no | sí |  |  | no |  |
| `tenis_local` | no |  |  |  | no | zona horaria America/Argentina/Buenos_Aires |
| `tenis_lock` | no |  |  |  | no |  |
| `tenis_mis_reservas` | sí |  | tenis_config, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_nombre_perfil` | sí |  | profiles, socios |  | sí |  |
| `tenis_nombre_persona` | sí |  | tenis_invitados |  | sí | texto 'Socio a designar' |
| `tenis_nombre_socio` | sí |  | profiles, socios |  | sí |  |
| `tenis_norm_comentario` | no |  |  |  | no |  |
| `tenis_norm_dni` | no |  |  |  | no |  |
| `tenis_novedad_borrar` | sí |  |  | tenis_novedades | sí |  |
| `tenis_novedad_guardar` | sí |  |  | tenis_novedades | sí |  |
| `tenis_novedad_marcar_enviada` | sí |  |  | tenis_novedades | sí |  |
| `tenis_novedad_reclamar` | sí |  |  | tenis_novedades | sí |  |
| `tenis_novedades_listar` | sí |  | tenis_novedades |  | sí |  |
| `tenis_perfil_gestor` | sí |  | profiles |  | sí (helper de rol) | deporte/punto 'tenis' |
| `tenis_perfil_staff` | sí |  | profiles |  | sí (helper de rol) |  |
| `tenis_precio` | sí |  | tenis_config |  | sí |  |
| `tenis_procesar` | sí |  |  | tenis_invitados_intentos, tenis_reserva_jugadores, tenis_reservas | sí |  |
| `tenis_registrar_infraccion` | sí |  |  | tenis_infracciones | sí |  |
| `tenis_reporte` | sí |  | socios, tenis_canchas, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_reporte_modulos` | sí |  | tenis_canchas, tenis_config, tenis_reservas |  | sí |  |
| `tenis_reserva_coincide` | sí |  | socios, tenis_invitados, tenis_reserva_jugadores |  | sí |  |
| `tenis_reserva_historial` | sí |  | tenis_reservas, tenis_reservas_historial |  | sí |  |
| `tenis_reserva_item_staff` | sí |  | tenis_reservas |  | sí |  |
| `tenis_reserva_resumen` | sí |  | socios, tenis_canchas, tenis_invitados, tenis_reserva_jugadores, tenis_reservas |  | sí |  |
| `tenis_reservable` | sí |  | tenis_config |  | sí |  |
| `tenis_reservar` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_reservar_staff` | sí |  |  |  | sí (vía funciones que llama) |  |
| `tenis_reservas_listar` | sí |  | tenis_reservas |  | sí |  |
| `tenis_resolver_jugador` | sí |  | tenis_reserva_jugadores | tenis_invitados | sí |  |
| `tenis_resolver_persona` | sí |  | socios | tenis_invitados | sí |  |
| `tenis_socio_activo_por_dni` | sí |  | socios |  | sí |  |
| `tenis_suspender` | sí |  | socios, tenis_invitados | tenis_suspensiones | sí |  |
| `tenis_suspendido` | sí |  | tenis_suspensiones |  | sí |  |
| `tenis_suspension_levantar` | sí |  |  | tenis_suspensiones | sí |  |
| `tenis_tipo_reserva` | no |  |  |  | no |  |
| `tenis_ts` | no |  |  |  | no | zona horaria America/Argentina/Buenos_Aires |
| `tenis_validar_hueco` | sí |  | tenis_config, tenis_reservas |  | sí |  |
| `tenis_validar_persona` | sí |  | socios, tenis_config |  | sí |  |
| `tenis_validar_turno` | sí |  | tenis_canchas, tenis_config |  | sí |  |
| `tiene_acceso_deporte` | sí |  |  |  | sí (vía funciones que llama) (helper de rol) |  |
| `tiene_acceso_division` | sí |  | profiles |  | sí (helper de rol) |  |
| `tiene_rol_beneficios` | sí |  | profiles |  | sí (helper de rol) |  |
| `trg_socio_servicios_asignar_division` | sí | sí |  |  | propagar (vía funciones que llama) |  |
| `trg_socios_asignar_division` | sí | sí | socio_servicios |  | propagar |  |
| `tutor_menores_ids` | sí |  | tutores_menores |  | sí (helper de rol) |  |
| `tutor_verificacion_consumir_intento` | sí |  |  | tutor_verificaciones | sí |  |

SECURITY DEFINER que leen o escriben tablas en su propio cuerpo: 132. Otras 18 sólo lo hacen a través de funciones que llaman (incluye los guards, que dependen de `get_rol()`). Restantes sin acceso a tablas: 0. Todas las que tocan tablas tienen que filtrar por club o validar que los ids recibidos son del club del llamador.

### 3.1 Valores del club hardcodeados en SQL

| Valor | Dónde | Destino propuesto |
|---|---|---|
| Categorías exentas `IN ('Vitalicio','Becado Rugby','Becado Hockey','Becado Tenis')` → semáforo `exento` | `importar_deuda_nuvix` | flag `exenta` en `categorias_socio` (por club) |
| `cs.nombre ILIKE 'becado%'` cuenta como servicio del deporte | `socio_habilitado_deporte` (usada por `agenda_socio`, `reclamar_recordatorios_eventos`, tenis) | flag/columna `beca_deporte` en `categorias_socio` |
| Servicio del deporte por nombre: `so.nombre ILIKE '%<p_deporte>%'` | `socio_habilitado_deporte` | columna `deporte` en `servicios_opcionales` |
| `'Cliente Gimnasio'` (categoría) | `agenda_socio`, `tenis_buscar_jugadores`, `tenis_es_socio_activo` | flag `es_cliente_gimnasio` / tipo de categoría |
| Servicios `'rugby'`/`'hockey'` por nombre exacto | `_deporte_de_servicio` | columna `deporte` en `servicios_opcionales` |
| Deportes `rugby`, `hockey`, `tenis` | CHECK de `divisiones.deporte` y `profiles.deporte`; default `divisiones.deporte = 'rugby'` | `clubs.config` (deportes habilitados) o tabla `deportes` |
| `'tenis'` como deporte del gestor y como `accesos.punto` | `es_gestor_tenis`, `tenis_perfil_gestor`, `tenis_checkin`, `tenis_audiencia_novedades`, `tenis_cargo_jugador` | sin cambio si tenis es módulo de plataforma; el gestor por club sale de `club_modulos` |
| Zona horaria `America/Argentina/Buenos_Aires` | `_destino_division_por_servicio`, `asignar_division_por_servicio`, `asignar_divisiones_pendientes`, `pase_de_temporada`, `reclamar_recordatorios_eventos`, `tenis_local`, `tenis_ts` | `clubs.zona_horaria` |
| UTC−3 fijo (`now() at time zone 'utc' - interval '3 hours'`) | `gimnasio_ahora`, `gimnasio_procesar_faltas` | `clubs.zona_horaria` |
| Edad 13 años (`INTERVAL '13 years'`) para dependientes/tutor | `es_menor_de_13` (usada por `dependientes_menores_13_ids`) | `clubs.config.edad_tutor` |
| Día de débito de respaldo 20 y margen de 3 días | `importar_deuda_nuvix` (`c_dia_debito_respaldo`, `c_margen_debito_dias`) | `clubs.config` (cobranzas) |
| Día 22 del aviso de deuda | Edge Function (`_shared/recordatorio-deuda.ts` `DIA_AVISO_DEUDA`) y cron `0 13 22 * *` | `clubs.config` |
| `accesos.punto = 'gimnasio'` | `gimnasio_procesar_faltas`; default de `accesos.punto` | sin cambio (valor de dominio) |
| Lista de roles que gestiona subcomisión `['coordinador','entrenador','colaborador','manager','subcomision']` | `guard_profile_role_update` | global (modelo de roles de plataforma) |
| Fecha ancla `'2026-11-22'` (lunes) para iterar días | `tenis_horarios_guardar` | sin cambio (constante técnica) |
| Texto `'Socio a designar'` | `tenis_nombre_persona` | global (texto de producto) |

### 3.2 Helpers de rol a volver club-aware

| Helper | Qué lee hoy | Cambio para multi-club |
|---|---|---|
| `get_rol()` | `profiles.rol` de `auth.uid()` (usado en 277 políticas) | rol en el club activo (membresía), no global |
| `get_socio_id()` | `socios.id` por `profile_id = auth.uid()` | filtrar `club_id = get_club_id()` (con `socios_profile_id_key` por club, un profile podría tener 2 socios) |
| `get_deporte_subcomision()` | `profiles.deporte` | deporte por membresía |
| `tiene_acceso_deporte(text)` | `get_deporte_subcomision()` | idem |
| `tiene_acceso_division(uuid)` | `profiles.divisiones[]` y `divisiones` | validar además que la división sea del club activo |
| `deportes_del_usuario()` | `profiles.divisiones` → `divisiones.deporte` | idem |
| `tiene_rol_beneficios()` | `profiles.roles[]` contiene `beneficios` | rol por club |
| `es_gestor_tenis()` / `tenis_perfil_gestor()` | `profiles.roles` con `admin` o `subcomision` + `deporte = tenis` | rol por club |
| `es_canchero()` / `tenis_perfil_staff()` | `profiles.roles` con `canchero` o gestor | rol por club |
| `tutor_menores_ids()` | `tutores_menores` por `tutor_profile_id` | filtrar por club del menor |
| `dependientes_menores_13_ids()` | `socios.cabecera_id = get_socio_id()` | hereda de `get_socio_id()` |
| (nuevo) `get_club_id()` | — | club activo del usuario, leído de `profiles` (o de la membresía activa) |

### 3.3 Triggers

51 triggers, todos sobre `public` (ninguno sobre `auth.users`). 26 son `set_updated_at`.

| Trigger | Tabla | Momento | Función | Clase | Exime `auth.uid() IS NULL` | Multi-tenant |
|---|---|---|---|---|---|---|
| `asistencias_updated_at` | `asistencias` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `beneficios_updated_at` | `beneficios` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `categorias_socio_log_precio` | `categorias_socio` | BEFORE UPDATE | `log_categoria_precio_anterior` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `categorias_socio_updated_at` | `categorias_socio` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `cobranzas_updated_at` | `cobranzas` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `cuotas_updated_at` | `cuotas` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `guard_cuotas_update` | `cuotas` | BEFORE UPDATE | `guard_cuota_update` | anti-escalada | sí (`IF auth.uid() IS NULL THEN RETURN NEW`) | agregar: bloquear cambio de `club_id` |
| `eventos_rearmar_recordatorio` | `eventos` | BEFORE UPDATE | `eventos_rearmar_recordatorio` | lógica |  |  |
| `eventos_updated_at` | `eventos` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `eventos_financieros_updated_at` | `eventos_financieros` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `guard_eventos_financieros_update` | `eventos_financieros` | BEFORE UPDATE | `guard_evento_financiero_update` | anti-escalada | sí (`IF auth.uid() IS NULL`) | agregar: bloquear cambio de `club_id` |
| `sync_eventos_financieros_division` | `eventos_financieros` | AFTER INSERT | `sync_evento_financiero_division` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `gimnasio_config_faltas_desde` | `gimnasio_config` | BEFORE INSERT OR UPDATE | `gimnasio_config_faltas_desde` | lógica |  |  |
| `gimnasio_config_updated_at` | `gimnasio_config` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `gimnasio_franjas_updated_at` | `gimnasio_franjas` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `gimnasio_franjas_excepciones_updated_at` | `gimnasio_franjas_excepciones` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `gimnasio_reservas_updated_at` | `gimnasio_reservas` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `gimnasio_turnos_fijos_updated_at` | `gimnasio_turnos_fijos` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `jugadores_updated_at` | `jugadores` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `lesiones_updated_at` | `lesiones` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `mesas_de_partido_updated_at` | `mesas_de_partido` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `noticias_proteger_notificada_at` | `noticias` | BEFORE INSERT OR UPDATE | `noticias_proteger_notificada_at` | protección | sí por rol (`current_user IN (authenticated, anon)`) |  |
| `noticias_updated_at` | `noticias` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `pagos_socios_updated_at` | `pagos_socios` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `pedidos_updated_at` | `pedidos` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `guard_profiles_role_update` | `profiles` | BEFORE UPDATE | `guard_profile_role_update` | anti-escalada | sí (`IF auth.uid() IS NULL`) | agregar: bloquear cambio de `club_id` |
| `impedir_borrar_profile_de_socio` | `profiles` | BEFORE DELETE | `impedir_borrar_profile_de_socio` | protección | no (aplica también a service_role) | revisar con §8 (profile multi-club) |
| `profiles_updated_at` | `profiles` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `protocolos_updated_at` | `protocolos` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `push_tokens_updated_at` | `push_tokens` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `resultados_updated_at` | `resultados` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `trg_socio_servicios_asignar_division` | `socio_servicios` | AFTER INSERT | `trg_socio_servicios_asignar_division` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `guard_socios_nombre_padron_update` | `socios` | BEFORE UPDATE OF nombre_padron | `guard_socio_nombre_padron_update` | anti-escalada | sí (sólo actúa con `auth.uid() IS NOT NULL`) | agregar: bloquear cambio de `club_id` |
| `guard_socios_sexo_update` | `socios` | BEFORE UPDATE OF sexo | `guard_socio_sexo_update` | anti-escalada | sí (sólo actúa con `auth.uid() IS NOT NULL`) | agregar: bloquear cambio de `club_id` |
| `guard_socios_update` | `socios` | BEFORE UPDATE | `guard_socio_update` | anti-escalada | sí (`IF auth.uid() IS NULL`) | agregar: bloquear cambio de `club_id` |
| `socios_updated_at` | `socios` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `trg_socios_asignar_division` | `socios` | AFTER UPDATE OF sexo, fecha_nacimiento | `trg_socios_asignar_division` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `trg_sync_profile_dni` | `socios` | AFTER INSERT OR UPDATE OF dni | `sync_profile_dni` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_config_updated_at` | `tenis_config` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `tenis_horarios_updated_at` | `tenis_horarios` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `tenis_invitados_updated_at` | `tenis_invitados` | BEFORE UPDATE | `set_updated_at` | updated_at |  |  |
| `tenis_avisos_jugadores_delete` | `tenis_reserva_jugadores` | AFTER DELETE | `tenis_avisos_jugadores_tg_delete` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_avisos_jugadores_insert` | `tenis_reserva_jugadores` | AFTER INSERT | `tenis_avisos_jugadores_tg_insert` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_cobros_ajustes_jugador_quitado` | `tenis_reserva_jugadores` | AFTER DELETE | `tenis_cobros_ajustes_tg_jugador_quitado` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_historial_jugadores` | `tenis_reserva_jugadores` | AFTER INSERT OR DELETE OR UPDATE | `tenis_historial_tg_jugador` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_jugadores_monto_cobrado` | `tenis_reserva_jugadores` | BEFORE INSERT OR UPDATE | `tenis_jugadores_tg_monto_cobrado` | lógica |  |  |
| `tenis_avisos_gestores_cancelada` | `tenis_reservas` | AFTER UPDATE OF estado | `tenis_avisos_gestores_tg_cancelada` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_avisos_jugadores_cambio` | `tenis_reservas` | AFTER UPDATE OF inicio, cancha_id, modalidad | `tenis_avisos_jugadores_tg_cambio` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_avisos_jugadores_confirmada` | `tenis_reservas` | AFTER UPDATE OF estado | `tenis_avisos_jugadores_tg_confirmada` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_historial_reserva` | `tenis_reservas` | AFTER INSERT OR UPDATE | `tenis_historial_tg_reserva` | propaga a otra tabla |  | copiar `club_id` de NEW a las filas que inserta |
| `tenis_reservas_cancelacion` | `tenis_reservas` | BEFORE UPDATE OF estado | `tenis_cancelacion_tg` | lógica |  |  |

Hoy ningún trigger impide cambiar el club de una fila (no existe la columna). Propuesta: un trigger genérico `BEFORE UPDATE OF club_id` en todas las tablas con `club_id` que rechace el cambio salvo para `service_role`, más el chequeo explícito en los guards de `profiles`, `socios`, `cuotas` y `eventos_financieros`. Los guards eximen a `auth.uid() IS NULL` (service_role y cron), así que las Edge Functions con service_role pasan sin control: el filtro por club en ellas es manual (§4).


## 4. Edge Functions

Las 21 carpetas de `supabase/functions/` (sin `_shared`) importan `_shared/supabase-admin.ts`, que crea un cliente con `SUPABASE_SERVICE_ROLE_KEY`: **todas usan `service_role`** y saltan la RLS. `login-dni` y `tenis-gestion` además crean un cliente anon (`SUPABASE_ANON_KEY`) para `signInWithPassword` o para llamar RPCs con el JWT del usuario. El filtro por club en ellas es manual.

Columnas: **Auth** = cómo se identifica el llamador hoy (JWT = `auth.getUser()` con el token del pedido; cron = header `x-cron-secret`; público = sin sesión). **Club** = de dónde saldría el club.

| Función | Auth | Lee (tablas) | Escribe (tablas) | RPC / Auth admin | Club | Riesgo si no filtra | CLUB_CONFIG |
|---|---|---|---|---|---|---|---|
| `actualizar-mi-mail` | JWT | — | — | `auth.admin.updateUserById` | JWT → `profiles.club_id` | bajo: sólo toca el usuario propio | `syntheticEmailDomain` |
| `admin-socios` | JWT (secretaría/admin) | `profiles`, `socios` | `socios` | `auth.admin.updateUserById` | JWT → profile; validar `socios.club_id` del id recibido | alto: editar/validar foto de un socio de otro club por id | — |
| `admin-usuarios` | JWT (subcomisión/admin) | `profiles`, `socios` | `profiles` | `auth.admin.createUser/deleteUser/getUserById/updateUserById` | JWT → profile; validar club del usuario destino | crítico: crear, cambiar roles o borrar cuentas de otro club | `appNombre`, `nombre`, `deportes` |
| `aviso-inactividad-gimnasio` | cron | `accesos`, `socio_servicios` (`servicios_opcionales.nombre ILIKE '%gimnasio%'`), `socios`, `push_tokens` | `socios` | — | iterar clubes con el módulo gimnasio | medio: mezcla de socios entre clubes en un mismo envío | — (hardcode: 20 días, `'Cliente Gimnasio'`, `'gimnasio becado'`) |
| `gimnasio-turnos` | JWT (socio) | `gimnasio_*`, `profiles`, `socio_servicios`, `socios` | `gimnasio_reservas`, `gimnasio_turnos_fijos` | `gimnasio_disponibilidad`, `gimnasio_reservar`, `gimnasio_liberar_fijo`, `gimnasio_materializar_fijos` | JWT → profile → socio | alto: reservar en franjas de otro club; config singleton compartida | — (UTC−3 fijo) |
| `gimnasio-turnos-admin` | JWT (staff gimnasio) | `gimnasio_config`, `gimnasio_franjas`, `gimnasio_franjas_excepciones`, `gimnasio_reservas`, `gimnasio_turnos_fijos`, `profiles`, `push_tokens`, `socios` | `gimnasio_config`, `gimnasio_franjas`, `gimnasio_franjas_excepciones`, `gimnasio_reservas` | `gimnasio_importar_franjas`, `gimnasio_cierre_afectadas`, `gimnasio_cancelar_por_cierre`, `gimnasio_disponibilidad` | JWT → profile | alto: editar franjas/config de otro club | — (UTC−3 fijo) |
| `gimnasio-turnos-fijos` | cron | `push_tokens` | — (vía RPC) | `gimnasio_materializar_fijos`, `gimnasio_procesar_faltas` | iterar clubes (o pasar `club_id` a las RPC) | medio: procesa todos los clubes con una sola config | — |
| `importar-deuda` | JWT (secretaría) | `importaciones_deuda`, `profiles` | — (vía RPC) | `importar_deuda_nuvix` (DEFINER, escribe `socios`, `comprobantes_deuda`, `importaciones_deuda`) | JWT → profile; pasar `club_id` a la RPC | crítico: el matcheo por `cod_cliente`/`numero_socio` pisaría socios de otro club | — |
| `importar-servicios` | JWT (secretaría) | `importaciones_servicios`, `profiles`, `servicios_opcionales`, `socio_servicios`, `socios` | `importaciones_servicios`, `socio_servicios` | — | JWT → profile | crítico: matchea por `socios.numero_socio` (no único entre clubes) | — |
| `importar-socios` | JWT (secretaría) | `categorias_socio`, `importaciones_socios`, `jugadores`, `profiles`, `socios`, `socios_secrets` | `importaciones_socios`, `jugadores`, `profiles`, `socios`, `socios_secrets` | `auth.admin.createUser/deleteUser/getUserById/updateUserById` | JWT → profile | crítico: matchea por `dni` y crea usuarios con mail sintético `socio-{numero}@<dominio>` (colisión entre clubes) | `nombre`, `syntheticEmailDomain` |
| `login-dni` | público (sin JWT) | `profiles` (`.eq('dni')`) | — | `registrar_intento_recupero`, `auth.admin.getUserById`, `signInWithPassword` (anon) | no hay contexto: tendría que venir del pedido (slug/subdominio/build) o la identidad es global | alto: un DNI en 2 clubes es ambiguo (`maybeSingle` falla) | (indirecto: `syntheticEmailDomain`, `siteUrl` vía `_shared/recupero-password.ts`) |
| `notifications` | JWT | `jugadores`, `notificaciones`, `notificaciones_destinatarios`, `profiles`, `push_tokens`, `socios`, `tutores_menores` | `notificaciones`, `notificaciones_destinatarios` | `reclamar_aviso_noticia`, `liberar_aviso_noticia` | JWT → profile | alto: push de noticias a destinatarios de otro club | — (secret `FEATURE_LESIONES`) |
| `recordatorio-debito` | cron | `fechas_debito_automatico`, `push_tokens`, `socios`, `tutores_menores` | `fechas_debito_automatico` | `auth.admin.getUserById` | iterar clubes | medio: calendario de débito global | `nombre`, `syntheticEmailDomain` |
| `recordatorio-deuda` | cron | `importaciones_deuda`, `profiles`, `socios` (`.in('numero_socio')`), `push_tokens`, `tutores_menores` | `socios` | — | iterar clubes | alto: lookup por `numero_socio` mezcla socios de clubes distintos | — (hardcode: día 22, `America/Argentina/Buenos_Aires`) |
| `recordatorio-eventos` | cron | `push_tokens`, `socios`, `tutores_menores` | `recordatorio_eventos_envios` | `reclamar_recordatorios_eventos` (DEFINER, escribe `eventos`) | iterar clubes o RPC global que devuelva `club_id` | bajo/medio: el agrupamiento por sesión podría juntar divisiones de clubes distintos | — |
| `registro-tutor` | público (sin JWT) | `profiles`, `socios` (`.eq('dni')`), `tutor_verificaciones`, `tutores_menores` | `profiles`, `tutor_verificaciones`, `tutores_menores` | `tutor_verificacion_consumir_intento`, `auth.admin.createUser/deleteUser/getUserById/updateUserById` | del pedido (slug del club) o del socio menor encontrado | alto: DNI del menor ambiguo entre clubes; profile de tutor global | `nombre` |
| `socios-pagos` | JWT + webhook MP sin JWT | `cuotas`, `pagos_socios`, `profiles`, `push_tokens`, `socio_servicios`, `socios` | `cuotas`, `pagos_socios` | — | JWT → profile; webhook → `external_reference`/metadata del pago | alto: un token MP único (`MERCADOPAGO_ACCESS_TOKEN`) para todos los clubes | `appScheme` |
| `socios-qr` | JWT (lector/socio) | `accesos`, `profiles`, `socio_servicios`, `socios` (`.eq('numero_socio')`, `.eq('dni')`), `socios_secrets` | `accesos` | `consumir_paso_totp`, `gimnasio_turno_actual`; Storage `socios-fotos` (signed URL) | JWT del lector → profile; el QR tiene que llevar el club | crítico: un escáner validaría carnets de otro club; `numero_socio`/`dni` ambiguos | — (servicio por rol `'%gimnasio%'`, `'%pileta%'`, `'Cliente Gimnasio'`) |
| `tenis-cron` | cron | (vía `_shared/tenisNotificar.ts`: `tenis_config`, `tenis_horarios`, `tenis_canchas`, `tenis_reservas`, `tenis_reserva_jugadores`, `tenis_invitados`, `socios`, `push_tokens`) | — (vía RPC) | `tenis_procesar`, `tenis_avisos_*_reclamar/marcar` | iterar clubes con el módulo tenis | medio: `tenis_procesar` y los outbox son globales | `nombreCorto`, `siteUrl` |
| `tenis-gestion` | JWT (gestor/canchero) + cliente anon | `profiles`, `tenis_reservas` | — (vía RPC) | `tenis_comprobante_resolver`, `tenis_cancelar_varias`, `tenis_audiencia_novedades`, `tenis_novedad_reclamar`, `tenis_novedad_marcar_enviada`; Storage `tenis-comprobantes` | JWT → profile | alto: audiencia de novedades y comprobantes de otro club | `nombreCorto`, `siteUrl` |
| `tenis-invitados` | público (web) | `tenis_bloques`, `tenis_canchas`, `tenis_invitados_intentos`, `tenis_reservas` | `tenis_invitados_intentos` | `tenis_invitado_reservar`, `tenis_invitado_confirmar`, `tenis_invitado_comprobante`; Storage `tenis-comprobantes` (signed upload) | del pedido (slug en la URL pública) o del token → `tenis_reservas.club_id` | alto: grilla y reservas de canchas sin club | `nombreCorto`, `siteUrl`, `pagos.aliasTenis` (vía `tenisReglas`) |

`_shared` con acceso a base:

| Helper | Tablas | Nota multi-tenant |
|---|---|---|
| `supabase-admin.ts` | — | crea el cliente `service_role` que usan todas |
| `recordatorio-deuda.ts` | `socios` (`.in('numero_socio')`, update), `push_tokens` | lookup por `numero_socio`: necesita `club_id` |
| `tenisNotificar.ts` | `tenis_config` (`maybeSingle`), `tenis_horarios`, `tenis_canchas`, `tenis_reservas`, `tenis_reserva_jugadores`, `tenis_invitados`, `socios`, `push_tokens`; `auth.admin.getUserById` | `tenis_config` singleton: con varias filas `maybeSingle()` falla |
| `tutores.ts` | `tutores_menores` | hereda el club del socio |
| `recupero-intentos.ts` | (RPC `registrar_intento_recupero` desde `login-dni`) | rate limit global por HMAC |
| `club.ts` | — | `CLUB_CONFIG` estático (§7) |
| `email.ts`, `tenisReglas.ts`, `recupero-password.ts`, `parse-padron-socios.ts` | — | usan `CLUB_CONFIG` (nombre, dominio sintético, `siteUrl`, `aliasTenis`) |

Funciones con `--no-verify-jwt` (SCRUB §9.2): `aviso-inactividad-gimnasio`, `gimnasio-turnos-fijos`, `importar-deuda`, `login-dni`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `registro-tutor`, `socios-pagos`, `tenis-cron`, `tenis-invitados`.

## 5. Storage

| Bucket | Público | Límite | MIME | Path actual al subir (código) | Chequeo de path en políticas | Prefijo propuesto |
|---|---|---|---|---|---|---|
| `beneficios` | sí | 5 MiB | jpeg, png, webp | `<beneficio_id>/<tipo>-<ts>.<ext>` (`web/app/(beneficios)/beneficios/page.tsx`) | ninguno (sólo rol) | `<club_id>/<beneficio_id>/…` |
| `comprobantes` | no | 5 MiB | pdf, jpeg, png | sin subida en el código actual (flujo viejo, SCRUB §5.3) | `foldername[1] = get_socio_id()` (socio), `IN tutor_menores_ids()` (tutor) | `<club_id>/<socio_id>/…` (chequeo pasa a `foldername[2]`) |
| `fichajes` | no | 10 MiB | pdf, jpeg, png, webp | `<jugador_id>/<ts>.<ext>` (`app/hooks/useFichajes.ts`) | **sin políticas en `storage.objects`** | `<club_id>/<jugador_id>/…` |
| `legales` | sí | 10 MiB | pdf | sin subida en el código (lectura pública de `terminos_versiones.pdf_path` en `app/hooks/useTerminos.ts`) | ninguno (sólo rol admin/subcomisión) | `<club_id>/…` o `plataforma/…` si los T&C son globales |
| `noticias-imagenes` | sí | 10 MiB | jpeg, png, webp | `<autor_id>/<ts>-<i>.<ext>` (noticias app y web), `<user_id>/<ts>.<ext>` (promos buffet app y web) | `foldername[1] = auth.uid()` (buffet) | `<club_id>/<autor_id>/…` (chequeo buffet pasa a `foldername[2]`) |
| `protocolos` | no | 50 MiB | pdf, imágenes, doc, docx | `<ts>.<ext>` en la raíz (`app/hooks/useProtocolos.ts`) | ninguno; SELECT abierto a todo `authenticated` | `<club_id>/<ts>.<ext>` |
| `socios-fotos` | no | 5 MiB | jpeg, png, webp | `<socio_id>/foto.jpg` (`app/hooks/useSobre.ts`, upsert) | `foldername[1] = get_socio_id()` (insert/update propios); SELECT abierto a todo `authenticated` | `<club_id>/<socio_id>/foto.jpg` |
| `tenis-comprobantes` | no | 5 MiB | jpeg, png, pdf | `<reserva_id>/<uuid>.<ext>` (signed upload desde `tenis-invitados`) | **sin políticas** (sólo `service_role`) | `<club_id>/<reserva_id>/…` |

Hechos relevantes:
- Políticas por bucket: `beneficios` 8, `comprobantes` 6, `socios-fotos` 6, `noticias-imagenes` 5, `protocolos` 3, `legales` 2, `fichajes` 0, `tenis-comprobantes` 0.
- `fichajes` no tiene políticas pero la app sube con el cliente del usuario (`useFichajes.ts`): con la base del baseline esa subida falla por RLS. Hay que confirmarlo en una base local antes de diseñar.
- `socios_fotos_select` y `protocolos_storage_select` dejan leer cualquier objeto del bucket a cualquier `authenticated`: hoy un usuario puede firmar la foto de cualquier socio. En multi-club eso cruza clubes si no se agrega el prefijo.
- Los buckets públicos (`beneficios`, `legales`, `noticias-imagenes`) sirven por URL pública sin RLS: el prefijo por club ordena los archivos pero no aísla la lectura.
- Las rutas guardadas en tablas (`socios.foto_path`, `noticias.imagenes`, `noticias.imagen_path`, `protocolos.storage_path`, `documentos_fichaje.storage_path`, `tenis_reservas.comprobante_path`, `terminos_versiones.pdf_path`, `beneficios.logo_url/imagen_url` como URL pública) quedan con el path viejo: la migración tiene que mover objetos y reescribir esas columnas. `tenis_invitado_comprobante` valida el path con el patrón `<reserva_id>/%` (`path_invalido`).

## 6. Crons

Ningún `cron.schedule` vive en el baseline (SCRUB §9.3: se registran a mano por entorno).

| Job | Schedule | Destino | ¿Iterar por club? |
|---|---|---|---|
| `cobro-mensual-socios` | `0 9 * * *` | `socios-pagos?action=cobro-mensual` | obsoleto: la acción se borró con el débito con tarjeta (`socios-pagos` sólo maneja `webhook` y acciones con JWT) |
| `recordatorio-debito-automatico` | `0 10 * * *` | `recordatorio-debito` | sí (calendario de débito por club) |
| `aviso-inactividad-gimnasio` | `0 13 * * 1` | `aviso-inactividad-gimnasio` | sí (clubes con gimnasio) |
| `gimnasio-turnos-fijos` | `*/15 * * * *` | `gimnasio-turnos-fijos` → `gimnasio_materializar_fijos`, `gimnasio_procesar_faltas` | sí (config por club) |
| `recordatorio-deuda-mensual` | `0 13 22 * *` | `recordatorio-deuda` | sí; el día 22 está fijo en el cron y en el código (`DIA_AVISO_DEUDA`) |
| `pase-de-temporada` | `5 3 1 1 *` | `SELECT pase_de_temporada();` | sí: hoy recorre todas las divisiones; la hora 00:05 ART asume una zona horaria |
| `recordatorio-eventos` | `*/5 * * * *` | `recordatorio-eventos` → `reclamar_recordatorios_eventos` | puede ser global si la RPC devuelve `club_id` y el agrupamiento lo respeta; la hora del evento usa zona fija |
| `tenis-cron` | `*/5 * * * *` | `tenis-cron` → `tenis_procesar` y outbox | sí o global con `club_id` en cada fila (reglas de `tenis_config` por club) |

## 7. CLUB_CONFIG y feature flags

`app/config/club.ts`, `web/config/club.ts` y `supabase/functions/_shared/club.ts` tienen la misma forma (los tres con `TODO(multi-tenant)`); sólo cambia de dónde sale `siteUrl` (`EXPO_PUBLIC_SITE_URL`, `NEXT_PUBLIC_SITE_URL`, `SITE_URL`).

| Clave | Uso | Destino propuesto |
|---|---|---|
| `appNombre` | nombre del producto en headers, mails | global (plataforma) |
| `nombre` | nombre completo del club (mails, encabezados, legales) | columna `clubs.nombre` |
| `nombreCorto` | asuntos de mail, logotipo web, tenis | columna `clubs.nombre_corto` |
| `fundacion` | "EST. …" junto al nombre | `club_branding` |
| `siteUrl` | URLs de mails (reset, tenis confirmar) | global (dominio de la plataforma) + slug/subdominio del club en `clubs` |
| `appScheme` | deep links (`back_urls` de MP) | global (una app) |
| `syntheticEmailDomain` | mails sintéticos `socio-{n}@<dominio>` | global, pero el local-part tiene que incluir el club (ver §8) |
| `contacto.email` | contacto del club | `clubs.config` |
| `contacto.whatsappSecretaria` | link wa.me de secretaría | `clubs.config` |
| `contacto.whatsappLegible` | mismo número legible | `clubs.config` |
| `pagos.aliasTransferencia` | alias para pagar la cuota | `clubs.config` (pagos) |
| `pagos.aliasTenis` | fallback de `tenis_config.alias_pago` | `tenis_config.alias_pago` por club (ya existe) |
| `deportes` | deportes del club; debe coincidir con los CHECK | `club_modulos` / `clubs.config.deportes` y quitar los CHECK fijos |

| Flag | Dónde | Valor | Destino propuesto |
|---|---|---|---|
| `FEATURES.lesiones` | `app/constants/features.ts`, `web/lib/features.ts` | `false` | `club_modulos` (lesiones) |
| `FEATURES.tenis` | app y web | `true` | `club_modulos` (tenis) |
| `FEATURES.turneroGimnasio` | sólo app | `false` | `club_modulos` (gimnasio, con sub-opción turnero) |
| secret `FEATURE_LESIONES` | `notifications` (Edge Function) | `'true'` para activar | `club_modulos` leído por la función |
| `division_automatica_config.activa` | tabla singleton | seed `false` | fila por club (ya es dato) |

Valores hardcodeados fuera de CLUB_CONFIG que también van a configuración por club (detalle en §3.1): zona horaria (SQL y `_shared/accesosRango.ts`, `gimnasio-turnos*`, `tenisReglas.ts` con `-03:00`), día 20 + 3 de débito, día 22 de aviso de deuda, 20 días de inactividad del gimnasio, edad 13 del tutor, nombres de categorías (`Vitalicio`, `Becado …`, `Cliente Gimnasio`) y de servicios (`%gimnasio%`, `%pileta%`, `Rugby`/`Hockey`), y los mapeos NUVIX de `_shared/parse-padron-socios.ts` y `_shared/parse-padron-servicios.ts`. Secrets por club: `MERCADOPAGO_ACCESS_TOKEN`, `CLUB_EMAIL_FROM`.

## 8. Auth e identidad (hechos)

- `profiles.id` es PK y FK a `auth.users(id)` con `ON DELETE CASCADE`: un profile por usuario de Auth. No hay trigger en `auth.users`: los profiles los crean las Edge Functions (`admin-usuarios`, `importar-socios`, `registro-tutor`) con `auth.admin.createUser` y un INSERT en `profiles`.
- `profiles` guarda `rol` (rol activo), `roles[]`, `divisiones[]`, `deporte`, `dni`, `activo`. `get_rol()` lee `profiles.rol` de `auth.uid()`; casi todas las políticas dependen de ese valor único.
- `socios.profile_id` es `NOT NULL`, `UNIQUE` y `ON DELETE CASCADE`: cada socio tiene exactamente una cuenta y una cuenta es a lo sumo un socio. `get_socio_id()` busca el socio por `profile_id = auth.uid()`.
- `trg_sync_profile_dni` copia `socios.dni` a `profiles.dni`; `profiles_dni_unique` es único global (parcial, `dni IS NOT NULL`) y `socios_dni_key` también.
- Login: `login-dni` (sin JWT) busca `profiles` por `dni` (`maybeSingle`), obtiene el mail con `auth.admin.getUserById` y valida con `signInWithPassword`. Si el valor tiene forma de mail lo usa directo. El recupero (`action: 'reset'`) no manda nada a mails sintéticos.
- Mail sintético: el importador asigna `socio-{numero_socio}@<syntheticEmailDomain>` a quien no tiene mail válido (`_shared/parse-padron-socios.ts`, `_shared/tutores.ts`); `numero_socio` sale de la secuencia global `socios_numero_seq`.
- Tutor: `tutores_menores (tutor_profile_id, socio_id)`, único por par; el tutor es un profile con rol `tutor`, sin fila en `socios`. Al registrarse, el menor pasa a mail sintético. `tutor_menores_ids()` y `dependientes_menores_13_ids()` resuelven los menores visibles.
- Rate limit de recupero: `recupero_intentos` por clave HMAC (identificador e IP), global.

Qué se rompe si una persona pertenece a 2 clubes (sin proponer solución):
- `profiles_dni_unique` y `socios_dni_key` impiden el mismo DNI dos veces; `login-dni` no sabría a qué cuenta entrar si hubiera dos.
- Si cada club tuviera su propio profile para la misma persona, harían falta dos usuarios de Auth con mails distintos; el mail real sólo puede estar en uno.
- El mail sintético `socio-{numero_socio}@dominio` colisiona: con numeración por club, dos clubes tienen el socio `0001`.
- `profiles.rol`, `roles[]`, `divisiones[]` y `deporte` son únicos por persona: una persona no puede ser entrenador en un club y socia en otro sin cambiar esos campos.
- `socios.profile_id UNIQUE` impide que un profile sea socio de dos clubes.
- `push_tokens` está ligado al profile: con un profile global, las notificaciones de ambos clubes llegan al mismo dispositivo (deseable o no, es una decisión).
- `tutores_menores` no tiene club: un tutor con menores en dos clubes vería ambos.
- `impedir_borrar_profile_de_socio` bloquea borrar un profile con fila en `socios` sin mirar el club.

## 9. Conteos finales

| Objeto | Cantidad |
|---|---|
| Tablas en `public` | 73 (todas con RLS; 0 vistas) |
| Tablas con RLS y 0 políticas | 20 |
| Políticas RLS | 321 (291 `public`, 30 `storage.objects`) |
| Restricciones de unicidad | 120 (73 PK, 29 UNIQUE, 16 UNIQUE INDEX, 2 EXCLUDE) |
| Restricciones a reescribir con `club_id` | 10 seguras + 6 que dependen de una decisión |
| Funciones en `public` | 176 |
| Funciones SECURITY DEFINER | 150 (132 tocan tablas en su cuerpo, 18 sólo vía otras funciones) |
| Funciones de trigger | 26 (usadas por los 51 triggers) |
| Triggers | 51 (6 guards anti-escalada, 2 de protección, 26 `set_updated_at`) |
| Edge Functions | 21 (todas con `service_role`; 3 públicas sin JWT, 6 de cron, 12 con JWT de usuario; `socios-pagos` además recibe el webhook de MP sin JWT) |
| Buckets | 8 (3 públicos; 2 sin políticas) |
| Jobs de cron | 8 (1 obsoleto) |
| Claves de CLUB_CONFIG | 13 (en 3 archivos espejados) |
| Feature flags | 3 en app, 2 en web, 1 secret de Edge Function |
