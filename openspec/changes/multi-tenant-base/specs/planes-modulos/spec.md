# Delta spec: planes-modulos

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §4 y §7.2.

## ADDED Requirements

### Requirement: Modelo de planes y módulos

El sistema SHALL tener `planes` (`socio`, `gestion`, `club_completo`), `modulos` (base, extra u opcional, con `requiere` y `disponible`), `plan_modulos` y `club_modulos` (overrides por club con vigencia). Un módulo MUST estar efectivo para un club sólo si está disponible en la plataforma, lo incluye el plan o lo habilita un override vigente, no lo apaga un override, y sus módulos requeridos también están efectivos.

#### Scenario: Extra contratado
- **WHEN** un club con plan `socio` tiene un override `control_acceso` habilitado
- **THEN** `club_tiene_modulo('control_acceso')` devuelve verdadero para sus usuarios

#### Scenario: Módulo con requisito
- **WHEN** un club habilita `gimnasio_turnero` sin `gimnasio`
- **THEN** `gimnasio_turnero` no queda efectivo

#### Scenario: Kill switch de plataforma
- **WHEN** `modulos.disponible` es falso para `lesiones`
- **THEN** ningún club lo tiene efectivo aunque tenga un override

### Requirement: Enforcement en el servidor

Los módulos MUST exigirse en la base y en las Edge Functions, no sólo en la UI: restrictivas `<tabla>_modulo` en las tablas del módulo, chequeo al inicio de las funciones `tenis_*` y `gimnasio_*`, `requireModulo` en las Edge Functions y condición de módulo en los buckets de módulo.

#### Scenario: Módulo apagado y llamada directa
- **WHEN** un usuario de un club sin `tenis` llama directamente a una RPC `tenis_*`
- **THEN** la función responde `modulo_inactivo`

#### Scenario: Datos conservados
- **WHEN** un club apaga `beneficios` y lo vuelve a prender
- **THEN** sus beneficios siguen ahí y vuelven a verse

### Requirement: Roles según módulos

La asignación de roles MUST rechazar roles cuyo módulo el club no tiene (por ejemplo `entrenador` sin `cuerpo_tecnico`, `canchero` sin `control_acceso`).

#### Scenario: Rol sin módulo
- **WHEN** una subcomisión intenta asignar `entrenador` en un club con plan `gestion`
- **THEN** `admin-usuarios` y el guard de roles lo rechazan

### Requirement: Gating en app y web sin flags globales

App y web MUST reemplazar `FEATURES` (`app/constants/features.ts`, `web/lib/features.ts`) y el secret `FEATURE_LESIONES` por los módulos efectivos del club (`mis_modulos()`). La app MUST cachear la lista por `club_id` en almacenamiento local, usarla sin conexión y revalidarla al volver a primer plano, al cambiar de club y cuando el servidor responde `modulo_inactivo`. La web MUST resolverla en el servidor por request.

#### Scenario: Arranque sin conexión
- **WHEN** la app arranca sin conexión con una lista de módulos cacheada
- **THEN** muestra las secciones de esa lista y la revalida al recuperar conexión

#### Scenario: Caché desactualizada
- **WHEN** la caché dice que `tenis` está activo pero el servidor responde `modulo_inactivo`
- **THEN** la app invalida la caché y oculta la sección de tenis

#### Scenario: Página web de módulo apagado
- **WHEN** alguien abre una página web del módulo `beneficios` en un club sin ese módulo
- **THEN** la web responde 404
