# Anexo A — Políticas RLS afectadas (321)

Generado a partir de `inventario.md` §2.1 y §2.2 (mismo orden y mismos nombres). Es parte del diseño de `multi-tenant-base`: cada política figura con su comando y la acción que le corresponde. La columna "Mecanismo" se explica en `design.md` §2.3:

- **R** = cubierta por la política RESTRICTIVE `<tabla>_aislamiento_club` (`club_id = (select get_club_id())` en USING y WITH CHECK). La acción de la columna anterior queda garantizada por R sin editar el texto de la política permisiva.
- **H** = además usa helpers de rol que pasan a ser club-aware (`get_rol()`, `tiene_acceso_division()`, etc., `design.md` §2.4).
- **T** = hoy es `USING (true)` (o equivalente): con R deja de ver otros clubes; sigue abierta sólo dentro del club.
- **P** = tabla o documento de plataforma (sin `club_id`): hoy sólo los términos y condiciones (`terminos_versiones`, bucket `legales/plataforma/…`); la escritura pasa a `es_superadmin()` (decisión 2, `design.md` §1.2).
- **S** = Storage: restrictiva por bucket con `(storage.foldername(name))[1] = (select get_club_id())::text`; los chequeos de carpeta existentes se desplazan a `foldername[2]`.
- **G** = tabla global por persona (identidad B, `design.md` §5): `profiles`, `push_tokens`, `terminos_aceptaciones`. No lleva `club_id` ni restrictiva de club; lo propio de la persona sigue igual y lo que ve el staff queda acotado a personas con membresía en el club activo (`es_miembro_del_club_activo()`). Las políticas de escritura de staff sobre `profiles` se reemplazan por políticas sobre `club_membresias`. Nombre y DNI de la persona los corrige sólo ella misma o soporte de plataforma (decisión 8). Los tokens de `push_tokens` guardan el `session_id` del dispositivo y reciben sólo pushes del club activo de esa sesión (decisión 10).
- **F** = fuera de alcance (módulo lesiones no incluido todavía, decisión 3): `lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas` y el bucket `protocolos`. El texto de la política no cambia y la tabla no recibe `club_id` en este cambio; para que no se filtren datos entre clubes, la tabla y el bucket quedan cerrados por la restrictiva de módulo (`club_tiene_modulo('lesiones')`, siempre falso con `modulos.disponible = false`). Antes de habilitar el módulo hace falta otro cambio que les agregue `club_id`.
- **X** = la política sólo aplica a un rol extra que no forma parte del producto base (`colaborador`, `buffet`, `beneficios` por la decisión 4; `tutor` por la decisión 7, `design.md` §4.5). Se conserva sin efecto (el CHECK de roles base no permite esos roles) hasta que el extra que reintroduce el rol la reactive.

> **Decisiones del 2026-11-28** (`design.md` §11.1). Las acciones de este anexo reflejan: identidad B (mecanismo G), términos sólo de plataforma (P), lesiones fuera de alcance (F), roles base (X; `porteria` sale de las listas de rol y lo cubre `lector` con puesto), `tutor` fuera de la base (X, decisión 7), corrección de nombre y DNI sólo por la persona o soporte (decisión 8) y push sólo del club activo de cada dispositivo (decisión 10). X marca 32 políticas: 20 de `colaborador`/`buffet`/`beneficios` y 12 del rol `tutor`. Cobertura: 242 políticas de `public` quedan cubiertas por R; 22 son G; 2 son P (`terminos_versiones`); 25 son F; las 30 de Storage son S (3 de ellas F y 2 S + P). Las 321 siguen listadas una por una.

## Resumen por tabla

