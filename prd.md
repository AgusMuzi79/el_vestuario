# El Vestuario — Visión de producto

## Qué es

SaaS de gestión para clubes deportivos. Una sola app para todos los clubes, con identidad visual propia (design system **Pizarra**, en definición). Digitaliza lo que los clubes hoy manejan por WhatsApp, planillas y papel: carnet de socio, comunicación, cobro de cuotas, morosidad, cuerpo técnico y acceso a las instalaciones.

## Usuarios

| Usuario | Uso principal |
|---|---|
| Socio (principal) | Desde el teléfono: carnet QR, cuotas, noticias, calendario, agenda |
| Familiar / tutor | Ve los datos de sus menores a cargo |
| Secretaría | Padrón de socios, categorías, servicios, deuda, noticias |
| Dirigencia (subcomisión) | Visión global, staff, recaudaciones, informes |
| Cuerpo técnico (coordinador, entrenador, colaborador, manager) | Calendario, asistencia, partidos, cobranzas de eventos, fichajes |
| Lector de acceso | Escanea carnets en la entrada |

## Plataformas

- App mobile iOS y Android (Expo), modo claro y oscuro.
- Panel web (Next.js) para Secretaría, Subcomisión y paneles operativos.
- Backend Supabase (Postgres, Auth, Storage, Edge Functions); push con Expo.

## Planes

| Plan | Incluye |
|---|---|
| **Socio** | Carnet digital QR, calendario, noticias, padrón básico |
| **Gestión** | Socio + morosidad, Secretaría, cobro de cuotas por transferencia + comprobante, Mercado Pago o banco con API |
| **Club completo** | Gestión + cuerpo técnico y staff |

Extras: **Control de acceso** (rol lector) y **Personalización**.

## Módulos opcionales

Se conservan del código de origen y se activan por club:

- **Tenis**: reservas de canchas para socios e invitados, gestión, check-in y sanciones.
- **Gimnasio**: control de acceso por servicio, turnero, clientes de gimnasio no socios.
- **Beneficios**: comercios adheridos con descuento para socios.
- **Lesiones**: registro y protocolos (hoy oculto).

Roles y su plan: ver `CLAUDE.md`. Reglas de negocio vigentes: `docs/reglas-negocio.md`.

## Pendiente de definir

- **Multi-club**: modelo multi-tenant, si una persona puede ser socia de varios clubes con una sola cuenta, y cómo se resuelve el login por DNI (no es único entre clubes).
- **Rol lector**: hoy no existe; lo cubren `porteria`, `canchero`, `buffet` y `pileta`. Definir un rol único con punto de acceso configurable.
- **Facturación**: cómo se cobra el SaaS a cada club (plan, extras, medio de pago).
- **Personalización**: alcance del extra (marca del club, beneficios, promociones).
- **Cobro de cuotas**: qué proveedor (Mercado Pago o banco con API) y con qué flujo de comprobantes.
- **Gating por plan**: hoy los módulos se prenden con flags globales en código; pasar a flags por club o plan.
- **Administración en planes chicos**: quién administra el club cuando no contrata Club completo (Subcomisión pertenece a ese plan).
- **Lesiones**: si se mantiene el módulo (datos de salud) o se borra.
