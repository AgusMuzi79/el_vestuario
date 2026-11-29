# Delta spec: rls-aislamiento

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §2; lista completa de políticas en `../../politicas-afectadas.md` y de funciones en `../../funciones-afectadas.md`.

## ADDED Requirements

### Requirement: Política restrictiva de aislamiento por tabla

Toda tabla de `public` con `club_id` MUST tener exactamente una política RESTRICTIVE `<tabla>_aislamiento_club` para `authenticated` y `anon`, con `club_id = (select get_club_id())` en USING y WITH CHECK. Las 242 políticas permisivas de `public` marcadas R en el Anexo A MUST quedar cubiertas por ella; las demás tienen la acción del Anexo A (G, P, F).

#### Scenario: Lectura entre clubes
- **WHEN** un usuario del club A, con cualquiera de los 9 roles base, consulta cualquier tabla con `club_id`
- **THEN** no obtiene ninguna fila con `club_id` del club B

#### Scenario: Escritura entre clubes
- **WHEN** un usuario del club A inserta o actualiza una fila poniendo `club_id` del club B
- **THEN** la base rechaza la operación por la WITH CHECK de la restrictiva

#### Scenario: Política permisiva nueva
- **WHEN** se agrega una política permisiva nueva a una tabla con `club_id`
- **THEN** sigue sin dar acceso a otros clubes, porque la restrictiva se combina con AND

### Requirement: Políticas abiertas acotadas al club

Las políticas `USING (true)` de tablas con `club_id` MUST dar acceso sólo a filas del club del llamador; `terminos_versiones` (T&C de plataforma) MUST seguir siendo global en lectura, con escritura sólo para super-admin; las de las 6 tablas del módulo lesiones MUST quedar cerradas por la restrictiva de módulo.

#### Scenario: Categorías de otro club
- **WHEN** un socio del club A lee `categorias_socio`
- **THEN** ve sólo las categorías del club A

#### Scenario: Catálogo de plataforma
- **WHEN** un admin de club intenta publicar una versión en `terminos_versiones`
- **THEN** la política lo rechaza porque no es super-admin

### Requirement: Perfiles globales visibles sólo dentro del club

`profiles` (global, sin `club_id`) MUST tener una política RESTRICTIVE que deje ver a una persona sólo a ella misma o a usuarios del club activo en el que esa persona tiene o tuvo membresía. El staff MUST editar roles, divisiones, deporte, puesto y estado en `club_membresias`, no en `profiles`; ninguna política de staff MUST permitir cambiar nombre o DNI de una persona (decisión 8). `push_tokens` y `terminos_aceptaciones` MUST seguir el mismo criterio para las políticas de staff.

#### Scenario: Perfil de una persona de otro club
- **WHEN** un admin del club A consulta el perfil de una persona que sólo es miembro del club B
- **THEN** no obtiene la fila

#### Scenario: Staff intenta editar el perfil global
- **WHEN** la subcomisión del club A intenta actualizar `profiles` de un miembro
- **THEN** la base lo rechaza; el cambio de roles se hace en su membresía de A

### Requirement: Helpers de rol del club activo

`get_rol()`, `get_socio_id()`, `tiene_acceso_division()`, `tiene_acceso_deporte()`, `deportes_del_usuario()`, `tiene_rol_beneficios()`, `es_gestor_tenis()`, `tenis_perfil_gestor()`, `es_canchero()`, `tenis_perfil_staff()`, `dependientes_menores_13_ids()` y `get_deporte_subcomision()` MUST resolver contra la membresía activa del llamador en el club activo de su sesión. Sin rol `canchero`, `es_canchero()` y `tenis_perfil_staff()` MUST reconocer al lector con puesto del módulo `tenis`. El helper del rol tutor es a futuro (rol extra, decisión 7): en la base devuelve vacío.

#### Scenario: División de otro club
- **WHEN** un entrenador del club A consulta `tiene_acceso_division` con una división del club B
- **THEN** el helper devuelve falso

### Requirement: Funciones SECURITY DEFINER filtran por club

Cada una de las 150 funciones SECURITY DEFINER MUST aplicar la estrategia del Anexo B: las RPC de usuario (U) MUST tomar el club de `get_club_id()`, fallar si es NULL y validar que todo id recibido pertenece a ese club; las invocadas con `service_role` o cron (S) MUST recibir `p_club_id` obligatorio y, si hay usuario, exigir que coincida con `get_club_id()`.

#### Scenario: RPC con id de otro club
- **WHEN** un usuario del club A llama a una RPC U con un id del club B
- **THEN** la función falla o devuelve vacío, y no modifica datos del club B

#### Scenario: RPC de cron sin club
- **WHEN** se llama a una función S sin `p_club_id`
- **THEN** la llamada falla

#### Scenario: RPC de cron con club ajeno
- **WHEN** un usuario autenticado del club A llama a una función S con `p_club_id` del club B
- **THEN** la función rechaza la llamada

### Requirement: club_id inmutable

Ninguna fila MUST poder cambiar de club. Un trigger `BEFORE UPDATE OF club_id` MUST rechazar el cambio para cualquier rol, incluido `service_role`, y los guards anti-escalada MUST chequearlo antes de eximir `auth.uid() IS NULL`. El guard de roles MUST aplicarse a `club_membresias`.

#### Scenario: Cambio de club por service_role
- **WHEN** una Edge Function con `service_role` actualiza `club_id` de un socio
- **THEN** el trigger rechaza la actualización

### Requirement: Suite de tests de aislamiento

El repositorio MUST tener una suite pgTAP ejecutable con `supabase test db` que, con dos clubes sembrados, verifique por tabla y por rol lectura, inserción, actualización y borrado cruzados, la presencia de la restrictiva y del trigger en toda tabla con `club_id`, y las RPC U con ids de otro club. La suite MUST correr en CI.

#### Scenario: Tabla nueva sin aislamiento
- **WHEN** una migración agrega una tabla de negocio sin `club_id` o sin la restrictiva
- **THEN** el test estructural falla en CI