| Tabla | Políticas | SELECT | INSERT | UPDATE | DELETE | ALL |
|---|---|---|---|---|---|---|
| `accesos` | 1 | 1 | 0 | 0 | 0 | 0 |
| `asistencias` | 12 | 4 | 3 | 3 | 2 | 0 |
| `beneficios` | 9 | 3 | 2 | 2 | 2 | 0 |
| `categorias_socio` | 4 | 1 | 1 | 1 | 1 | 0 |
| `categorias_socio_historial` | 1 | 1 | 0 | 0 | 0 | 0 |
| `cobranzas` | 11 | 3 | 3 | 3 | 2 | 0 |
| `comprobantes_deuda` | 3 | 2 | 0 | 0 | 0 | 1 |
| `cuotas` | 6 | 3 | 1 | 2 | 0 | 0 |
| `divisiones` | 5 | 1 | 1 | 1 | 2 | 0 |
| `documentos_fichaje` | 9 | 3 | 2 | 1 | 3 | 0 |
| `egresos_evento` | 6 | 1 | 2 | 0 | 2 | 1 |
| `equipos` | 8 | 2 | 2 | 2 | 2 | 0 |
| `eventos` | 14 | 6 | 4 | 2 | 2 | 0 |
| `eventos_financieros` | 13 | 3 | 4 | 4 | 2 | 0 |
| `eventos_financieros_divisiones` | 5 | 1 | 3 | 0 | 0 | 1 |
| `fechas_debito_automatico` | 1 | 0 | 0 | 0 | 0 | 1 |
| `fichajes` | 8 | 3 | 2 | 1 | 2 | 0 |
| `gimnasio_config` | 1 | 1 | 0 | 0 | 0 | 0 |
| `gimnasio_faltas_eventos` | 1 | 1 | 0 | 0 | 0 | 0 |
| `gimnasio_franjas` | 1 | 1 | 0 | 0 | 0 | 0 |
| `gimnasio_franjas_excepciones` | 1 | 1 | 0 | 0 | 0 | 0 |
| `gimnasio_reservas` | 1 | 1 | 0 | 0 | 0 | 0 |
| `gimnasio_turnos_fijos` | 1 | 1 | 0 | 0 | 0 | 0 |
| `grtp_etapas` | 2 | 1 | 0 | 0 | 0 | 1 |
| `importaciones_deuda` | 2 | 1 | 0 | 0 | 0 | 1 |
| `importaciones_servicios` | 2 | 1 | 1 | 0 | 0 | 0 |
| `importaciones_socios` | 1 | 0 | 0 | 0 | 0 | 1 |
| `items_pedido` | 9 | 3 | 2 | 1 | 3 | 0 |
| `jugadores` | 11 | 4 | 2 | 3 | 2 | 0 |
| `lesiones` | 10 | 3 | 2 | 3 | 2 | 0 |
| `mesa_jugadores` | 10 | 3 | 2 | 2 | 3 | 0 |
| `mesas_de_partido` | 9 | 3 | 2 | 2 | 2 | 0 |
| `noticias` | 12 | 5 | 3 | 2 | 2 | 0 |
| `notificaciones` | 8 | 3 | 2 | 1 | 2 | 0 |
| `notificaciones_destinatarios` | 9 | 3 | 2 | 2 | 2 | 0 |
| `pagos_socios` | 5 | 3 | 1 | 1 | 0 | 0 |
| `pedidos` | 9 | 3 | 2 | 2 | 2 | 0 |
| `profiles` | 11 | 6 | 0 | 3 | 2 | 0 |
| `protocolo_alertas` | 2 | 1 | 0 | 0 | 0 | 1 |
| `protocolo_pasos` | 2 | 1 | 0 | 0 | 0 | 1 |
| `protocolos` | 7 | 1 | 2 | 2 | 2 | 0 |
| `protocolos_lesion` | 2 | 1 | 0 | 0 | 0 | 1 |
| `push_tokens` | 8 | 2 | 2 | 2 | 2 | 0 |
| `reconciliaciones_socios` | 1 | 1 | 0 | 0 | 0 | 0 |
| `recordatorios_deuda_envios` | 1 | 1 | 0 | 0 | 0 | 0 |
| `resultados` | 12 | 5 | 2 | 3 | 2 | 0 |
| `servicios_opcionales` | 2 | 1 | 0 | 0 | 0 | 1 |
| `socio_servicios` | 3 | 2 | 0 | 0 | 0 | 1 |
| `socios` | 8 | 4 | 1 | 2 | 1 | 0 |
| `solicitudes_baja` | 4 | 2 | 1 | 1 | 0 | 0 |
| `terminos_aceptaciones` | 3 | 2 | 1 | 0 | 0 | 0 |
| `terminos_versiones` | 2 | 1 | 0 | 0 | 0 | 1 |
| `tutores_menores` | 2 | 2 | 0 | 0 | 0 | 0 |
| **Total public** | **291** | 113 | 60 | 54 | 51 | 13 |

## A.1 `public` (por tabla)

### `accesos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 1 | `admin_subcomision_select_accesos` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |

