# Delta spec: onboarding-club

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §6.

## ADDED Requirements

### Requirement: Super-admin de plataforma

El sistema SHALL tener super-admins en `plataforma_admins`, fuera de `profiles.roles` y de la RLS de los clubes. Un super-admin MUST operar sólo por la Edge Function `plataforma-admin`, y cada acción MUST quedar en `plataforma_auditoria`.

#### Scenario: Super-admin y datos de un club
- **WHEN** un super-admin consulta con su sesión una tabla de negocio
- **THEN** no ve filas de ningún club (la restrictiva no tiene excepción para él)

#### Scenario: Admin de club no se vuelve super-admin
- **WHEN** un admin de club intenta darse privilegios de plataforma
- **THEN** no hay rol en `profiles` que lo permita y `plataforma_admins` no tiene políticas de escritura

### Requirement: Alta de club

`crear_club(...)` MUST crear en una transacción la fila de `clubs`, `club_parametros` con defaults, `club_branding`, `club_deportes`, `club_modulos`, las filas singleton de los módulos elegidos (`gimnasio_config`, `division_automatica_config`, `tenis_config`, `tenis_horarios`, `tenis_canchas`), los catálogos iniciales (categorías con sus flags, servicios con deporte y tipo) y `club_contadores`. MUST ser invocable sólo con `service_role` desde `plataforma-admin`.

#### Scenario: Club nuevo con tenis
- **WHEN** el super-admin crea un club con el módulo `tenis` y 4 canchas
- **THEN** el club queda con `tenis_config`, 7 filas de `tenis_horarios` y 4 `tenis_canchas` propias

#### Scenario: Falla parcial
- **WHEN** falla cualquier paso del alta
- **THEN** no queda ninguna fila del club (rollback)

### Requirement: Primer admin del club

El alta MUST invitar por mail al primer admin del club y crear su cuenta o membresía según la alternativa de identidad elegida (`design.md` §5).

#### Scenario: Invitación
- **WHEN** se crea un club con el mail del primer admin
- **THEN** esa persona recibe una invitación y, al aceptarla, entra como `admin` sólo de ese club

### Requirement: Carga de padrón genérica

El importador de socios MUST aceptar una plantilla CSV genérica (`numero_socio` opcional, `dni`, `apellido`, `nombre`, `fecha_nacimiento`, `sexo`, `email`, `telefono`, `categoria`, `dni_titular_grupo`, `servicios`) con vista previa y reporte, y MUST elegir el parser por `clubs.config.integraciones.padron` (`generico` o `nuvix`).

#### Scenario: Club sin NUVIX
- **WHEN** un club con integración `generico` sube la plantilla CSV
- **THEN** la vista previa muestra altas y cambios dentro de ese club, numerando con su contador los socios sin número

#### Scenario: Club con NUVIX
- **WHEN** un club con integración `nuvix` sube el padrón NUVIX
- **THEN** se usa el parser NUVIX existente acotado al club

### Requirement: Auto-registro con aprobación

Si el club lo habilita (`clubs.config.auto_registro`), una persona MUST poder pedir el alta como socio desde un flujo público con el slug del club, y la solicitud MUST quedar pendiente hasta que secretaría o admin del club la apruebe.

#### Scenario: Solicitud aprobada
- **WHEN** secretaría aprueba una solicitud de alta
- **THEN** se crean el socio y su cuenta en ese club con el mismo código que usa el importador

#### Scenario: Club sin auto-registro
- **WHEN** alguien pide el alta en un club con `auto_registro` deshabilitado
- **THEN** la Edge Function rechaza el pedido

### Requirement: Clubes demo

El seed local MUST crear dos clubes (`demo` y `demo-b`) con datos ficticios, usados por la suite de aislamiento. Ningún club demo MUST contener datos reales.

#### Scenario: Reset local
- **WHEN** se corre `supabase db reset`
- **THEN** existen los clubes `demo` y `demo-b` con un usuario por rol cada uno
