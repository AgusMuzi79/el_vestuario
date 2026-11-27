# El Vestuario

SaaS de gestión para clubes deportivos: carnet digital QR, calendario, noticias, socios y morosidad, cobro de cuotas, cuerpo técnico y control de acceso. App mobile (Expo) para socios y staff, panel web (Next.js) para la administración, backend en Supabase.

Estado: base copiada de otra app de club, todavía de un solo club por despliegue (pre multi-tenant). Contexto completo para agentes y desarrolladores en `CLAUDE.md`.

## Requisitos

- Node.js y npm
- Docker Desktop (para el stack local de Supabase)
- Supabase CLI
- Expo: teléfono con dev build o emulador en la misma red que la PC

## Desarrollo local

```bash
# 1. Backend local (puertos 563xx) con esquema + datos demo
supabase start
supabase db reset --local
supabase status          # URL de la API y claves locales

# 2. Web (http://localhost:3000)
cd web
npm ci
# web/.env.local: NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:56321
#                 NEXT_PUBLIC_SUPABASE_ANON_KEY=<clave de supabase status>
npm run dev

# 3. App
cd app
npm ci
# app/.env.local: EXPO_PUBLIC_SUPABASE_URL=http://<IP de la PC en la red>:56321
#                 EXPO_PUBLIC_SUPABASE_ANON_KEY=<clave de supabase status>
npx expo start
```

Usuarios de desarrollo: `<rol>@demo.elvestuario.local`, con la clave local que figura en el header de `supabase/seed.sql`.

## Verificación

```bash
cd app && npx tsc --noEmit
cd web && npx tsc --noEmit
npx tsx <archivo>.check.ts                         # tests de lógica pura
gitleaks detect --no-git --config .gitleaks.toml   # secretos
```

## Documentación

- `CLAUDE.md`: producto, roles, stack, estructura, comandos y reglas
- `prd.md`: visión de producto
- `docs/reglas-negocio.md`: reglas de negocio vigentes
- `docs/SETUP_INFRA.md`: infraestructura (Supabase cloud, EAS, Vercel)
- `docs/gotchas.md`: problemas conocidos
- `docs/PORTING.md`: cómo traer fixes del producto de origen
- `docs/SCRUB_REPORT.md`: inventario de la limpieza inicial
