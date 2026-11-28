# Delta spec: tenancy

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §1, §2.1–2.2 y §7.

## ADDED Requirements

### Requirement: Tabla de clubes

El sistema SHALL tener una tabla `clubs` con `id`, `slug` único (minúsculas, dígitos y guiones), `nombre`, `nombre_corto`, `plan`, `zona_horaria`, `activo` y `config` (JSON validado), y tablas 1:1 `club_parametros` y `club_branding`.

#### Scenario: Slug único
- **WHEN** se intenta crear un club con un `slug` que ya existe
- **THEN** la base rechaza la fila por la unicidad de `clubs.slug`

#### Scenario: Config inválida
- **WHEN** se guarda `clubs.config` con una clave desconocida o de tipo incorrecto
- **THEN** el CHECK `clubs_config_valida` rechaza la escritura

### Requirement: Columna club_id en todas las tablas de negocio

Las 65 tablas de negocio clasificadas como raíz o hijo en `design.md` §1.2 MUST tener `club_id uuid NOT NULL` con FK a `clubs`. Las únicas tablas de `public` sin `club_id` MUST ser las 6 de plataforma (`grtp_etapas`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `recupero_intentos`, `tenis_invitados_intentos`) y las 2 derivadas (`push_tokens`, `socios_secrets`), más las tablas de tenancy y catálogos de plataforma nuevas.

#### Scenario: Insert de usuario sin club explícito
- **WHEN** un usuario autenticado del club A inserta una fila en una tabla raíz sin mandar `club_id`
- **THEN** la fila queda con `club_id` = A por el default `get_club_id()`

#### Scenario: Insert con service_role sin club
- **WHEN** una Edge Function con `service_role` inserta en una tabla raíz sin `club_id`
- **THEN** el insert falla por `NOT NULL` (falla cerrada)

#### Scenario: Hijo hereda el club del padre
- **WHEN** se inserta una fila en una tabla hijo (por ejemplo `equipos`) sin `club_id`
- **THEN** el trigger copia el `club_id` del padre (`divisiones`)

### Requirement: Integridad referencial por club

Toda FK entre tablas con `club_id` (hijo→padre y raíz→raíz listadas en `design.md` §1.2) MUST ser compuesta `(club_id, <fk>)` hacia `(club_id, id)` del padre.

#### Scenario: Referencia cruzada
- **WHEN** cualquier rol, incluida una función SECURITY DEFINER, intenta guardar en un jugador del club A una `division_id` del club B
- **THEN** la FK compuesta rechaza la escritura

### Requirement: Unicidades por club

Las unicidades listadas como seguras en `design.md` §1.4 MUST incluir `club_id` como primera columna, y los singletons de configuración (`gimnasio_config`, `division_automatica_config`, `tenis_config`, `tenis_horarios`) MUST tener una fila (o una fila por día) por club.

#### Scenario: Mismo número de socio en dos clubes
- **WHEN** el club A y el club B tienen cada uno un socio con `numero_socio = '0001'`
- **THEN** ambas filas se aceptan

#### Scenario: Número de socio duplicado en un club
- **WHEN** el club A intenta tener dos socios con el mismo `numero_socio`
- **THEN** la unicidad `(club_id, numero_socio)` rechaza la segunda fila

#### Scenario: Numeración independiente
- **WHEN** se da de alta un socio sin número en el club B
- **THEN** recibe el siguiente valor de `club_contadores` del club B, sin depender del club A

### Requirement: Helper get_club_id

El sistema SHALL exponer `get_club_id()` como única fuente del club del llamador en SQL. MUST devolver NULL cuando no hay usuario, cuando el usuario no tiene club o cuando su club está inactivo. Las políticas MUST invocarlo como `(select get_club_id())`.

#### Scenario: Usuario sin club
- **WHEN** un usuario autenticado sin club consulta cualquier tabla con `club_id`
- **THEN** no obtiene filas

#### Scenario: Club desactivado
- **WHEN** `clubs.activo` pasa a `false`
- **THEN** `get_club_id()` devuelve NULL para los usuarios de ese club y no ven datos

### Requirement: Configuración por club en vez de código

Los datos del club de `CLUB_CONFIG` y los valores hardcodeados de `design.md` §7 MUST leerse de `clubs`, `clubs.config`, `club_parametros`, `club_branding`, `club_deportes`, `categorias_socio` o `servicios_opcionales`. Los archivos `app/config/club.ts`, `web/config/club.ts` y `supabase/functions/_shared/club.ts` MUST dejar de contener datos de un club.

#### Scenario: Categoría exenta
- **WHEN** el importador de deuda procesa un socio cuya categoría tiene `exenta = true`
- **THEN** su semáforo queda `exento`, sin depender del nombre de la categoría

#### Scenario: Zona horaria del club
- **WHEN** dos clubes tienen zonas horarias distintas y se calcula "hoy" para un recordatorio
- **THEN** cada club usa su `clubs.zona_horaria`

#### Scenario: Edad del tutor configurable
- **WHEN** un club configura `club_parametros.edad_menor_tutor`
- **THEN** los dependientes visibles para titular y tutor usan esa edad en lugar de 13