### `asistencias`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 2 | `asistencias_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 3 | `asistencias_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 4 | `asistencias_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 5 | `asistencias_insert_colaborador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H + X |
| 6 | `asistencias_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 7 | `asistencias_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 8 | `asistencias_select_colaborador` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H + X |
| 9 | `asistencias_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 10 | `asistencias_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 11 | `asistencias_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 12 | `asistencias_update_colaborador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H + X |
| 13 | `asistencias_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `beneficios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 14 | `beneficios_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 15 | `beneficios_delete_rol_beneficios` | DELETE | `tiene_rol_beneficios` | USING `club_id = get_club_id()` | R + H + X |
| 16 | `beneficios_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 17 | `beneficios_insert_rol_beneficios` | INSERT | `tiene_rol_beneficios` | WITH CHECK `club_id = get_club_id()` | R + H + X |
| 18 | `beneficios_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 19 | `beneficios_select_rol_beneficios` | SELECT | `tiene_rol_beneficios` | USING `club_id = get_club_id()` | R + H + X |
| 20 | `beneficios_select_socio` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `tutor` sale de la lista (rol extra a futuro, decisión 7) | R + H |
| 21 | `beneficios_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 22 | `beneficios_update_rol_beneficios` | UPDATE | `tiene_rol_beneficios` | USING y WITH CHECK `club_id = get_club_id()` | R + H + X |

### `categorias_socio`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 23 | `categorias_socio_delete_staff` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 24 | `categorias_socio_insert_staff` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 25 | `categorias_socio_select_all` | SELECT | — | USING `club_id = get_club_id()` | R + T |
| 26 | `categorias_socio_update_staff` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `categorias_socio_historial`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 27 | `secretaria_admin_leen_categorias_historial` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |

### `cobranzas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 28 | `cobranzas_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 29 | `cobranzas_delete_subcomision` | DELETE | `cobranza_permitida_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 30 | `cobranzas_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 31 | `cobranzas_insert_manager` | INSERT | `get_rol`, `jugador_en_evento_financiero`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 32 | `cobranzas_insert_subcomision` | INSERT | `cobranza_permitida_subcomision`, `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 33 | `cobranzas_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 34 | `cobranzas_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 35 | `cobranzas_select_subcomision` | SELECT | `cobranza_permitida_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 36 | `cobranzas_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 37 | `cobranzas_update_manager` | UPDATE | `get_rol`, `jugador_en_evento_financiero`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 38 | `cobranzas_update_subcomision` | UPDATE | `cobranza_permitida_subcomision`, `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `comprobantes_deuda`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 39 | `comprobantes_deuda_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 40 | `secretaria_admin_all_comprobantes` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 41 | `socio_select_own_comprobantes` | SELECT | — | USING `club_id = get_club_id()` | R |

