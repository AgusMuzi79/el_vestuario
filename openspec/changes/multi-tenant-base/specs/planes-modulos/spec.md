# Delta spec: planes-modulos

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §4 (incluye §4.5, roles base y `lector`) y §7.2.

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
- **THEN** ningún club lo tiene efectivo aunque tenga un override, y las tablas y el bucket del módulo (fuera de alcance en este cambio) quedan cerrados para todos los clubes

### Requirement: Enforcement en el servidor

Los módulos MUST exigirse en la base y en las Edge Functions, no sólo en la UI: restrictivas `<tabla>_modulo` en las tablas del módulo, chequeo al inicio de las funciones `tenis_*` y `gimnasio_*`, `requireModulo` en las Edge Functions y condición de módulo en los buckets de módulo.

#### Scenario: Módulo apagado y llamada directa
- **WHEN** un usuario de un club sin `tenis` llama directamente a una RPC `tenis_*`
- **THEN** la función responde `modulo_inactivo`

#### Scenario: Datos conservados
- **WHEN** un club apaga `beneficios` y lo vuelve a prender
- **THEN** sus beneficios siguen ahí y vuelven a verse

### Requirement: Roles del producto base

Las membresías MUST admitir sólo los roles base: `socio`, `admin` (del club), `secretaria`, `subcomision`, `coordinador`, `entrenador`, `manager` y `lector` (decisión 7, `design.md` §11.1). La asignación de roles MUST rechazar además los roles cuyo plan o módulo el club no tiene: `secretaria` requiere `secretaria` (plan Gestión); `subcomision`, `coordinador`, `entrenador` y `manager` requieren `cuerpo_tecnico` (Club completo); `lector` requiere el extra `control_acceso`. Los roles actuales `colaborador`, `porteria`, `canchero`, `buffet`, `pileta`, `beneficios` y `cliente_gimnasio` MUST NOT poder asignarse en la base (son extras futuros). El rol de adulto a cargo de menores también es un extra a futuro, no base (decisión 7).

#### Scenario: Rol sin módulo
- **WHEN** una subcomisión intenta asignar `entrenador` en un club con plan `gestion`
- **THEN** `admin-usuarios` y el guard de membresías lo rechazan

#### Scenario: Rol fuera de la base
- **WHEN** un admin intenta asignar el rol `buffet` o `canchero`
- **THEN** el CHECK de roles de `club_membresias` rechaza la escritura

#### Scenario: Lector sin el extra
- **WHEN** un club sin `control_acceso` intenta crear una membresía `lector`
- **THEN** la asignación se rechaza

### Requirement: Lector atado a un puesto de acceso

Cada club MUST poder definir puestos de acceso (`puestos_acceso`: nombre, modo `autoservicio` con cámara frontal o `atendido` con cámara trasera, servicio requerido opcional, módulo opcional, activo). Toda membresía con rol `lector` MUST tener un único `puesto_id` fijo de un puesto del mismo club, que el `admin` del club MUST poder reasignar desde el panel web (decisión 9); el lector MUST NOT elegir el puesto al iniciar sesión en este cambio (extensión a futuro). `socios-qr` MUST validar cada carnet con la regla del puesto (socio del club, activo y con el servicio requerido si el puesto lo pide) y MUST registrar el acceso con `puesto_id`.

#### Scenario: Puesto con servicio requerido
- **WHEN** un lector de un puesto que requiere el servicio Pileta escanea el carnet de un socio sin ese servicio
- **THEN** el acceso se deniega por falta de servicio y queda registrado con el `puesto_id`

#### Scenario: Modo de cámara del puesto
- **WHEN** un lector de un puesto `autoservicio` abre el escáner
- **THEN** la app usa la cámara frontal

#### Scenario: Admin reasigna el puesto
- **WHEN** el admin del club cambia el puesto de una membresía `lector` desde el panel web
- **THEN** el próximo escaneo de ese lector usa el modo de cámara y la regla del puesto nuevo

#### Scenario: Puesto de otro club
- **WHEN** se intenta asignar a una membresía `lector` del club A un puesto del club B
- **THEN** la FK compuesta lo rechaza

#### Scenario: Check-in de tenis sin rol canchero
- **WHEN** un lector con puesto del módulo `tenis` hace el check-in de una reserva en un club con `tenis`
- **THEN** el check-in se acepta (la función del módulo reemplaza al rol `canchero`)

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
