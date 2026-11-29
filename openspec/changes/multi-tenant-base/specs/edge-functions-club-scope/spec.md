# Delta spec: edge-functions-club-scope

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §3.

## ADDED Requirements

### Requirement: Resolución del club en cada Edge Function

Cada una de las 21 Edge Functions (`actualizar-mi-mail`, `admin-socios`, `admin-usuarios`, `aviso-inactividad-gimnasio`, `gimnasio-turnos`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos`, `importar-deuda`, `importar-servicios`, `importar-socios`, `login-dni`, `notifications`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `registro-tutor` (extra a futuro: no se despliega en la base), `socios-pagos`, `socios-qr`, `tenis-cron`, `tenis-gestion`, `tenis-invitados`) MUST resolver el club antes de tocar la base, por la vía de `design.md` §3.1: JWT del usuario (club activo de esa sesión validado contra su membresía), iteración de clubes (cron), slug del club (flujos públicos), token de la fila o metadata verificada del webhook. `login-dni` y `actualizar-mi-mail` actúan sobre la persona global y no resuelven club.

#### Scenario: Usuario pide datos de otro club
- **WHEN** una secretaria del club A llama a `admin-socios` con el id de un socio del club B
- **THEN** la función responde no encontrado y no modifica nada

#### Scenario: Flujo público con slug
- **WHEN** un invitado abre la grilla de tenis con el slug del club A
- **THEN** `tenis-invitados` muestra sólo canchas y reservas del club A

#### Scenario: Token de otro club
- **WHEN** un invitado confirma una reserva con un token cuya reserva es del club B usando la URL del club A
- **THEN** la confirmación se rechaza

### Requirement: Cliente acotado por club

Las Edge Functions MUST acceder a tablas con `club_id` y a RPC con `p_club_id` sólo a través de `scoped(ctx)` de `_shared/club-scope.ts`, que agrega el filtro `club_id` en lecturas, actualizaciones y borrados, lo inserta en altas y lo pasa a las RPC. Los accesos globales (Auth admin, rate limits, catálogos de plataforma) MUST pasar por la lista blanca `plataforma`; los tokens de push, por `tokens_push_club()`.

#### Scenario: Consulta por número de socio
- **WHEN** `importar-servicios` busca socios por `numero_socio`
- **THEN** la consulta incluye `club_id = <club del JWT>` y no matchea socios de otros clubes

### Requirement: Push del club activo del dispositivo

Toda Edge Function que envía push (`notifications`, `recordatorio-debito`, `recordatorio-deuda`, `recordatorio-eventos`, `aviso-inactividad-gimnasio`, `gimnasio-turnos-admin`, `gimnasio-turnos-fijos`, `socios-pagos` y las de tenis por `_shared/tenisNotificar.ts`) MUST obtener los tokens sólo con `tokens_push_club(club, destinatarios)`, que devuelve los tokens de sesiones con ese club activo y membresía activa, y MUST NOT leer `push_tokens` por usuario.

#### Scenario: Recordatorio con destinatario en otro club activo
- **WHEN** `recordatorio-eventos` del club A avisa a una persona cuyo único dispositivo tiene el club B activo
- **THEN** no se envía el push a ese dispositivo

### Requirement: Altas y ediciones de club sin tocar datos globales

`admin-socios`, `admin-usuarios` e `importar-socios` MUST NOT modificar `profiles.nombre` ni `profiles.dni` de una persona existente. Las diferencias entre el padrón y los datos de la persona MUST informarse en el reporte del importador y MUST NOT aplicarse.

#### Scenario: Padrón con DNI de una persona y otro nombre
- **WHEN** `importar-socios` procesa una fila con el DNI de una persona existente y un nombre distinto
- **THEN** crea o actualiza sólo la membresía y el socio del club, deja el nombre de la persona igual y lista la diferencia en el reporte

### Requirement: Chequeo estático en CI

El repositorio MUST tener un chequeo (`scripts/check-club-scope.ts`) que falle si una Edge Function importa el cliente `service_role` crudo o consulta tablas/RPC fuera de `scoped()` o de la lista blanca, y que verifique contra la base local que las listas de tablas y RPC con club están completas.

#### Scenario: Consulta sin filtro
- **WHEN** un cambio agrega `admin.from('socios')` directo en una Edge Function
- **THEN** el chequeo falla en CI

### Requirement: Crons por club

Los crons MUST procesar cada club activo con el módulo requerido por separado, con su zona horaria y sus parámetros, sin que el error de un club frene a los demás, y sin mezclar destinatarios de clubes distintos en un mismo envío.

#### Scenario: Recordatorio de eventos con dos clubes
- **WHEN** el club A y el club B tienen sesiones a la misma hora
- **THEN** `recordatorio-eventos` agrupa por club y sesión, y ningún push mezcla divisiones de ambos

#### Scenario: Día de aviso de deuda distinto
- **WHEN** el club A tiene `dia_aviso_deuda = 22` y el club B `= 10`
- **THEN** `recordatorio-deuda` envía a cada club sólo en su día, según su zona horaria

### Requirement: Escáner de carnets del club

`socios-qr` MUST validar un carnet sólo contra socios del club del lector, con la regla del puesto de acceso del lector (`puestos_acceso`) y no con una regla por rol.

#### Scenario: Carnet de otro club
- **WHEN** un lector del club A escanea un carnet válido del club B
- **THEN** el acceso se deniega como carnet no encontrado (o "carnet de otro club" si el QR trae el club)

### Requirement: Pagos por club

`socios-pagos` MUST usar el token de Mercado Pago del club del pago y MUST derivar el club del webhook desde `external_reference` verificado contra `pagos_socios`.

#### Scenario: Webhook con referencia de otro club
- **WHEN** llega un webhook cuyo `external_reference` no corresponde a un pago del club indicado
- **THEN** la función no acredita nada
