# Delta spec: storage-por-club

> Capability nueva del cambio `multi-tenant-base`. Diseño en `../../design.md` §2.8 y §9; políticas de Storage en `../../politicas-afectadas.md` §A.2.

## ADDED Requirements

### Requirement: Prefijo de club en todos los objetos

Todo objeto de los buckets `beneficios`, `comprobantes`, `fichajes`, `noticias-imagenes`, `socios-fotos`, `tenis-comprobantes` y `club-branding` MUST guardarse bajo `<club_id>/…`. El bucket `legales` MUST contener sólo `plataforma/…` (T&C de plataforma, escritura sólo super-admin). El bucket `protocolos` (módulo lesiones, fuera de alcance) MUST quedar cerrado por la condición de módulo. App, web y Edge Functions MUST armar el path con el club resuelto.

#### Scenario: Foto de socio
- **WHEN** un socio del club A sube su foto
- **THEN** el objeto queda en `socios-fotos/<club_A>/<socio_id>/foto.jpg`

#### Scenario: Comprobante de invitado de tenis
- **WHEN** un invitado sube el comprobante de una reserva del club A
- **THEN** el path firmado es `<club_A>/<reserva_id>/…` y `tenis_invitado_comprobante` rechaza cualquier otro prefijo

### Requirement: Restrictiva por prefijo en storage.objects

`storage.objects` MUST tener una política RESTRICTIVE que, para los buckets del producto, exija `(storage.foldername(name))[1] = (select get_club_id())::text` en lectura y escritura. Los chequeos de carpeta existentes (socio, tutor, autor de buffet) MUST pasar a `foldername[2]`.

#### Scenario: Leer objeto de otro club
- **WHEN** un usuario del club A lista o firma un objeto bajo `<club_B>/…` en un bucket privado
- **THEN** no obtiene el objeto

#### Scenario: Subir a otro club
- **WHEN** un usuario del club A sube un archivo a `<club_B>/…`
- **THEN** la subida se rechaza

### Requirement: Buckets sin políticas o con lectura abierta

El bucket `fichajes` MUST tener políticas por club y rol (hoy no tiene ninguna). La política `socios_fotos_select` MUST dejar de permitir la lectura a cualquier usuario autenticado: sólo al dueño, a su titular de grupo o tutor (menores a cargo) o al staff del mismo club. `protocolos_storage_select` queda inaccesible mientras el módulo lesiones esté apagado.

#### Scenario: Socio lee foto ajena
- **WHEN** un socio del club A pide una URL firmada de la foto de otro socio del club A que no es su dependiente ni su menor a cargo
- **THEN** la política la rechaza

#### Scenario: Manager sube documento de fichaje
- **WHEN** un manager del club A sube un documento de fichaje de un jugador de su división
- **THEN** el objeto queda en `fichajes/<club_A>/<jugador_id>/…` y la subida se acepta

### Requirement: Buckets públicos

En los buckets públicos de club (`beneficios`, `noticias-imagenes`, `club-branding`) la escritura MUST respetar el prefijo del club (en `legales`, sólo super-admin); la lectura por URL pública se acepta sin aislamiento, y el diseño MUST documentarlo.

#### Scenario: Escritura en bucket público ajeno
- **WHEN** el admin del club A sube un logo a `beneficios/<club_B>/…`
- **THEN** la subida se rechaza
