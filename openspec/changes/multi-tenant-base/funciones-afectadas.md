# Anexo B — Funciones SQL y su filtro por club (176)

Generado a partir de `inventario.md` §3 (mismo orden). Las 150 SECURITY DEFINER saltan la RLS: cada una tiene una estrategia explícita. Estrategias (detalle en `design.md` §2.5):

- **HR** = helper de rol / identidad: resuelve contra el club activo (`get_club_id()`) y lee rol, roles, divisiones, deporte y puesto de la membresía activa (`club_membresias`, identidad B, `design.md` §5).
- **U** = RPC de usuario: `v_club := get_club_id()` al inicio, error si es NULL; toda lectura/escritura filtra `club_id = v_club` y los ids recibidos se validan contra ese club.
- **S** = la llama una Edge Function con `service_role` o un cron (`auth.uid()` es NULL): recibe `p_club_id uuid` explícito y obligatorio. Si también la llama un usuario (`auth.uid()` no NULL), `p_club_id` tiene que ser igual a `get_club_id()`.
- **TG** = función de trigger: copia `club_id` de `NEW` a las filas que inserta o valida que padre e hijo sean del mismo club; los guards además rechazan cambiar `club_id`.
- **I-set** = INVOKER que inserta: la RLS filtra, pero tiene que poner `club_id` (default `get_club_id()` o copiado del padre).
- **—** = helper puro o INVOKER de sólo lectura bajo RLS: sin cambio de filtro (los valores hardcodeados se tratan en `design.md` §7).

La asignación U/S sale de la tabla de Edge Functions (`inventario.md` §4) y de los crons (§6). Antes de implementar, cada función S se confirma leyendo quién la invoca (tarea 4.1 de `tasks.md`): la detección del inventario es por regex.