### `cuotas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 42 | `cuotas_insert_staff` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 43 | `cuotas_select_own` | SELECT | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` | R + H |
| 44 | `cuotas_select_staff` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 45 | `cuotas_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 46 | `cuotas_update_own_comprobante` | UPDATE | `get_socio_id` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 47 | `cuotas_update_staff` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `divisiones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 48 | `divisiones_delete` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 49 | `divisiones_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 50 | `divisiones_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 51 | `divisiones_select` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 52 | `divisiones_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `documentos_fichaje`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 53 | `documentos_fichaje_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 54 | `documentos_fichaje_delete_manager` | DELETE | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 55 | `documentos_fichaje_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 56 | `documentos_fichaje_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 57 | `documentos_fichaje_insert_manager` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 58 | `documentos_fichaje_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 59 | `documentos_fichaje_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 60 | `documentos_fichaje_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 61 | `documentos_fichaje_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `egresos_evento`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 62 | `egresos_evento_all_admin` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 63 | `egresos_evento_delete_manager` | DELETE | `egreso_evento_editable_por_manager`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 64 | `egresos_evento_delete_subcomision` | DELETE | `egreso_evento_editable_por_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 65 | `egresos_evento_insert_manager` | INSERT | `egreso_evento_editable_por_manager`, `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 66 | `egresos_evento_insert_subcomision` | INSERT | `egreso_evento_editable_por_subcomision`, `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 67 | `egresos_evento_select` | SELECT | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |

### `equipos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 68 | `equipos_delete_entrenador` | DELETE | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 69 | `equipos_delete_subcomision_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 70 | `equipos_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 71 | `equipos_insert_subcomision_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 72 | `equipos_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 73 | `equipos_select_subcomision_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 74 | `equipos_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 75 | `equipos_update_subcomision_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `eventos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 76 | `eventos_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 77 | `eventos_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 78 | `eventos_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 79 | `eventos_insert_colaborador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H + X |
| 80 | `eventos_insert_coordinador_subcomision` | INSERT | `get_rol`, `tiene_acceso_deporte`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 81 | `eventos_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 82 | `eventos_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 83 | `eventos_select_colaborador` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H + X |
| 84 | `eventos_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 85 | `eventos_select_socio` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 86 | `eventos_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 87 | `eventos_select_tutor` | SELECT | `get_rol` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 88 | `eventos_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 89 | `eventos_update_coordinador_subcomision` | UPDATE | `get_rol`, `tiene_acceso_deporte`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `eventos_financieros`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 90 | `eventos_financieros_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 91 | `eventos_financieros_delete_subcomision` | DELETE | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 92 | `eventos_financieros_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 93 | `eventos_financieros_insert_coordinador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 94 | `eventos_financieros_insert_manager` | INSERT | `deportes_del_usuario`, `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 95 | `eventos_financieros_insert_subcomision` | INSERT | `get_rol`, `tiene_acceso_deporte` | WITH CHECK `club_id = get_club_id()` | R + H |
| 96 | `eventos_financieros_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 97 | `eventos_financieros_select_division` | SELECT | `evento_financiero_es_global`, `evento_financiero_toca_mis_divisiones`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 98 | `eventos_financieros_select_subcomision` | SELECT | `evento_financiero_visible_subcomision`, `get_rol` | USING `club_id = get_club_id()` | R + H |
| 99 | `eventos_financieros_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 100 | `eventos_financieros_update_coordinador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 101 | `eventos_financieros_update_manager` | UPDATE | `evento_financiero_toca_mis_divisiones`, `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 102 | `eventos_financieros_update_subcomision` | UPDATE | `evento_financiero_visible_subcomision`, `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `eventos_financieros_divisiones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 103 | `eventos_financieros_divisiones_all_admin` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 104 | `eventos_financieros_divisiones_insert_coordinador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 105 | `eventos_financieros_divisiones_insert_manager` | INSERT | `deportes_del_usuario`, `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 106 | `eventos_financieros_divisiones_insert_subcomision` | INSERT | `get_rol`, `tiene_acceso_deporte` | WITH CHECK `club_id = get_club_id()` | R + H |
| 107 | `eventos_financieros_divisiones_select` | SELECT | — | USING `club_id = get_club_id()` | R |

### `fechas_debito_automatico`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 108 | `secretaria_admin_all_fechas_debito` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `fichajes`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 109 | `fichajes_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 110 | `fichajes_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 111 | `fichajes_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 112 | `fichajes_insert_manager` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 113 | `fichajes_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 114 | `fichajes_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 115 | `fichajes_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 116 | `fichajes_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `gimnasio_config`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 117 | `gimnasio_staff_select_config` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `gimnasio_faltas_eventos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 118 | `gimnasio_staff_select_faltas_eventos` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `gimnasio_franjas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 119 | `gimnasio_staff_select_franjas` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `gimnasio_franjas_excepciones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 120 | `gimnasio_staff_select_excepciones` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `gimnasio_reservas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 121 | `gimnasio_staff_select_reservas` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `gimnasio_turnos_fijos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 122 | `gimnasio_staff_select_turnos_fijos` | SELECT | `get_rol` | USING `club_id = get_club_id()`; `porteria` sale de la lista: lo cubre `lector` con puesto del módulo gimnasio | R + H |

### `grtp_etapas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 123 | `grtp_etapas_admin_all` | ALL | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 124 | `grtp_etapas_select_all` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `importaciones_deuda`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 125 | `authenticated_select_importaciones` | SELECT | — | USING `club_id = get_club_id()` | R + T |
| 126 | `secretaria_admin_all_importaciones` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `importaciones_servicios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 127 | `secretaria_admin_insert_importaciones_servicios` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 128 | `secretaria_admin_select_importaciones_servicios` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |

### `importaciones_socios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 129 | `secretaria_admin_all_importaciones_socios` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `items_pedido`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 130 | `items_pedido_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 131 | `items_pedido_delete_manager` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 132 | `items_pedido_delete_subcomision` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 133 | `items_pedido_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 134 | `items_pedido_insert_manager` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 135 | `items_pedido_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 136 | `items_pedido_select_own` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 137 | `items_pedido_select_subcomision` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 138 | `items_pedido_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `jugadores`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 139 | `jugadores_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 140 | `jugadores_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 141 | `jugadores_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 142 | `jugadores_insert_manager` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 143 | `jugadores_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 144 | `jugadores_select_colaborador` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H + X |
| 145 | `jugadores_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 146 | `jugadores_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 147 | `jugadores_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 148 | `jugadores_update_manager` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 149 | `jugadores_update_subcomision` | UPDATE | `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `lesiones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 150 | `lesiones_delete_admin` | DELETE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 151 | `lesiones_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 152 | `lesiones_insert_admin` | INSERT | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 153 | `lesiones_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 154 | `lesiones_select_admin` | SELECT | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 155 | `lesiones_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 156 | `lesiones_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 157 | `lesiones_update_admin` | UPDATE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 158 | `lesiones_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 159 | `lesiones_update_subcomision` | UPDATE | `get_rol`, `tiene_acceso_deporte` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `mesa_jugadores`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 160 | `mesa_jugadores_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 161 | `mesa_jugadores_delete_entrenador` | DELETE | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 162 | `mesa_jugadores_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 163 | `mesa_jugadores_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 164 | `mesa_jugadores_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 165 | `mesa_jugadores_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 166 | `mesa_jugadores_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 167 | `mesa_jugadores_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 168 | `mesa_jugadores_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 169 | `mesa_jugadores_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `mesas_de_partido`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 170 | `mesas_de_partido_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 171 | `mesas_de_partido_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 172 | `mesas_de_partido_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 173 | `mesas_de_partido_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 174 | `mesas_de_partido_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 175 | `mesas_de_partido_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 176 | `mesas_de_partido_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 177 | `mesas_de_partido_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 178 | `mesas_de_partido_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `noticias`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 179 | `noticias_delete_buffet_own` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H + X |
| 180 | `noticias_delete_staff` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 181 | `noticias_insert_buffet` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H + X |
| 182 | `noticias_insert_secretaria` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 183 | `noticias_insert_staff` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 184 | `noticias_select_buffet_own` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H + X |
| 185 | `noticias_select_cuerpo_tecnico` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 186 | `noticias_select_socio` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 187 | `noticias_select_staff` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 188 | `noticias_select_tutor` | SELECT | `get_rol` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 189 | `noticias_update_buffet_own` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H + X |
| 190 | `noticias_update_staff` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `notificaciones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 191 | `notificaciones_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 192 | `notificaciones_delete_subcomision` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 193 | `notificaciones_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 194 | `notificaciones_insert_subcomision` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 195 | `notificaciones_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 196 | `notificaciones_select_destinatario` | SELECT | — | USING `club_id = get_club_id()` | R |
| 197 | `notificaciones_select_subcomision` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 198 | `notificaciones_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `notificaciones_destinatarios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 199 | `notificaciones_destinatarios_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 200 | `notificaciones_destinatarios_delete_subcomision` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 201 | `notificaciones_destinatarios_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 202 | `notificaciones_destinatarios_insert_subcomision` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 203 | `notificaciones_destinatarios_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 204 | `notificaciones_destinatarios_select_own` | SELECT | — | USING `club_id = get_club_id()` | R |
| 205 | `notificaciones_destinatarios_select_subcomision` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 206 | `notificaciones_destinatarios_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 207 | `notificaciones_destinatarios_update_own` | UPDATE | — | USING y WITH CHECK `club_id = get_club_id()` | R |

