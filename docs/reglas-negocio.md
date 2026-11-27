# Reglas de negocio

Reglas vigentes en el código de El Vestuario (base heredada, pre multi-tenant). Cada regla cita dónde vive. Las funciones SQL están en `supabase/migrations/00000000000000_baseline.sql`; las Edge Functions, en `supabase/functions/`.

**Convención:** ⚙️ = valor propio del club fijo hoy en código/SQL → pasa a config por club en multi-tenant.

## 1. Socios, deuda y semáforo

| Regla | Dónde |
|---|---|
| Estados del socio: `pendiente`, `activo`, `moroso`, `inactivo`. | CHECK `socios_estado_check` |
| Semáforo de morosidad: `verde` (0 meses impagos), `amarillo` (1), `rojo` (2 o más), `exento`. Se recalcula al importar el reporte de deuda, sólo para socios `activo` o `pendiente`. | `importar_deuda_nuvix()` |
| Meses impagos = períodos distintos con saldo vencido; no cuentan los comprobantes de concepto `reg_cesantes`. | `importar_deuda_nuvix()` |
| ⚙️ Exento por **nombre de categoría**: `Vitalicio`, `Becado Rugby`, `Becado Hockey`, `Becado Tenis`. En multi-tenant: flag `exenta` en `categorias_socio`. | `importar_deuda_nuvix()` |
| Débito automático aún no cobrado: antes del corte del débito, la cuota del mes de socios con `cobro_con_tarjeta` pasa de vencida a "a vencer". ⚙️ Corte = fecha de débito del mes (`fechas_debito_automatico`) + 3 días; sin fecha cargada, día 20. | `importar_deuda_nuvix()` |
| La deuda llega de un reporte externo (integración NUVIX); el importador reemplaza la importación de la misma fecha de corte. | `importar-deuda`, `_shared/parse-deuda-nuvix.ts` |
| ⚙️ Aviso push de deuda el día 22 a semáforo amarillo y rojo, una vez por mes (reserva atómica), sólo si el último reporte está fresco. Un menor nunca recibe el aviso a su nombre: va al titular y a sus tutores. | `_shared/recordatorio-deuda.ts` (`DIA_AVISO_DEUDA`), `recordatorio-deuda` |
| El socio sólo puede pasar una cuota de `pendiente` a `en_revision` (declarar comprobante); nunca cambia monto, período ni socio. Secretaría y admin, todo. | trigger `guard_cuota_update()` |
| Pago de cuota interino: transferencia al alias del club y comprobante a Secretaría por WhatsApp. | `app/app/(socio)/cuotas.tsx`, `CLUB_CONFIG.pagos` / `CLUB_CONFIG.contacto` |
| Un `profiles` con fila de socio no se puede borrar. | trigger `impedir_borrar_profile_de_socio()` |

## 2. Carnet QR y control de acceso

| Regla | Dónde |
|---|---|
| Carnet con código TOTP RFC 6238: paso de 60 s, se acepta ±1 paso de deriva. El secreto vive en `socios_secrets` (sólo service role). | `_shared/totp.ts`, `socios-qr` |
| Cada paso TOTP se puede usar una sola vez (evita reusar una captura). | `consumir_paso_totp()` |
| Un socio `inactivo` es rechazado en la puerta. | `_shared/estado-acceso.ts` |
| Gate de servicio según quién escanea: `porteria` (Gimnasio) exige un servicio activo con "gimnasio" en el nombre, salvo categoría ⚙️ `Cliente Gimnasio`; `pileta` exige servicio con "pileta". `canchero` y `buffet` no exigen servicio. | `socios-qr/servicio-por-rol.ts` |
| Cada escaneo queda registrado en `accesos` (con punto de acceso y motivo de rechazo). | `socios-qr` |
| El titular de grupo familiar ve el carnet de sus dependientes menores de 13 (`socios.cabecera_id`). | `dependientes_menores_13_ids()` |

## 3. Familiar / tutor de menores

| Regla | Dónde |
|---|---|
| ⚙️ Menor = menos de 13 años. | `es_menor_de_13()` |
| El tutor se registra solo desde la pantalla de acceso restringido del menor, con un código que llega al mail que el club tiene del menor. Código válido 15 min, máximo 3 solicitudes por hora y 5 intentos. | `registro-tutor` |
| El tutor ve los datos del menor en sólo lectura y recibe sus pushes (noticias, división, deuda, débito). | `tutor_menores_ids()`, policies de `tutor` |