| # | Función | DEFINER | Trigger | Estrategia | Invocada desde (service_role/cron) | Valores hardcodeados |
|---|---|---|---|---|---|---|
| 1 | `_deporte_de_servicio` | sí |  | U |  | deportes 'rugby'/'hockey' |
| 2 | `_destino_division_por_servicio` | sí |  | U |  |  |
| 3 | `_division_automatica_activa` | sí |  | U |  |  |
| 4 | `_mover_jugador_division` | sí |  | U |  |  |
| 5 | `agenda_socio` | sí |  | U |  | 'Cliente Gimnasio' |
| 6 | `asignar_division_por_servicio` | sí |  | U |  | zona horaria America/Argentina/Buenos_Aires |
| 7 | `asignar_divisiones_pendientes` | sí |  | U |  | zona horaria America/Argentina/Buenos_Aires |
| 8 | `buscar_socios_por_nombre` | no |  | — |  |  |
| 9 | `cobranza_permitida_subcomision` | sí |  | U |  |  |
| 10 | `consumir_paso_totp` | sí |  | S | socios-qr |  |
| 11 | `crear_evento_financiero` | no |  | I-set |  |  |
| 12 | `dependientes_menores_13_ids` | sí |  | HR |  |  |
| 13 | `deportes_del_usuario` | sí |  | HR |  |  |
| 14 | `egreso_evento_editable_por_manager` | sí |  | U |  |  |
| 15 | `egreso_evento_editable_por_subcomision` | sí |  | U |  |  |
| 16 | `es_canchero` | sí |  | HR |  |  |
| 17 | `es_gestor_tenis` | sí |  | HR |  | deporte/punto 'tenis' |
| 18 | `es_menor_de_13` | no |  | — |  | edad 13 años |
| 19 | `evento_financiero_es_global` | sí |  | U |  |  |
| 20 | `evento_financiero_toca_mis_divisiones` | sí |  | U |  |  |
| 21 | `evento_financiero_visible_subcomision` | sí |  | U |  |  |
| 22 | `eventos_rearmar_recordatorio` | no | sí | — |  |  |
| 23 | `fichar_jugador` | no |  | I-set |  |  |
| 24 | `get_deporte_subcomision` | sí |  | HR |  |  |
| 25 | `get_rol` | sí |  | HR |  |  |
| 26 | `get_socio_id` | sí |  | HR |  |  |
| 27 | `gimnasio_ahora` | no |  | — |  | UTC−3 fijo |
| 28 | `gimnasio_cancelar_por_cierre` | sí |  | S | gimnasio-turnos-admin |  |
| 29 | `gimnasio_cierre_afectadas` | sí |  | S | gimnasio-turnos-admin |  |
| 30 | `gimnasio_config_faltas_desde` | no | sí | — |  |  |
| 31 | `gimnasio_disponibilidad` | sí |  | S | gimnasio-turnos, gimnasio-turnos-admin |  |
| 32 | `gimnasio_estado_franja` | sí |  | U |  |  |
| 33 | `gimnasio_fallo` | no |  | — |  |  |
| 34 | `gimnasio_importar_franjas` | sí |  | S | gimnasio-turnos-admin |  |
| 35 | `gimnasio_liberar_fijo` | sí |  | S | gimnasio-turnos |  |
| 36 | `gimnasio_materializar_fijos` | sí |  | S | gimnasio-turnos-fijos (cron), gimnasio-turnos |  |
| 37 | `gimnasio_procesar_faltas` | sí |  | S | gimnasio-turnos-fijos (cron) | UTC−3 fijo; accesos.punto 'gimnasio' |
| 38 | `gimnasio_rachas` | sí |  | U |  |  |
| 39 | `gimnasio_reservar` | sí |  | S | gimnasio-turnos |  |
| 40 | `gimnasio_turno_actual` | sí |  | S | socios-qr |  |
| 41 | `guard_cuota_update` | sí | sí | TG (guard) |  |  |
| 42 | `guard_evento_financiero_update` | sí | sí | TG (guard) |  |  |
| 43 | `guard_profile_role_update` | sí | sí | TG (guard) |  |  |
| 44 | `guard_socio_nombre_padron_update` | sí | sí | TG (guard) |  |  |
| 45 | `guard_socio_sexo_update` | sí | sí | TG (guard) |  |  |
| 46 | `guard_socio_update` | sí | sí | TG (guard) |  |  |
| 47 | `guardar_mesa` | no |  | I-set |  |  |
| 48 | `impedir_borrar_profile_de_socio` | no | sí | — |  |  |
| 49 | `importar_deuda_nuvix` | sí |  | S | importar-deuda | categorías 'Vitalicio'/'Becado …'; día de débito 20 (+3 días) |
| 50 | `jugador_en_evento_financiero` | sí |  | U |  |  |
| 51 | `liberar_aviso_noticia` | sí |  | S | notifications |  |
| 52 | `log_categoria_precio_anterior` | no | sí | TG |  |  |
| 53 | `mover_jugador_division` | sí |  | U |  |  |
| 54 | `noticias_proteger_notificada_at` | no | sí | — |  |  |
| 55 | `pase_de_temporada` | sí |  | S | cron SQL `pase-de-temporada` |  |
| 56 | `reclamar_aviso_noticia` | sí |  | S | notifications |  |
| 57 | `reclamar_recordatorios_eventos` | sí |  | S | recordatorio-eventos (cron) | zona horaria America/Argentina/Buenos_Aires |
| 58 | `register_push_token` | sí |  | U |  |  |
| 59 | `registrar_intento_recupero` | no |  | I-set |  |  |
| 60 | `resumen_cobranzas_eventos` | sí |  | U |  |  |
| 61 | `resumen_egresos_evento` | sí |  | U |  |  |
| 62 | `set_updated_at` | no | sí | — |  |  |
| 63 | `socio_habilitado_deporte` | sí |  | U |  | categoría ILIKE 'becado%' |
| 64 | `sync_evento_financiero_division` | sí | sí | TG |  |  |
| 65 | `sync_profile_dni` | sí | sí | TG |  |  |
| 66 | `tenis_ahora` | no |  | — |  |  |
| 67 | `tenis_audiencia_novedades` | sí |  | S | tenis-gestion | deporte/punto 'tenis' |
| 68 | `tenis_aviso` | sí |  | U |  |  |
| 69 | `tenis_avisos_gestores_marcar` | sí |  | S | tenis-cron |  |
| 70 | `tenis_avisos_gestores_reclamar` | sí |  | S | tenis-cron |  |
| 71 | `tenis_avisos_gestores_tg_cancelada` | sí | sí | TG |  |  |
| 72 | `tenis_avisos_jugadores_encolar` | sí |  | U |  |  |
| 73 | `tenis_avisos_jugadores_marcar` | sí |  | S | tenis-cron |  |
| 74 | `tenis_avisos_jugadores_reclamar` | sí |  | S | tenis-cron |  |
| 75 | `tenis_avisos_jugadores_tg_cambio` | sí | sí | TG |  |  |
| 76 | `tenis_avisos_jugadores_tg_confirmada` | sí | sí | TG |  |  |
| 77 | `tenis_avisos_jugadores_tg_delete` | sí | sí | TG |  |  |
| 78 | `tenis_avisos_jugadores_tg_insert` | sí | sí | TG |  |  |
| 79 | `tenis_bloque_borrar` | sí |  | U |  |  |
| 80 | `tenis_bloque_guardar` | sí |  | U |  |  |
| 81 | `tenis_bloqueo_puntual` | sí |  | U |  |  |
| 82 | `tenis_bloqueo_puntual_editar` | sí |  | U |  |  |
| 83 | `tenis_bloques_dia` | sí |  | U |  |  |
| 84 | `tenis_buscar_jugadores` | sí |  | U |  | 'Cliente Gimnasio' |
| 85 | `tenis_cancelacion_tg` | no | sí | — |  |  |
| 86 | `tenis_canceladas_listar` | sí |  | U |  |  |
| 87 | `tenis_cancelado_por_tipo` | sí |  | U |  |  |
| 88 | `tenis_cancelar` | sí |  | U |  |  |
| 89 | `tenis_cancelar_varias` | sí |  | S | tenis-gestion |  |
| 90 | `tenis_cargo_jugador` | sí |  | U |  | deporte/punto 'tenis' |
| 91 | `tenis_checkin` | sí |  | U |  | deporte/punto 'tenis' |
| 92 | `tenis_cobro_ajuste_resolver` | sí |  | U |  |  |
| 93 | `tenis_cobro_ajuste_sincronizar` | sí |  | U |  |  |
| 94 | `tenis_cobro_marcar` | sí |  | U |  |  |
| 95 | `tenis_cobros_ajustes_pendientes` | sí |  | U |  |  |
| 96 | `tenis_cobros_ajustes_tg_jugador_quitado` | sí | sí | TG |  |  |
| 97 | `tenis_comprobante_resolver` | sí |  | S | tenis-gestion |  |
| 98 | `tenis_comprobantes_pendientes` | sí |  | U |  |  |
| 99 | `tenis_config_guardar` | sí |  | U |  |  |
| 100 | `tenis_config_json` | sí |  | U |  |  |
| 101 | `tenis_cotizar` | sí |  | U |  |  |
| 102 | `tenis_crear_reserva` | sí |  | U |  |  |
| 103 | `tenis_dias_vista` | sí |  | U |  |  |
| 104 | `tenis_disponibilidad` | sí |  | U |  |  |
| 105 | `tenis_disponibilidad_semana` | sí |  | U |  |  |
| 106 | `tenis_editar_reserva` | sí |  | U |  |  |
| 107 | `tenis_en_grilla` | no |  | — |  |  |
| 108 | `tenis_error` | no |  | — |  |  |
| 109 | `tenis_es_socio_activo` | sí |  | U |  | 'Cliente Gimnasio' |
| 110 | `tenis_extension` | sí |  | U |  |  |
| 111 | `tenis_grilla` | sí |  | U |  |  |
| 112 | `tenis_historial_registrar` | sí |  | U |  |  |
| 113 | `tenis_historial_snapshot` | sí |  | U |  |  |
| 114 | `tenis_historial_tg_jugador` | sí | sí | TG |  |  |
| 115 | `tenis_historial_tg_reserva` | sí | sí | TG |  |  |
| 116 | `tenis_horario_dia` | sí |  | U |  |  |
| 117 | `tenis_horario_json` | sí |  | U |  |  |
| 118 | `tenis_horarios_guardar` | sí |  | U |  | fecha ancla '2026-11-22' |
| 119 | `tenis_horarios_json` | sí |  | U |  |  |
| 120 | `tenis_hoy` | no |  | — |  |  |
| 121 | `tenis_infraccion_crear` | sí |  | U |  |  |
| 122 | `tenis_infraccion_perdonar` | sí |  | U |  |  |
| 123 | `tenis_infracciones_listar` | sí |  | U |  |  |
| 124 | `tenis_invitado_comprobante` | sí |  | S | tenis-invitados (público) |  |
| 125 | `tenis_invitado_confirmar` | sí |  | S | tenis-invitados (público) |  |
| 126 | `tenis_invitado_reservar` | sí |  | S | tenis-invitados (público) |  |
| 127 | `tenis_jugador_turno_seguido` | sí |  | U |  |  |
| 128 | `tenis_jugadores_corregir` | sí |  | U |  |  |
| 129 | `tenis_jugadores_sincronizar` | sí |  | U |  |  |
| 130 | `tenis_jugadores_tg_monto_cobrado` | no | sí | — |  |  |
| 131 | `tenis_local` | no |  | — |  | zona horaria America/Argentina/Buenos_Aires |
| 132 | `tenis_lock` | no |  | — |  |  |
| 133 | `tenis_mis_reservas` | sí |  | U |  |  |
| 134 | `tenis_nombre_perfil` | sí |  | U |  |  |
| 135 | `tenis_nombre_persona` | sí |  | U |  | texto 'Socio a designar' |
| 136 | `tenis_nombre_socio` | sí |  | U |  |  |
| 137 | `tenis_norm_comentario` | no |  | — |  |  |
| 138 | `tenis_norm_dni` | no |  | — |  |  |
| 139 | `tenis_novedad_borrar` | sí |  | U |  |  |
| 140 | `tenis_novedad_guardar` | sí |  | U |  |  |
| 141 | `tenis_novedad_marcar_enviada` | sí |  | S | tenis-gestion |  |
| 142 | `tenis_novedad_reclamar` | sí |  | S | tenis-gestion |  |
| 143 | `tenis_novedades_listar` | sí |  | U |  |  |
| 144 | `tenis_perfil_gestor` | sí |  | HR |  | deporte/punto 'tenis' |
| 145 | `tenis_perfil_staff` | sí |  | HR |  |  |
| 146 | `tenis_precio` | sí |  | U |  |  |
| 147 | `tenis_procesar` | sí |  | S | tenis-cron |  |
| 148 | `tenis_registrar_infraccion` | sí |  | U |  |  |
| 149 | `tenis_reporte` | sí |  | U |  |  |
| 150 | `tenis_reporte_modulos` | sí |  | U |  |  |
| 151 | `tenis_reserva_coincide` | sí |  | U |  |  |
| 152 | `tenis_reserva_historial` | sí |  | U |  |  |
| 153 | `tenis_reserva_item_staff` | sí |  | U |  |  |
| 154 | `tenis_reserva_resumen` | sí |  | U |  |  |
| 155 | `tenis_reservable` | sí |  | U |  |  |
| 156 | `tenis_reservar` | sí |  | U |  |  |
| 157 | `tenis_reservar_staff` | sí |  | U |  |  |
| 158 | `tenis_reservas_listar` | sí |  | U |  |  |
| 159 | `tenis_resolver_jugador` | sí |  | U |  |  |
| 160 | `tenis_resolver_persona` | sí |  | U |  |  |
| 161 | `tenis_socio_activo_por_dni` | sí |  | U |  |  |
| 162 | `tenis_suspender` | sí |  | U |  |  |
| 163 | `tenis_suspendido` | sí |  | U |  |  |
| 164 | `tenis_suspension_levantar` | sí |  | U |  |  |
| 165 | `tenis_tipo_reserva` | no |  | — |  |  |
| 166 | `tenis_ts` | no |  | — |  | zona horaria America/Argentina/Buenos_Aires |
| 167 | `tenis_validar_hueco` | sí |  | U |  |  |
| 168 | `tenis_validar_persona` | sí |  | U |  |  |
| 169 | `tenis_validar_turno` | sí |  | U |  |  |
| 170 | `tiene_acceso_deporte` | sí |  | HR |  |  |
| 171 | `tiene_acceso_division` | sí |  | HR |  |  |
| 172 | `tiene_rol_beneficios` | sí |  | HR |  |  |
| 173 | `trg_socio_servicios_asignar_division` | sí | sí | TG |  |  |
| 174 | `trg_socios_asignar_division` | sí | sí | TG |  |  |
| 175 | `tutor_menores_ids` | sí |  | HR (extra futuro: rol `tutor` fuera de la base) |  |  |
| 176 | `tutor_verificacion_consumir_intento` | sí |  | S (extra futuro: rol `tutor` fuera de la base) | registro-tutor (público, extra futuro) |  |