### `pagos_socios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 208 | `pagos_socios_insert_staff` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 209 | `pagos_socios_select_own` | SELECT | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` | R + H |
| 210 | `pagos_socios_select_staff` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 211 | `pagos_socios_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 212 | `pagos_socios_update_staff` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `pedidos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 213 | `pedidos_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 214 | `pedidos_delete_subcomision` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 215 | `pedidos_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 216 | `pedidos_insert_manager` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 217 | `pedidos_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 218 | `pedidos_select_own` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 219 | `pedidos_select_subcomision` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 220 | `pedidos_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 221 | `pedidos_update_own` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `profiles`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 222 | `profiles_delete_admin` | DELETE | `get_rol` | reemplazada: borrar a una persona no es operación de club; el staff da de baja la membresía (`club_membresias`, DELETE o `activa = false`) | G |
| 223 | `profiles_delete_subcomision` | DELETE | `get_rol` | reemplazada: borrar a una persona no es operación de club; el staff da de baja la membresía (`club_membresias`, DELETE o `activa = false`) | G |
| 224 | `profiles_select_admin` | SELECT | `get_rol` | restrictiva `profiles_visibles_en_club` (`id = auth.uid() or es_miembro_del_club_activo(id)`); rol de la membresía activa | G + H |
| 225 | `profiles_select_own` | SELECT | — | sin cambio: la persona ve su perfil global | G |
| 226 | `profiles_select_secretaria` | SELECT | `get_rol` | restrictiva `profiles_visibles_en_club`; rol de la membresía activa; `porteria` sale de la lista (rol extra; el lector escanea vía `socios-qr`) | G + H |
| 227 | `profiles_select_subcomision` | SELECT | `get_rol` | restrictiva `profiles_visibles_en_club`; rol de la membresía activa | G + H |
| 228 | `profiles_select_titular_de_menor13` | SELECT | `dependientes_menores_13_ids` | restrictiva `profiles_visibles_en_club`; `dependientes_menores_13_ids()` del club activo | G + H |
| 229 | `profiles_select_tutor_de_menor` | SELECT | `get_rol`, `tutor_menores_ids` | restrictiva `profiles_visibles_en_club`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base (`tutor_menores_ids()` devuelve vacío) | G + H + X |
| 230 | `profiles_update_admin` | UPDATE | `get_rol` | reemplazada: el staff edita la membresía (`club_membresias`: rol, roles, divisiones, deporte, `puesto_id`, `activa`), no el perfil global; nombre y DNI de la persona no los corrige el club: sólo la persona o soporte de plataforma (decisión 8) | G |
| 231 | `profiles_update_own` | UPDATE | — | sin cambio de club: la persona edita sus datos personales, incluidos nombre y DNI (decisión 8: además de ella, sólo soporte de plataforma por `plataforma-admin`); `rol`/`roles`/`divisiones`/`deporte` ya no están en `profiles` | G |
| 232 | `profiles_update_subcomision` | UPDATE | `get_rol` | reemplazada: el staff edita la membresía (`club_membresias`: rol, roles, divisiones, deporte, `puesto_id`, `activa`), no el perfil global; nombre y DNI de la persona no los corrige el club: sólo la persona o soporte de plataforma (decisión 8) | G |

