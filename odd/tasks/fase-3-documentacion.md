# Fase 3 — Documentación

## Objetivo
Documentar El Vestuario desde cero (no heredar el diario de Uncas): `CLAUDE.md`, `docs/gotchas.md`, `docs/PORTING.md`, `docs/SETUP_INFRA.md`, y reemplazar los docs heredados (decisión #2 de `docs/SCRUB_REPORT.md`).

## Restricciones
- Base: `rugby_app_gestion@c35ef389c25c02aef036a6f55c0b57dfeb9674ab`, pre multi-tenant.
- Sin secretos ni PII. No tocar el proyecto cloud de Uncas ni su repo.
- Docs en español neutro.
- Trabajo en rama `docs/fase-3`; push y merge los decide el usuario.

## Tareas
- [x] D1 — `CLAUDE.md` nuevo (producto, planes, roles, stack, estructura, comandos, skills, estado). Ruta: delegado.
- [x] D2 — `docs/gotchas.md` con las lecciones de Uncas que siguen valiendo. Ruta: delegado.
- [x] D3 — `docs/PORTING.md` (cómo traer fixes de Uncas + tabla vacía). Ruta: delegado.
- [x] D4 — `docs/SETUP_INFRA.md` (checklist manual de infra). Ruta: delegado.
- [x] D5 — Reemplazar docs heredados (`README.md`, `prd.md`, `.claude/context/*.md`). Ruta: delegado.
- [x] D6 — Commit en `docs/fase-3`.

## Progreso y evidencia
- 2026-11-27: primer writer cortado por reinicio de sesión sin escribir nada; relanzado en dos writers paralelos con superficies disjuntas.
- D1+D5 (delegado): CLAUDE.md 142 l., README.md 56, prd.md 54, docs/reglas-negocio.md 125; .claude/context/ borrado. Roles verificados contra CHECK de profiles (15 roles, sin lector).
- D2–D4 (delegado): docs/gotchas.md 222 l., docs/PORTING.md 81, docs/SETUP_INFRA.md 259. Las 21 funciones y las 20+3 env vars presentes en SETUP_INFRA.
- Verificación (parent): grep de ref/dominio/mails/WhatsApp de Uncas en los 7 docs → 0; gitleaks → no leaks.
- D6: commit en docs/fase-3 (ver git log).

## Anotaciones
- Biometría NO está namespaceada por usuario (claves fijas en app/hooks/useLogin.ts); sólo TOTP lo está. signOut borra ambas. El gotcha lo documenta así.
- Guards anti-escalada eximen cuando auth.uid() IS NULL: también el SQL Editor.
- importar-deuda: comentario dice verify_jwt activo vs SCRUB_REPORT §9.2 → a verificar.
- eas.json production iOS credentialsSource local → a decidir.
- A revisar en reglas-negocio: exento por nombre, servicio→deporte por nombre, precios default de tenis_config, lesiones, día 22, NUVIX.
- Tenis: max_reservas_dia default 1 en el esquema.

## Próximo paso
Fase 4 (propuesta multi-tenant, sólo diseño) tras OK del usuario.
