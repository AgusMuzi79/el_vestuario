# Delta spec: identidad-multi-club

> Capability nueva del cambio `multi-tenant-base`. **Decisión: alternativa B** (identidad global + membresías por club, 2026-11-28). Diseño en `../../design.md` §2.1, §2.2 y §5.

## ADDED Requirements

### Requirement: Persona global y membresías por club

Cada persona MUST tener un único usuario de Auth y un único `profiles` global, sin `club_id`, con el DNI único en toda la plataforma. Lo que depende del club (rol, roles, divisiones, deporte, puesto de acceso, estado) MUST vivir en `club_membresias`, con a lo sumo una membresía por persona y club. Una persona MUST tener a lo sumo un socio (y un carnet) por club.

#### Scenario: Misma persona en dos clubes
- **WHEN** una persona con un DNI ya registrado en el club A es dada de alta en el club B
- **THEN** se crea una membresía en el club B para el mismo usuario y el mismo `profiles`, sin crear otra cuenta

#### Scenario: Segunda membresía en el mismo club
- **WHEN** se intenta crear una segunda membresía de la misma persona en el mismo club
- **THEN** la unicidad `(user_id, club_id)` la rechaza

### Requirement: Club activo por sesión

El club del llamador MUST resolverse sólo con `get_club_id()` en SQL y con `resolveClubFromUser()` en Edge Functions, a partir del club activo de **la sesión** (`sesiones_club` por `session_id` del JWT), y MUST valer sólo si la persona tiene una membresía activa en ese club y el club está activo. Cambiar de club MUST hacerse con `cambiar_club_activo()` sin volver a iniciar sesión.

#### Scenario: Cambio de club desde Mi perfil
- **WHEN** una persona con membresías en A y B elige B en el selector de club
- **THEN** la sentencia siguiente de esa sesión ve sólo datos de B, sin re-login ni refresco del token

#### Scenario: Dos dispositivos con clubes distintos
- **WHEN** la misma persona tiene la app con el club A activo y la web con el club B activo
- **THEN** cada sesión sigue operando sobre su propio club y un insert en la web queda en B

#### Scenario: Cambio a un club sin membresía
- **WHEN** una persona llama a `cambiar_club_activo()` con un club donde no tiene membresía activa
- **THEN** la llamada falla y el club activo no cambia

### Requirement: Revocación inmediata de una membresía

Desactivar una membresía o un club MUST cortar el acceso a ese club en la sentencia siguiente de todas las sesiones de la persona, sin esperar a que venza un token.

#### Scenario: Baja de la membresía
- **WHEN** secretaría del club A desactiva la membresía de una persona que tiene una sesión abierta con A activo
- **THEN** la siguiente consulta de esa sesión no obtiene filas de A, y la persona conserva el acceso a sus otros clubes

### Requirement: Cada club aislado para una persona en varios clubes

El rol, las divisiones, el deporte, el carnet (secreto TOTP) y los vínculos de tutor MUST valer sólo dentro del club al que pertenecen, y el staff de un club MUST ver de una persona sólo lo que corresponde a su club, sin poder saber en qué otros clubes está.

#### Scenario: Entrenador en A, socio en B
- **WHEN** una persona es entrenador en el club A y socia en el club B
- **THEN** con el club A activo actúa como entrenador sólo sobre divisiones de A, y con el club B activo ve sólo su carnet y datos de socio de B

#### Scenario: Staff de otro club
- **WHEN** secretaría del club A consulta `profiles`
- **THEN** ve sólo personas con membresía (actual o pasada) en A, y ninguna fila de una persona que sólo es miembro de B

#### Scenario: Staff edita la membresía, no la persona
- **WHEN** la subcomisión del club A cambia los roles de una persona
- **THEN** se modifica su membresía en A; su perfil global y su membresía en B no cambian

### Requirement: Login por DNI sin club

`login-dni` MUST identificar a la persona sólo por su DNI (sin club en el pedido) y MUST NOT revelar en cuántos ni en qué clubes está. Después del login el club activo MUST fijarse así: el club de la URL o del link si la persona es miembro; si no, el último club usado si sigue vigente; si no, la única membresía; si no, un selector.

#### Scenario: Una sola membresía
- **WHEN** una persona con una única membresía activa inicia sesión con su DNI
- **THEN** entra directamente a ese club

#### Scenario: Varias membresías
- **WHEN** una persona con membresías en A y B inicia sesión sin link de club y su último club fue B
- **THEN** entra con B activo y puede cambiar a A desde Mi perfil

#### Scenario: DNI ajeno
- **WHEN** alguien sin sesión prueba un DNI
- **THEN** la respuesta no indica cuántos ni cuáles clubes tienen ese DNI

### Requirement: Mails sintéticos por persona

Los mails sintéticos MUST tener la forma `u-<uuid>@<dominio de plataforma>`, uno por persona, independientes del número de socio y del club.

#### Scenario: Mismo número en dos clubes
- **WHEN** los clubes A y B importan cada uno un socio `0001` sin mail, que son personas distintas
- **THEN** las dos personas reciben mails sintéticos distintos

### Requirement: Altas que reutilizan a la persona

`importar-socios`, `admin-usuarios` y el alta del primer admin MUST reutilizar a la persona existente (por DNI, o por mail en staff) y crear sólo la membresía (y el socio, si corresponde) en el club, sin modificar su usuario de Auth, su mail ni sus datos globales. El reporte del importador MUST NOT distinguir personas nuevas de existentes.

#### Scenario: Importar un socio que ya es persona
- **WHEN** el club B importa un padrón con un DNI que ya es socio del club A
- **THEN** se crean la membresía `socio` y el socio en B, la persona conserva su contraseña y su mail, y el reporte de B no menciona al club A

### Requirement: Tutor en dos clubes

Un tutor MUST ser una persona global con membresía `tutor` en cada club donde tiene menores, y `tutor_menores_ids()` MUST devolver sólo los menores del club activo.

#### Scenario: Tutor con menores en dos clubes
- **WHEN** un tutor tiene un menor en el club A y otro en el club B
- **THEN** con cada club activo ve sólo al menor de ese club

#### Scenario: Registro de tutor ya registrado
- **WHEN** una persona que ya es tutora en A se registra como tutora de un menor de B desde la URL de B
- **THEN** se le pide iniciar sesión con su cuenta y se le agrega la membresía `tutor` en B, sin crear credenciales nuevas

### Requirement: Push ruteado por club

Los tokens de push MUST ser por persona y dispositivo; cada push MUST llevar el `club_id` del club que lo origina y MUST enviarse sólo a personas con membresía activa en ese club. Al abrir un push de otro club, la app MUST cambiar a ese club antes de mostrar el contenido.

#### Scenario: Push de otro club
- **WHEN** llega un push del club B mientras el club activo es A
- **THEN** al tocarlo la app cambia al club B y después muestra el contenido

#### Scenario: Push tras la baja
- **WHEN** una persona tiene la membresía de B desactivada y B envía una noticia
- **THEN** esa persona no recibe el push de B

### Requirement: Super-admin independiente de las membresías

El super-admin de plataforma MUST seguir definido por `plataforma_admins`, sin depender de ninguna membresía, y una membresía MUST NOT poder otorgar privilegios de plataforma.

#### Scenario: Admin de club con membresía en varios clubes
- **WHEN** una persona es `admin` en los clubes A y B
- **THEN** no tiene acceso a `plataforma-admin` salvo que esté en `plataforma_admins`