### `protocolo_alertas`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 233 | `protocolo_alertas_admin_all` | ALL | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 234 | `protocolo_alertas_select_all` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `protocolo_pasos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 235 | `protocolo_pasos_admin_all` | ALL | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 236 | `protocolo_pasos_select_all` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `protocolos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 237 | `protocolos_delete_admin` | DELETE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 238 | `protocolos_delete_subcomision` | DELETE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 239 | `protocolos_insert_admin` | INSERT | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 240 | `protocolos_insert_subcomision` | INSERT | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 241 | `protocolos_select_all` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 242 | `protocolos_update_admin` | UPDATE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 243 | `protocolos_update_subcomision` | UPDATE | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `protocolos_lesion`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 244 | `protocolos_lesion_admin_all` | ALL | `get_rol` | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 245 | `protocolos_lesion_select_all` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### `push_tokens`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 246 | `push_tokens_delete_admin` | DELETE | `get_rol` | acotada a personas con membresía en el club activo (`es_miembro_del_club_activo(usuario_id)`); rol de la membresía activa | G + H |
| 247 | `push_tokens_delete_own` | DELETE | — | por persona y dispositivo (global, sin `club_id`): sin cambio de texto; el token guarda el `session_id` del dispositivo y sólo recibe pushes del club activo de esa sesión (`sesiones_club`, decisión 10) | G |
| 248 | `push_tokens_insert_admin` | INSERT | `get_rol` | acotada a personas con membresía en el club activo (`es_miembro_del_club_activo(usuario_id)`); rol de la membresía activa | G + H |
| 249 | `push_tokens_insert_own` | INSERT | — | por persona y dispositivo (global, sin `club_id`): sin cambio de texto; el token guarda el `session_id` del dispositivo y sólo recibe pushes del club activo de esa sesión (`sesiones_club`, decisión 10) | G |
| 250 | `push_tokens_select_admin` | SELECT | `get_rol` | acotada a personas con membresía en el club activo (`es_miembro_del_club_activo(usuario_id)`); rol de la membresía activa | G + H |
| 251 | `push_tokens_select_own` | SELECT | — | por persona y dispositivo (global, sin `club_id`): sin cambio de texto; el token guarda el `session_id` del dispositivo y sólo recibe pushes del club activo de esa sesión (`sesiones_club`, decisión 10) | G |
| 252 | `push_tokens_update_admin` | UPDATE | `get_rol` | acotada a personas con membresía en el club activo (`es_miembro_del_club_activo(usuario_id)`); rol de la membresía activa | G + H |
| 253 | `push_tokens_update_own` | UPDATE | — | por persona y dispositivo (global, sin `club_id`): sin cambio de texto; el token guarda el `session_id` del dispositivo y sólo recibe pushes del club activo de esa sesión (`sesiones_club`, decisión 10) | G |

### `reconciliaciones_socios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 254 | `secretaria_admin_leen_reconciliaciones` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |

### `recordatorios_deuda_envios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 255 | `secretaria_admin_subcomision_select_recordatorios_deuda_envios` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |

