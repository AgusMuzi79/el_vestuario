# Delta spec: onboarding-club

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §6 (incluye §6.5, URL por club). El auto-registro de socios está fuera de alcance (change posterior).

## ADDED Requirements

### Requirement: Super-admin de plataforma

El sistema SHALL tener super-admins en `plataforma_admins`, fuera de `profiles.roles` y de la RLS de los clubes. Un super-admin MUST operar sólo por la Edge Function `plataforma-admin`, y cada acción MUST quedar en `plataforma_auditoria`.

#### Scenario: Super-admin y datos de un club
- **WHEN** un super-admin consulta con su sesión una tabla de negocio
- **THEN** no ve filas de ningún club (la restrictiva no tiene excepción para él)

#### Scenario: Corrección de datos de una persona por soporte
- **WHEN** un super-admin corrige el nombre o el DNI de una persona con la acción `corregir-persona` de `plataforma-admin`
- **THEN** el cambio queda en `plataforma_auditoria` con actor, persona y valores anterior y nuevo

#### Scenario: Admin de club no se vuelve super-admin
- **WHEN** un admin de club intenta darse privilegios de plataforma
- **THEN** no hay rol de membresía que lo permita y `plataforma_admins` no tiene políticas de escritura

### Requirement: Alta de club

`crear_club(...)` MUST crear en una transacción la fila de `clubs`, `club_parametros` con defaults, `club_branding`, `club_deportes`, `club_modulos`, las filas singleton de los módulos elegidos (`gimnasio_config`, `division_automatica_config`, `tenis_config`, `tenis_horarios`, `tenis_canchas`), los catálogos iniciales (categorías con sus flags, servicios con deporte y tipo) y `club_contadores`. MUST ser invocable sólo con `service_role` desde `plataforma-admin`.

#### Scenario: Club nuevo con tenis
- **WHEN** el super-admin crea un club con el módulo `tenis` y 4 canchas
- **THEN** el club queda con `tenis_config`, 7 filas de `tenis_horarios` y 4 `tenis_canchas` propias

#### Scenario: Falla parcial
- **WHEN** falla cualquier paso del alta
- **THEN** no queda ninguna fila del club (rollback)

### Requirement: Primer admin del club

El alta MUST dar al primer admin una membresía `admin` del club: si la persona ya existe (por mail o DNI) se le agrega la membresía; si no, se la invita por mail y se crean su usuario, su perfil global y la membresía (identidad B, `design.md` §5).

#### Scenario: Invitación a una persona nueva
- **WHEN** se crea un club con el mail de una persona que no existe en la plataforma
- **THEN** esa persona recibe una invitación y, al aceptarla, entra como `admin` sólo de ese club

#### Scenario: Primer admin que ya es miembro de otro club
- **WHEN** se crea un club con el mail de una persona que ya es socia de otro club
- **THEN** se le agrega la membresía `admin` del club nuevo, conserva su cuenta y ve el club nuevo en su selector de clubes

### Requirement: Carga de padrón genérica

El importador de socios MUST aceptar una plantilla CSV genérica (`numero_socio` opcional, `dni`, `apellido`, `nombre`, `fecha_nacimiento`, `sexo`, `email`, `telefono`, `categoria`, `dni_titular_grupo`, `servicios`) con vista previa y reporte, y MUST elegir el parser por `clubs.config.integraciones.padron` (`generico` o `nuvix`). Es la única vía de carga del padrón en este cambio: el auto-registro de socios queda fuera de alcance (change posterior).

#### Scenario: Club sin NUVIX
- **WHEN** un club con integración `generico` sube la plantilla CSV
- **THEN** la vista previa muestra altas y cambios dentro de ese club, numerando con su contador los socios sin número

#### Scenario: Club con NUVIX
- **WHEN** un club con integración `nuvix` sube el padrón NUVIX
- **THEN** se usa el parser NUVIX existente acotado al club

### Requirement: Términos y condiciones de plataforma

El sistema MUST tener un único conjunto de términos y condiciones de El Vestuario (`terminos_versiones` sin `club_id`, PDF en `legales/plataforma/…`), publicado sólo por super-admin, y la aceptación MUST registrarse por persona y valer en todos sus clubes. El alta de un club MUST NOT crear términos propios del club.

#### Scenario: Versión nueva
- **WHEN** el super-admin publica una versión nueva de los T&C
- **THEN** cada persona la acepta una sola vez en su próximo ingreso, cualquiera sea su club activo

#### Scenario: Admin de club intenta publicar T&C
- **WHEN** un `admin` de club intenta escribir en `terminos_versiones` o en `legales/plataforma/…`
- **THEN** la política lo rechaza porque no es super-admin

### Requirement: URL por club en un solo sitio

Todo lo que es de un club en la web MUST servirse bajo `elvestuario.com/c/<slug>/…`, resolviendo el club por slug (404 si no existe o está inactivo). Con sesión, el club de la URL MUST coincidir con el club activo de la sesión: si la persona es miembro, se fija ese club; si no, las páginas privadas responden 404. Una escritura MUST rechazarse si el club activo cambió en otra pestaña.

#### Scenario: Link a un club del que es miembro
- **WHEN** una persona con club activo A abre `elvestuario.com/c/<slug de B>/…` y es miembro de B
- **THEN** el club activo de esa sesión pasa a B antes de mostrar la página

#### Scenario: Link a un club ajeno
- **WHEN** una persona sin membresía en B abre una página privada de `/c/<slug de B>/…`
- **THEN** la web responde 404

### Requirement: Dominio propio como extra pago

Un club con el extra `dominio_propio` MUST poder tener uno o más dominios en `club_dominios`; la web MUST resolver el club por el host de la request y servir sus páginas como si fueran `/c/<slug>/…`. Sólo el super-admin MUST poder dar de alta dominios. La app MUST usar `elvestuario://c/<slug>/…` y universal links sobre `https://elvestuario.com/c/<slug>/…`.

#### Scenario: Request por dominio propio
- **WHEN** llega una request a un dominio verificado del club A
- **THEN** la web muestra las páginas del club A sin `/c/<slug>` en la URL

#### Scenario: Host desconocido
- **WHEN** llega una request a un host que no es `elvestuario.com` ni un dominio de `club_dominios`
- **THEN** la web responde 404

#### Scenario: Universal link en la app
- **WHEN** una persona miembro del club A toca un link `https://elvestuario.com/c/<slug de A>/…` con la app instalada
- **THEN** la app se abre con el club A activo

### Requirement: Clubes demo

El seed local MUST crear dos clubes (`demo` y `demo-b`) con datos ficticios, una persona con membresía en los dos y un titular de grupo familiar con un dependiente menor en cada uno, usados por la suite de aislamiento. Ningún club demo MUST contener datos reales.

#### Scenario: Reset local
- **WHEN** se corre `supabase db reset`
- **THEN** existen los clubes `demo` y `demo-b` con un usuario por rol base cada uno
