# Portar arreglos desde Uncas

El Vestuario nació como copia de la app de Uncas (`AgusMuzi79/rugby_app_gestion`) en el commit `c35ef389c25c02aef036a6f55c0b57dfeb9674ab`. Uncas es **otro producto, en producción**, y sigue evolucionando. Esta guía explica cómo traer un arreglo de ahí sin traer sus datos ni tocar su infraestructura.

## Reglas

- El repo de Uncas se usa **solo para leer**. Nunca commit, push, branch ni PR ahí.
- Nunca `supabase link`, `db push`, `db dump --linked` ni `functions deploy` contra el proyecto cloud de Uncas.
- Nunca copiar datos de Uncas: socios, mails, teléfonos, DNI, precios, alias de pago, nombres de personas.
- Un arreglo se reescribe en El Vestuario. No se copian archivos enteros.

## 1. Clonar Uncas en una carpeta temporal

Fuera de OneDrive y fuera de este repo, para que no se sincronice ni se mezcle:

```bash
git clone https://github.com/AgusMuzi79/rugby_app_gestion.git <carpeta-temporal>/uncas-ro
cd <carpeta-temporal>/uncas-ro
git remote set-url --push origin no-push   # bloquea cualquier push accidental
```

No crear `.env` ni `supabase/.temp` en ese clon. Al terminar, borrar la carpeta.

## 2. Ver qué cambió desde la base

```bash
git fetch origin
git log --oneline c35ef389c25c02aef036a6f55c0b57dfeb9674ab..origin/main
git log --oneline c35ef389c25c02aef036a6f55c0b57dfeb9674ab..origin/main -- <path>
git show <commit>
git diff c35ef389c25c02aef036a6f55c0b57dfeb9674ab..origin/main -- <path>
```

## 3. Mapear rutas

La estructura es la misma (`app/`, `web/`, `supabase/functions/`, `scripts/`), así que casi siempre el path es idéntico. Las diferencias:

| En Uncas | En El Vestuario |
|---|---|
| Nombre, mails, WhatsApp, dominio, alias de pago escritos en el código | `CLUB_CONFIG`: `app/config/club.ts`, `web/config/club.ts`, `supabase/functions/_shared/club.ts` |
| Colores de marca sueltos (paleta dorada) | Tokens de `app/constants/theme.ts`, `web/app/globals.css` y `supabase/functions/_shared/email-theme.ts` |
| Identificadores (`bundle`, `package`, `scheme`, `slug`) | `app.elvestuario`, `app.elvestuario.dev`, `elvestuario`, `el-vestuario` (`app/app.config.js`) |
| URL del sitio fija | `SITE_URL`, `EXPO_PUBLIC_SITE_URL`, `NEXT_PUBLIC_SITE_URL` |
| Migraciones posteriores a la base (`supabase/migrations/2026…`) | Migración **nueva** de El Vestuario, escrita de cero sobre el baseline |
| Mercado Pago con tarjeta, Rekognition, scripts de una vez | Eliminados: no portar |

### Migraciones

- Las 116 migraciones hasta la base están consolidadas en `supabase/migrations/00000000000000_baseline.sql`.
- Una migración de Uncas posterior a la base **no se copia**. Se lee qué cambia en el schema (DDL, funciones, RLS) y se escribe una migración nueva con timestamp propio.
- Se descartan los `INSERT`/`UPDATE` con datos de Uncas, los comentarios con nombres o conteos reales y los `cron.schedule` con URL o ref del proyecto de Uncas.
- Si toca un cron, se documenta en `docs/SETUP_INFRA.md` con placeholders.
- Probar con `supabase db reset --local` (baseline + seed + la migración nueva).

### Áreas que pueden no aplicar

- Importadores y parsers de NUVIX (`importar-socios`, `importar-servicios`, `importar-deuda`, `parse-padron-*`): integración propia del club de origen. Portar solo si el arreglo es genérico.
- Reglas atadas a nombres de categorías o servicios de Uncas ("Cliente Gimnasio", "Becado …", "Activo …").
- Federación (UAR), divisiones concretas, cronogramas y textos legales del club.
- Cambios de configuración de tiendas, EAS o Vercel de Uncas.

## 4. Checklist por arreglo

- [ ] El arreglo resuelve un problema que existe en El Vestuario (reproducir o leer el código local).
- [ ] Sin datos de Uncas: nombres, mails, teléfonos, DNI, números de socio, precios, alias, URLs, ref de Supabase.
- [ ] Valores del club escritos a mano → `CLUB_CONFIG`.
- [ ] Colores → tokens del tema (sin hex sueltos).
- [ ] Identificadores y deep links → los de El Vestuario.
- [ ] Cambios de schema → migración nueva, probada con `supabase db reset --local`.
- [ ] `npx tsc --noEmit` en `app/` y en `web/`.
- [ ] `npx next build` en `web/` (si toca la web).
- [ ] `.check.ts` afectados con `npx tsx <archivo>`.
- [ ] `gitleaks detect --no-git --config .gitleaks.toml` → 0 hallazgos.
- [ ] `rg -n -i "uncas" app web supabase scripts` → 0 hits nuevos.
- [ ] Commit propio (Conventional Commits) que cite el commit de Uncas en el cuerpo.
- [ ] Fila agregada en el registro de abajo.

## Registro de arreglos portados

| Fecha | Commit Uncas | Descripción | ¿Aplica? | Portado (sí/no) | Commit El Vestuario | Notas |
|---|---|---|---|---|---|---|