### `resultados`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 256 | `resultados_delete_admin` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 257 | `resultados_delete_subcomision` | DELETE | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 258 | `resultados_insert_admin` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 259 | `resultados_insert_entrenador` | INSERT | `get_rol`, `tiene_acceso_division` | WITH CHECK `club_id = get_club_id()` | R + H |
| 260 | `resultados_select_admin` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 261 | `resultados_select_division` | SELECT | `get_rol`, `tiene_acceso_division` | USING `club_id = get_club_id()` | R + H |
| 262 | `resultados_select_socio` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 263 | `resultados_select_subcomision` | SELECT | `get_rol`, `tiene_acceso_deporte` | USING `club_id = get_club_id()` | R + H |
| 264 | `resultados_select_tutor` | SELECT | `get_rol` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 265 | `resultados_update_admin` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 266 | `resultados_update_entrenador` | UPDATE | `get_rol`, `tiene_acceso_division` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 267 | `resultados_update_subcomision` | UPDATE | `get_rol`, `tiene_acceso_deporte` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `servicios_opcionales`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 268 | `secretaria_modifica_servicios_opcionales` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 269 | `todos_leen_servicios_opcionales` | SELECT | — | USING `club_id = get_club_id()` | R + T |

### `socio_servicios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 270 | `secretaria_gestiona_socio_servicios` | ALL | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 271 | `socio_lee_propios_servicios` | SELECT | `get_rol`, `get_socio_id` | USING `club_id = get_club_id()` | R + H |
| 272 | `socio_servicios_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |

### `socios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 273 | `socios_delete_staff` | DELETE | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 274 | `socios_insert_staff` | INSERT | `get_rol` | WITH CHECK `club_id = get_club_id()` | R + H |
| 275 | `socios_select_own` | SELECT | — | USING `club_id = get_club_id()` | R |
| 276 | `socios_select_staff` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 277 | `socios_select_titular_de_menor13` | SELECT | `dependientes_menores_13_ids` | USING `club_id = get_club_id()` | R + H |
| 278 | `socios_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |
| 279 | `socios_update_own_foto` | UPDATE | — | USING y WITH CHECK `club_id = get_club_id()` | R |
| 280 | `socios_update_staff` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |

### `solicitudes_baja`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 281 | `secretaria_admin_select_solicitudes_baja` | SELECT | `get_rol` | USING `club_id = get_club_id()` | R + H |
| 282 | `secretaria_admin_update_solicitudes_baja` | UPDATE | `get_rol` | USING y WITH CHECK `club_id = get_club_id()` | R + H |
| 283 | `usuario_inserta_su_solicitud_baja` | INSERT | — | WITH CHECK `club_id = get_club_id()` | R |
| 284 | `usuario_lee_sus_solicitudes_baja` | SELECT | — | USING `club_id = get_club_id()` | R |

### `terminos_aceptaciones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 285 | `terminos_aceptaciones_insert_own` | INSERT | — | aceptación por persona (T&C de plataforma): sin cambio | G |
| 286 | `terminos_aceptaciones_select_admin` | SELECT | `get_rol` | admin del club ve sólo aceptaciones de personas con membresía en su club (`es_miembro_del_club_activo(profile_id)`) | G + H |
| 287 | `terminos_aceptaciones_select_own` | SELECT | — | aceptación por persona (T&C de plataforma): sin cambio | G |

### `terminos_versiones`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 288 | `terminos_versiones_select_authenticated` | SELECT | — | T&C de plataforma: lectura global para `authenticated`, sin club | P + T |
| 289 | `terminos_versiones_write_admin` | ALL | `get_rol` | T&C de plataforma: escritura sólo `es_superadmin()` | P |

### `tutores_menores`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 290 | `tutores_menores_select_own` | SELECT | — | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + X |
| 291 | `tutores_menores_select_staff` | SELECT | `get_rol` | USING `club_id = get_club_id()`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | R + H + X |

## A.2 `storage.objects` (por bucket)

### Bucket `beneficios`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 292 | `beneficios_storage_delete_admin` | DELETE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 293 | `beneficios_storage_delete_rol_beneficios` | DELETE | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H + X |
| 294 | `beneficios_storage_insert_admin` | INSERT | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 295 | `beneficios_storage_insert_rol_beneficios` | INSERT | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H + X |
| 296 | `beneficios_storage_select_admin` | SELECT | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 297 | `beneficios_storage_select_rol_beneficios` | SELECT | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H + X |
| 298 | `beneficios_storage_update_admin` | UPDATE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 299 | `beneficios_storage_update_rol_beneficios` | UPDATE | `tiene_rol_beneficios` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H + X |

