# Delta spec: tenancy

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §1, §2.1–2.2, §5 y §7.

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

Las 60 tablas de negocio clasificadas como raíz (32) o hijo (28) en `design.md` §1.2 MUST tener `club_id uuid NOT NULL` con FK a `clubs`. Las únicas tablas del baseline sin `club_id` MUST ser las 3 globales por persona (`profiles`, `push_tokens`, `terminos_aceptaciones`), la derivada `socios_secrets`, las 3 de plataforma (`terminos_versiones`, `recupero_intentos`, `tenis_invitados_intentos`) y las 6 del módulo lesiones, fuera de alcance (`lesiones`, `protocolos`, `protocolos_lesion`, `protocolo_pasos`, `protocolo_alertas`, `grtp_etapas`), más las tablas de tenancy y catálogos de plataforma nuevas.

#### Scenario: Insert de usuario sin club explícito
- **WHEN** un usuario autenticado del club A inserta una fila en una tabla raíz sin mandar `club_id`
- **THEN** la fila queda con `club_id` = A por el default `get_club_id()`

#### Scenario: Insert con service_role sin club
- **WHEN** una Edge Function con `service_role` inserta en una tabla raíz sin `club_id`
- **THEN** el insert falla por `NOT NULL` (falla cerrada)

#### Scenario: Hijo hereda el club del padre
- **WHEN** se inserta una fila en una tabla hijo (por ejemplo `equipos`) sin `club_id`
- **THEN** el trigger copia el `club_id` del padre (`divisiones`)

#### Scenario: Tablas del módulo lesiones
- **WHEN** un usuario de cualquier club consulta `lesiones` o `protocolos`
- **THEN** no obtiene filas, porque la restrictiva de módulo es falsa con `modulos.disponible = false` para `lesiones`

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

El sistema SHALL exponer `get_club_id()` como única fuente del club del llamador en SQL: el club activo de la sesión (`sesiones_club` por `session_id` del JWT), validado contra una membresía activa en cada sentencia (`design.md` §2.1–2.2). MUST devolver NULL cuando no hay usuario, cuando la sesión no tiene club activo, cuando la membresía no está activa o cuando el club está inactivo. Las políticas MUST invocarlo como `(select get_club_id())`.

#### Scenario: Usuario sin club
- **WHEN** un usuario autenticado sin club consulta cualquier tabla con `club_id`
- **THEN** no obtiene filas

#### Scenario: Club desactivado
- **WHEN** `clubs.activo` pasa a `false`
- **THEN** `get_club_id()` devuelve NULL para las sesiones con ese club activo y no ven datos

### Requirement: Configuración por club en vez de código

Los datos del club de `CLUB_CONFIG` y los valores hardcodeados de `design.md` §7 MUST leerse de `clubs`, `clubs.config`, `club_parametros`, `club_branding`, `club_deportes`, `categorias_socio` o `servicios_opcionales`. Los archivos `app/config/club.ts`, `web/config/club.ts` y `supabase/functions/_shared/club.ts` MUST dejar de contener datos de un club.

#### Scenario: Categoría exenta
- **WHEN** el importador de deuda procesa un socio cuya categoría tiene `exenta = true`
- **THEN** su semáforo queda `exento`, sin depender del nombre de la categoría

#### Scenario: Zona horaria del club
- **WHEN** dos clubes tienen zonas horarias distintas y se calcula "hoy" para un recordatorio
- **THEN** cada club usa su `clubs.zona_horaria`

#### Scenario: Edad de dependientes configurable
- **WHEN** un club configura `club_parametros.edad_menor_a_cargo`
- **THEN** los dependientes visibles para el titular del grupo familiar usan esa edad en lugar de 13