## 4. Divisiones y jugadores

| Regla | Dónde |
|---|---|
| Edad de temporada = año − año de nacimiento. Cada división tiene `edad_min`/`edad_max`, `linea`, `rama`, `siguiente_division_id` y `recibe_adultos`. | tabla `divisiones` |
| Pase de temporada: mueve al jugador a la división activa del mismo deporte y rama que cubre su edad, prefiriendo la misma línea; si no hay, usa `siguiente_division_id`. El historial queda en la división vieja. | `pase_de_temporada()`, `_mover_jugador_division()` |
| Mover un jugador: admin; subcomisión dentro de su deporte; coordinador desde sus divisiones. | `mover_jugador_division()` |
| Asignación automática de división por servicio + año de nacimiento, apagable (`division_automatica_config.activa`). ⚙️ Mapea el servicio al deporte por nombre. | `asignar_division_por_servicio()`, `_deporte_de_servicio()` |
| Habilitado para un deporte = servicio activo cuyo nombre contiene el deporte, o categoría ⚙️ `Becado <deporte>`. Lo usan la Agenda y los recordatorios. | `socio_habilitado_deporte()` |
| Sólo admin crea y edita divisiones. | policies de `divisiones` (test `supabase/tests/divisiones_solo_admin.sql`) |
| ⚙️ Deportes fijos `rugby`, `hockey`, `tenis` (CHECK en base y `CLUB_CONFIG.deportes`). | `app/config/club.ts` |

## 5. Calendario, asistencia y avisos

| Regla | Dónde |
|---|---|
| Tipos de evento: `entrenamiento`, `partido`, `actividad`; una actividad exige título. | CHECK `eventos_tipo_check`, `eventos_titulo_actividad_check` |
| Las actividades no tienen toma de asistencia y no cuentan para el % de asistencia ni para la alerta de faltas. | `app/lib/tipoEvento.ts` |
| Alerta al coordinador al llegar a 4 ausencias **consecutivas**. | `app/lib/ausenciasConsecutivas.ts` (`TOPE_AUSENCIAS`), `notifications` |
| Recordatorio push 30 min antes de entrenamientos y actividades con hora (no partidos), ⚙️ hora de Argentina. Va a jugadores habilitados, sus tutores y entrenadores/colaboradores asignados; un push por persona aunque la sesión esté en varias divisiones. Cambiar fecha u hora rearma el aviso. | `reclamar_recordatorios_eventos()`, `eventos_rearmar_recordatorio()`, `_shared/recordatorio-eventos.ts` |
| Agenda del socio: próximos 7 días de sus divisiones (más reservas). | `app/lib/agenda.ts` (`DIAS_AGENDA`), `agenda_socio()` |
| Noticias con audiencia `todos` o `cuerpo_tecnico`. Secretaría y Buffet publican sólo a `todos`. | CHECK `noticias_audiencia_check`, policies `noticias_insert_*` |

## 6. Eventos financieros (Club completo)

| Regla | Dónde |
|---|---|
| Tipos: `recaudacion` (la crea Subcomisión), `viaje` y `tercer_tiempo` (los crea el Manager). | policies de `eventos_financieros` |
| Un evento puede tener varias divisiones; sin divisiones = todo el club. Se crea vía RPC. | `crear_evento_financiero()`, tabla `eventos_financieros_divisiones` |
| El Manager sólo puede cerrar sus eventos (activo → cerrado), no editarlos. | trigger `guard_evento_financiero_update()` |
| Cada Manager cobra sólo a los jugadores de sus divisiones incluidas en el evento. | `jugador_en_evento_financiero()`, policies de `cobranzas` |
| Egresos por evento y balance (cobrado / egresos / neto). | `resumen_egresos_evento()`, `egreso_evento_editable_por_*()` |

## 7. Usuarios y roles

| Regla | Dónde |
|---|---|
| Subcomisión sólo pone o quita roles de staff (`coordinador`, `entrenador`, `colaborador`, `manager`, `subcomision`) y no modifica cuentas admin. Sólo admin asigna `deporte`. | trigger `guard_profile_role_update()` |
| `beneficios` es rol sólo web: habilita por estar en `roles[]`; la app lo ignora. | `tiene_rol_beneficios()`, `app/lib/rolMovil.ts` |
| Recupero de contraseña por DNI o mail sin revelar si la cuenta existe, con límite de intentos. | `login-dni`, `registrar_intento_recupero()` |

