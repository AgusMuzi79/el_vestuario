# Delta spec: identidad-multi-club

> Capability nueva del cambio `multi-tenant-base`. **Decisión pendiente del usuario** entre las alternativas A (una cuenta por club), B (identidad global + membresías) y C (híbrido) de `../../design.md` §5. Este spec fija sólo lo que tienen que cumplir las tres; los requisitos específicos se agregan al decidir.

## ADDED Requirements

### Requirement: Fuente única del club del usuario

El club del usuario MUST resolverse sólo con `get_club_id()` en SQL y con `resolveClubFromUser()` en Edge Functions, de modo que cambiar de alternativa de identidad toque únicamente esas dos piezas y sus dependencias listadas en `design.md` §5.4.

#### Scenario: Cambio de alternativa
- **WHEN** se pasa de la forma A/C a la forma B
- **THEN** las políticas RLS y las Edge Functions no cambian de texto; cambian `get_club_id()`, `get_rol()`, los helpers de rol y `resolveClubFromUser()`

### Requirement: Login por DNI sin ambigüedad

`login-dni` MUST resolver una sola cuenta por intento: con A, a partir del DNI y del club indicado en el pedido; con B o C, a partir del DNI de la persona y luego el club activo. MUST NOT revelar en qué clubes está registrado un DNI a quien no se autenticó.

#### Scenario: Mismo DNI en dos clubes
- **WHEN** una persona con el mismo DNI está en los clubes A y B e inicia sesión
- **THEN** entra a una sola cuenta o club activo, sin error por resultados múltiples

#### Scenario: DNI ajeno
- **WHEN** alguien sin sesión prueba un DNI
- **THEN** la respuesta no indica cuántos ni cuáles clubes tienen ese DNI

### Requirement: Mails sintéticos sin colisión

Los mails sintéticos MUST ser únicos entre clubes: con A incluyen el slug del club (`socio-<slug>-<numero>@<dominio>`); con B o C se generan por persona.

#### Scenario: Mismo número en dos clubes
- **WHEN** los clubes A y B importan cada uno el socio `0001` sin mail
- **THEN** las dos cuentas reciben mails sintéticos distintos

### Requirement: Datos personales por club

El rol, los roles, las divisiones, el deporte, el carnet (secreto TOTP) y los vínculos de tutor MUST valer sólo dentro del club al que pertenecen.

#### Scenario: Entrenador en A, socio en B
- **WHEN** una persona es entrenador en el club A y socia en el club B
- **THEN** con el club A activo actúa como entrenador sólo sobre divisiones de A, y con el club B activo ve sólo su carnet y datos de socio de B

#### Scenario: Tutor con menores en dos clubes
- **WHEN** un tutor tiene un menor en el club A y otro en el club B
- **THEN** con cada club activo ve sólo al menor de ese club

### Requirement: Push con club

Cuando una misma persona o dispositivo puede recibir notificaciones de más de un club (alternativas B y C), cada push MUST llevar el `club_id` y abrir la app en ese club.

#### Scenario: Push de otro club
- **WHEN** llega un push del club B mientras el club activo es A
- **THEN** al tocarlo la app cambia al club B antes de mostrar el contenido