### Bucket `comprobantes`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 300 | `comprobantes_delete_staff` | DELETE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 301 | `comprobantes_insert_own` | INSERT | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H |
| 302 | `comprobantes_select_own` | SELECT | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H |
| 303 | `comprobantes_select_staff` | SELECT | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 304 | `comprobantes_select_tutor` | SELECT | `get_rol`, `tutor_menores_ids` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]`; sólo aplica al rol extra `tutor` (a futuro, decisión 7): sin efecto en la base | S + H + X |
| 305 | `comprobantes_update_own` | UPDATE | `get_rol`, `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H |

### Bucket `legales`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 306 | `legales_delete_admin` | DELETE | `get_rol` | T&C de plataforma: sólo `es_superadmin()` y sólo bajo `plataforma/…`; el bucket queda fuera de la restrictiva por club | S + P |
| 307 | `legales_insert_admin` | INSERT | `get_rol` | T&C de plataforma: sólo `es_superadmin()` y sólo bajo `plataforma/…`; el bucket queda fuera de la restrictiva por club | S + P |

### Bucket `noticias-imagenes`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 308 | `noticias_imagenes_delete_buffet` | DELETE | `get_rol` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H + X |
| 309 | `noticias_imagenes_delete_staff` | DELETE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 310 | `noticias_imagenes_insert_buffet` | INSERT | `get_rol` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H + X |
| 311 | `noticias_imagenes_insert_staff` | INSERT | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 312 | `noticias_imagenes_update_staff` | UPDATE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |

### Bucket `protocolos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 313 | `protocolos_storage_delete` | DELETE | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 314 | `protocolos_storage_insert` | INSERT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |
| 315 | `protocolos_storage_select` | SELECT | — | fuera de alcance (módulo lesiones no incluido todavía): texto sin cambio; tabla cerrada por la restrictiva `<tabla>_modulo` con `club_tiene_modulo('lesiones')` (falso: `modulos.disponible = false`) | F |

### Bucket `socios-fotos`

| # | Política | Cmd | Helpers | Acción multi-tenant | Mecanismo |
|---|---|---|---|---|---|
| 316 | `socios_fotos_delete_staff` | DELETE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 317 | `socios_fotos_insert_own` | INSERT | `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H |
| 318 | `socios_fotos_insert_staff` | INSERT | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |
| 319 | `socios_fotos_select` | SELECT | — | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S |
| 320 | `socios_fotos_update_own` | UPDATE | `get_socio_id` | prefijo `<club_id>/`: `foldername[1] = get_club_id()` y desplazar el chequeo actual a `foldername[2]` | S + H |
| 321 | `socios_fotos_update_staff` | UPDATE | `get_rol` | prefijo `<club_id>/`: agregar `(storage.foldername(name))[1] = get_club_id()::text` | S + H |

### Buckets sin políticas

- `fichajes`: 0 políticas (hallazgo de seguridad, `design.md` §9). Este cambio crea políticas nuevas con prefijo `<club_id>/`.
- `tenis-comprobantes`: 0 políticas, sólo `service_role`. El prefijo `<club_id>/` lo arma la Edge Function (`design.md` §3).

### Tablas con RLS y 0 políticas (20)

No figuran arriba porque no tienen políticas. Reciben igual la restrictiva R (sin permisivas siguen cerradas para `authenticated`) y su filtro real vive en las funciones DEFINER y Edge Functions que las tocan (Anexo B, `design.md` §3): `division_automatica_config`, `recordatorio_eventos_envios`, `recupero_intentos` (global), `socios_secrets` (derivada), `tenis_avisos_gestores`, `tenis_avisos_jugadores`, `tenis_bloques`, `tenis_canchas`, `tenis_cobros_ajustes`, `tenis_config`, `tenis_horarios`, `tenis_infracciones`, `tenis_invitados`, `tenis_invitados_intentos` (global), `tenis_novedades`, `tenis_reserva_jugadores`, `tenis_reservas`, `tenis_reservas_historial`, `tenis_suspensiones`, `tutor_verificaciones`.

### Tablas nuevas de este cambio

No están en el inventario (no existen en el baseline) y no cuentan en las 321: `club_membresias` (restrictiva de club + políticas de staff que reemplazan a las de escritura de `profiles`), `puestos_acceso` (restrictiva de club; escritura admin/secretaría), `sesiones_club` (sin políticas, sólo DEFINER) y las de tenancy y planes (`design.md` §1.1, §4.1).

Total: 291 en `public` + 30 en `storage.objects` = 321.
