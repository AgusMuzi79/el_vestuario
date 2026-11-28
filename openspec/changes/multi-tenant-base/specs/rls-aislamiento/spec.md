# Delta spec: rls-aislamiento

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §2; lista completa de políticas en `../../politicas-afectadas.md` y de funciones en `../../funciones-afectadas.md`.

## ADDED Requirements

### Requirement: Política restrictiva de aislamiento por tabla

Toda tabla de `public` con `club_id` MUST tener exactamente una política RESTRICTIVE `<tabla>_aislamiento_club` para `authenticated` y `anon`, con `club_id = (select get_club_id())` en USING y WITH CHECK. Las 291 políticas permisivas de `public` listadas en el Anexo A MUST quedar cubiertas por ella.

#### Scenario: Lectura entre clubes
- **WHEN** un usuario del club A, con cualquiera de los 15 roles, consulta cualquier tabla con `club_id`
- **THEN** no obtiene ninguna fila con `club_id` del club B

#### Scenario: Escritura entre clubes
- **WHEN** un usuario del club A inserta o actualiza una fila poniendo `club_id` del club B
- **THEN** la base rechaza la operación por la WITH CHECK de la restrictiva

#### Scenario: Política permisiva nueva
- **WHEN** se agrega una política permisiva nueva a una tabla con `club_id`
- **THEN** sigue sin dar acceso a otros clubes, porque la restrictiva se combina con AND

### Requirement: Políticas abiertas acotadas al club

Las 9 políticas `USING (true)` del inventario MUST dar acceso sólo a filas del club del llamador; las de las 4 tablas de plataforma MUST seguir siendo globales en lectura, con escritura sólo para super-admin.

#### Scenario: Categorías de otro club
- **WHEN** un socio del club A lee `categorias_socio`
- **THEN** ve sólo las categorías del club A

#### Scenario: Catálogo de plataforma
- **WHEN** un admin de club intenta modificar `grtp_etapas`
- **THEN** la política lo rechaza porque no es super-admin

### Requirement: Helpers de rol del club activo

`get_rol()`, `get_socio_id()`, `tiene_acceso_division()`, `tiene_acceso_deporte()`, `deportes_del_usuario()`, `tiene_rol_beneficios()`, `es_gestor_tenis()`, `tenis_perfil_gestor()`, `es_canchero()`, `tenis_perfil_staff()`, `tutor_menores_ids()`, `dependientes_menores_13_ids()` y `get_deporte_subcomision()` MUST resolver contra el club activo del llamador.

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

Ninguna fila MUST poder cambiar de club. Un trigger `BEFORE UPDATE OF club_id` MUST rechazar el cambio para cualquier rol, incluido `service_role`, y los 6 guards anti-escalada MUST chequearlo antes de eximir `auth.uid() IS NULL`.

#### Scenario: Cambio de club por service_role
- **WHEN** una Edge Function con `service_role` actualiza `club_id` de un socio
- **THEN** el trigger rechaza la actualización

### Requirement: Suite de tests de aislamiento

El repositorio MUST tener una suite pgTAP ejecutable con `supabase test db` que, con dos clubes sembrados, verifique por tabla y por rol lectura, inserción, actualización y borrado cruzados, la presencia de la restrictiva y del trigger en toda tabla con `club_id`, y las RPC U con ids de otro club. La suite MUST correr en CI.

#### Scenario: Tabla nueva sin aislamiento
- **WHEN** una migración agrega una tabla de negocio sin `club_id` o sin la restrictiva
- **THEN** el test estructural falla en CI