## 8. Módulo tenis (opcional)

Parámetros editables por la gestora en `tenis_config` (defaults del esquema; cada club los ajusta):

| Regla | Dónde |
|---|---|
| Gestora = admin, o subcomisión con `deporte = 'tenis'`. | `es_gestor_tenis()` |
| Módulo de 30 min; singles 60 min, dobles 90 min; inicio real 5 min después. | `tenis_config` (`modulo_min`, `singles_min`, `dobles_min`, `margen_inicio_min`) |
| Límites por titular: reservas por día (`max_reservas_dia`), activas (`max_activas`), anticipación (`anticipacion_dias`), vista (`dias_vista`), cancelación (`cancelacion_horas`). | `tenis_config` |
| Horario por día de la semana. | `tenis_horarios`, `tenis_horario_dia()` |
| No se puede dejar un hueco menor a un turno de singles entre reservas, salvo reservas del mismo día. | `tenis_validar_hueco()` |
| Precio por jugador: socio / no socio × singles / dobles. Con servicio de tenis o beca, el primer turno del día es gratis y el siguiente se paga como socio. | `tenis_precio()`, `tenis_cargo_jugador()` |
| Con `bloquear_morosos`, un socio en semáforo rojo no puede reservar ni jugar. Un suspendido tampoco. | `tenis_validar_persona()` |
| No-show: infracción; la primera queda como advertencia (perdonada). La suspensión la decide la gestora. | `tenis_registrar_infraccion()`, `tenis_suspender()` |
| Invitados no socios reservan por la web pública: confirman por mail y suben comprobante hasta `comprobante_horas_antes`. | `tenis-invitados`, `web/app/tenis/` |
| No se pueden jugar dos turnos seguidos (que el staff quede exento: a verificar). | `tenis_jugador_turno_seguido()` |
| Aviso a la gestora si un socio cancela con menos de `aviso_cancelacion_horas`. | `tenis_avisos_gestores_*()` |

## 9. Módulo gimnasio (opcional)

| Regla | Dónde |
|---|---|
| Turnero con parámetros en `gimnasio_config` (cupos informativos o bloqueantes, ventana, anticipación, % de cupo para turnos fijos, faltas para aviso y baja, tolerancia). Hoy apagado en la app. | `gimnasio_config`, `FEATURES.turneroGimnasio` en `app/constants/features.ts` |
| ⚙️ Aviso de inactividad a socios con servicio de gimnasio sin ingresos hace más de 20 días. | `aviso-inactividad-gimnasio` (`DIAS_INACTIVIDAD`) |
| Cliente Gimnasio: no socio, sólo carnet y turnero. | rol `cliente_gimnasio` |

## 10. Beneficios (opcional)

| Regla | Dónde |
|---|---|
| Comercios adheridos con descuento, rubro, condiciones, vigencia y contactos; se validan mostrando el carnet. | tabla `beneficios`, `app/lib/beneficios.ts` |
| Los carga el rol `beneficios` desde el panel web. | `web/app/(beneficios)/` |

## A revisar

- **Exento y becas por nombre de categoría** (`Vitalicio`, `Becado %`, `Cliente Gimnasio`): pasar a flags en la tabla.
- **Servicio → deporte por nombre** (`ILIKE '%deporte%'`): frágil; pasar a FK.
- **Defaults de precios de `tenis_config`**: pueden ser precios del club de origen; el seed usa otros.
- **Módulo lesiones** (`FEATURES.lesiones = false`, escala 1 a 5): decidir si se mantiene.
- **Día 22 y corte del débito**: regla de cobranza propia del club de origen.
- **Cobranzas de staff sin integración de pago** (registro manual de estado, monto y forma de pago): confirmar para el plan Club completo.
- **Resultados sólo para divisiones juveniles en adelante**: regla heredada de los specs, a verificar en código.
- **Flujo de solicitud de baja in-app** (`solicitudes_baja`): dormido; hoy la baja se pide por la página pública `eliminar-cuenta`.
- **Integración NUVIX** (padrón, servicios, deuda): específica del sistema contable de un club; definir importadores genéricos.