Total: 176 funciones, 150 SECURITY DEFINER (por estrategia: U 90, S 29, HR 13, TG (guard) 6, TG 12).

Funciones nuevas de este cambio: `get_club_id()`, `ctx()` (club, rol, roles, divisiones, deporte y puesto de la membresía activa en una lectura), `es_superadmin()`, `es_miembro_del_club_activo(uuid)`, `cambiar_club_activo(uuid)`, `mis_clubes()`, `club_tiene_modulo(text)`, `club_config_valor(text)`, `impedir_cambio_club_id()` (trigger genérico), `asignar_club_id_desde_padre()` (trigger genérico para tablas hijo), `guard_membresia_update()` (reemplaza al guard de roles de `profiles`), `crear_club(...)` (onboarding, sólo superadmin), `tokens_push_club(p_club_id, p_user_ids)` (sólo `service_role`: tokens cuya sesión tiene ese club activo y cuya persona tiene membresía activa en él, decisión 10) y `corregir_persona(...)` (sólo `plataforma-admin`: corrección auditada de nombre o DNI por soporte, decisión 8).

## Ajustes por las decisiones del 2026-11-28

La estrategia de la tabla de arriba no cambia; estas funciones cambian además de cuerpo por las decisiones de `design.md` §11:

| Función | Decisión | Ajuste |
|---|---|---|
| `get_rol`, `get_deporte_subcomision`, `tiene_acceso_division`, `tiene_acceso_deporte`, `deportes_del_usuario`, `es_gestor_tenis`, `tenis_perfil_gestor`, `get_socio_id` | 1 (identidad B) | leen la membresía activa (`ctx()`) en vez de `profiles`; `get_socio_id` busca `socios` por `(club_id, profile_id)` |
| `dependientes_menores_13_ids` | 1 | hereda el club de `get_socio_id()`: el titular del grupo familiar (`socios.cabecera_id`) ve a sus dependientes menores sólo en el club activo; la edad sale de `club_parametros.edad_menor_a_cargo`. Queda en la base: es como se maneja hoy a un menor sin rol `tutor` |
| `tutor_menores_ids` | 7 (`tutor` fuera de la base) | **extra futuro / fuera de la base**: el rol `tutor` no existe en la base, así que no hay llamador con ese rol y el helper devuelve vacío; se conserva con el filtro `tutores_menores.club_id = get_club_id()` para cuando el extra lo reintroduzca |
| `tutor_verificacion_consumir_intento` | 7 | **extra futuro / fuera de la base**: sólo la usa `registro-tutor`, que no se publica en la base; si se conserva, recibe `p_club_id` (estrategia S) como el resto |
| `es_menor_de_13` | 7 | pasa a `es_menor_a_cargo(fecha, club)` con `club_parametros.edad_menor_a_cargo`; la usa `dependientes_menores_13_ids` (titular), no el rol `tutor` |
| `register_push_token` | 10 (push del club activo) | guarda en `push_tokens.session_id` el `session_id` del JWT (el dispositivo que registra); el club activo del token se deriva de `sesiones_club`, sin columna `club_id` |
| `es_canchero`, `tenis_perfil_staff` | 4 (roles base) | sin rol `canchero`: "staff de tenis" = membresía activa con rol `lector` y puesto del módulo `tenis`, más subcomisión/admin como hoy |
| `tiene_rol_beneficios` | 4 | el rol `beneficios` es extra: devuelve falso en la base; el módulo `beneficios` lo gestiona el `admin` del club |
| `tenis_checkin`, `gimnasio_procesar_faltas` | 4 | escriben/leen `accesos.puesto_id` (puesto del lector) en vez de `accesos.punto = 'tenis' / 'gimnasio'` |
| `guard_profile_role_update` | 1 y 4 | los campos de rol salen de `profiles`: el guard pasa a `club_membresias` (`guard_membresia_update`), con los roles base, roles permitidos por módulo y `puesto_id` obligatorio para `lector` |
| `sync_profile_dni` | 1 y 8 | el DNI es de la persona: pasa de copiar `socios.dni` a `profiles.dni` a validar que coincidan; el club no puede cambiar el DNI de un socio vinculado a una persona (la corrección la hace la persona o soporte de plataforma) |
| `impedir_borrar_profile_de_socio` | 1 | el perfil global no se borra mientras tenga socio en algún club |
| `buscar_socios_por_nombre`, `tenis_nombre_perfil`, `tenis_nombre_socio`, `asignar_division_por_servicio`, `reclamar_recordatorios_eventos`, `resumen_cobranzas_eventos`, `evento_financiero_toca_mis_divisiones`, `evento_financiero_visible_subcomision`, `tenis_buscar_jugadores`, `tenis_avisos_gestores_tg_cancelada` | 1 | leen `profiles` (global): el rol/divisiones/deporte se toman de `club_membresias` del club que procesan |
| ninguna | 3 (lesiones) | ninguna de las 176 funciones lee o escribe `lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas` ni `grtp_etapas` (columnas "Lee"/"Escribe" de `inventario.md` §3): no hay funciones con acción "fuera de alcance (módulo lesiones no incluido todavía)". Los triggers `lesiones_updated_at` y `protocolos_updated_at` (`set_updated_at`) no cambian. |
| ninguna | 2 (términos de plataforma) | ninguna función toca `terminos_versiones` ni `terminos_aceptaciones` |
