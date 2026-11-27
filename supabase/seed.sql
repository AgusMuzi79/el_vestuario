-- =============================================================================
-- seed.sql - development data for El Vestuario (LOCAL ONLY)
--
-- Fictional club "Club Demo". No real people, prices or club data.
-- Loaded by `supabase db reset --local` after the baseline migration.
--
-- Dev users: <rol>@demo.elvestuario.local, all with the same password:
--   ClubDemo-local-123
-- This password is for the local stack only. Never reuse it anywhere else.
-- =============================================================================

-- ─── Storage buckets ─────────────────────────────────────────────────────────
-- Same ids, visibility, size limits and mime types the app expects. The
-- baseline also declares them; this keeps local resets self-contained.

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES
  ('beneficios',         'beneficios',         true,  5242880,  ARRAY['image/jpeg','image/png','image/webp']),
  ('comprobantes',       'comprobantes',       false, 5242880,  ARRAY['application/pdf','image/jpeg','image/png']),
  ('fichajes',           'fichajes',           false, 10485760, ARRAY['application/pdf','image/jpeg','image/png','image/webp']),
  ('legales',            'legales',            true,  10485760, ARRAY['application/pdf']),
  ('noticias-imagenes',  'noticias-imagenes',  true,  10485760, ARRAY['image/jpeg','image/png','image/webp']),
  ('protocolos',         'protocolos',         false, 52428800, ARRAY['application/pdf','image/jpeg','image/jpg','image/png','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']),
  ('socios-fotos',       'socios-fotos',       false, 5242880,  ARRAY['image/jpeg','image/png','image/webp']),
  ('tenis-comprobantes', 'tenis-comprobantes', false, 5242880,  ARRAY['image/jpeg','image/png','application/pdf'])
ON CONFLICT (id) DO UPDATE SET
  public             = excluded.public,
  file_size_limit    = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;


-- ─── Singleton config rows ───────────────────────────────────────────────────

INSERT INTO public.gimnasio_config (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.division_automatica_config (id, activa) VALUES (true, false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tenis_config (
  id, alias_pago,
  precio_socio_single, precio_socio_dobles,
  precio_nosocio_single, precio_nosocio_dobles
) VALUES (true, 'club.demo.tenis', 1000, 1200, 2000, 2400)
ON CONFLICT (id) DO NOTHING;

-- Tennis courts (demo: 4 courts).
INSERT INTO public.tenis_canchas (nombre, orden)
SELECT lpad(n::text, 2, '0'), n FROM generate_series(1, 4) AS n
ON CONFLICT (nombre) DO NOTHING;

-- Opening hours per weekday (1 = Monday ... 7 = Sunday).
INSERT INTO public.tenis_horarios (dia_semana, hora_desde, hora_hasta) VALUES
  (1, '08:00', '22:00'),
  (2, '08:00', '22:00'),
  (3, '08:00', '22:00'),
  (4, '08:00', '22:00'),
  (5, '08:00', '22:00'),
  (6, '09:00', '20:00'),
  (7, '09:00', '18:00')
ON CONFLICT (dia_semana) DO NOTHING;


-- ─── Catalogs: member categories and optional services ───────────────────────
-- Some SQL rules match rows by name, so these names matter:
--   * 'Vitalicio' and 'Becado <Deporte>' are exempt from debt (importar_deuda_nuvix)
--     and 'Becado %' counts as a sport service (agenda_socio).
--   * Services named 'Rugby' / 'Hockey' drive automatic division assignment,
--     '%gimnasio%' and '%pileta%' gate the gym and pool access points.
-- Prices are neutral demo values.

INSERT INTO public.categorias_socio (id, nombre, descripcion, monto_mensual) VALUES
  ('00000000-0000-0000-0002-000000000001', 'Activo',        'Socio activo mayor',        1000),
  ('00000000-0000-0000-0002-000000000002', 'Cadete',        'Socio cadete',               600),
  ('00000000-0000-0000-0002-000000000003', 'Menor',         'Socio menor',                400),
  ('00000000-0000-0000-0002-000000000004', 'Vitalicio',     'Socio vitalicio (exento)',     0),
  ('00000000-0000-0000-0002-000000000005', 'Becado Rugby',  'Beca deportiva de rugby',      0),
  ('00000000-0000-0000-0002-000000000006', 'Becado Hockey', 'Beca deportiva de hockey',     0),
  ('00000000-0000-0000-0002-000000000007', 'Becado Tenis',  'Beca deportiva de tenis',      0);

INSERT INTO public.servicios_opcionales (id, nombre, descripcion, monto_mensual) VALUES
  ('00000000-0000-0000-0003-000000000001', 'Rugby',    'Cuota deportiva de rugby',  500),
  ('00000000-0000-0000-0003-000000000002', 'Hockey',   'Cuota deportiva de hockey', 500),
  ('00000000-0000-0000-0003-000000000003', 'Tenis',    'Cuota deportiva de tenis',  500),
  ('00000000-0000-0000-0003-000000000004', 'Gimnasio', 'Acceso al gimnasio',        300),
  ('00000000-0000-0000-0003-000000000005', 'Pileta',   'Acceso a la pileta',          0);


-- ─── Divisions (one or more per sport in the CHECK list) ─────────────────────

INSERT INTO public.divisiones (id, nombre, categoria, deporte, rama, activa) VALUES
  ('00000000-0000-0000-0000-000000000001', 'Rugby M15',        'juvenil',  'rugby',  'caballeros', true),
  ('00000000-0000-0000-0000-000000000002', 'Rugby Superior',   'superior', 'rugby',  'caballeros', true),
  ('00000000-0000-0000-0000-000000000003', 'Hockey Primera',   'femenino', 'hockey', 'damas',      true),
  ('00000000-0000-0000-0000-000000000004', 'Escuela de Tenis', 'infantil', 'tenis',  'mixto',      true);


-- ─── Dev users (auth.users + auth.identities + profiles) ─────────────────────
-- One user per role. Role values are the ones in profiles_rol_check.
-- 'porteria' is the QR reader ("lector") role. 'admin' is included because
-- only admin can create or edit divisions.

WITH u(id, rol) AS (
  VALUES
    ('00000000-0000-0000-0001-000000000001'::uuid, 'admin'),
    ('00000000-0000-0000-0001-000000000002'::uuid, 'subcomision'),
    ('00000000-0000-0000-0001-000000000003'::uuid, 'coordinador'),
    ('00000000-0000-0000-0001-000000000004'::uuid, 'entrenador'),
    ('00000000-0000-0000-0001-000000000005'::uuid, 'manager'),
    ('00000000-0000-0000-0001-000000000006'::uuid, 'secretaria'),
    ('00000000-0000-0000-0001-000000000007'::uuid, 'porteria'),
    ('00000000-0000-0000-0001-000000000008'::uuid, 'socio')
)
INSERT INTO auth.users (
  instance_id, id, aud, role, email,
  encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at,
  confirmation_token, recovery_token,
  email_change_token_new, email_change,
  email_change_token_current, phone_change, phone_change_token,
  reauthentication_token
)
SELECT
  '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated',
  u.rol || '@demo.elvestuario.local',
  extensions.crypt('ClubDemo-local-123', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}',
  now(), now(),
  '', '', '', '', '', '', '', ''
FROM u;

INSERT INTO auth.identities (
  id, user_id, provider_id, identity_data, provider,
  last_sign_in_at, created_at, updated_at
)
SELECT
  gen_random_uuid(), au.id, au.id::text,
  jsonb_build_object('sub', au.id::text, 'email', au.email, 'email_verified', true),
  'email', now(), now(), now()
FROM auth.users au
WHERE au.email LIKE '%@demo.elvestuario.local';

INSERT INTO public.profiles (id, rol, roles, nombre, divisiones, deporte) VALUES
  ('00000000-0000-0000-0001-000000000001', 'admin',       ARRAY['admin'],       'Admin Demo',       NULL, NULL),
  ('00000000-0000-0000-0001-000000000002', 'subcomision', ARRAY['subcomision'], 'Subcomisión Demo', NULL, 'rugby'),
  ('00000000-0000-0000-0001-000000000003', 'coordinador', ARRAY['coordinador'], 'Coordinación Demo',
     ARRAY['00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002']::uuid[], NULL),
  ('00000000-0000-0000-0001-000000000004', 'entrenador',  ARRAY['entrenador'],  'Entrenador Demo',
     ARRAY['00000000-0000-0000-0000-000000000001']::uuid[], NULL),
  ('00000000-0000-0000-0001-000000000005', 'manager',     ARRAY['manager'],     'Manager Demo',
     ARRAY['00000000-0000-0000-0000-000000000001']::uuid[], NULL),
  ('00000000-0000-0000-0001-000000000006', 'secretaria',  ARRAY['secretaria'],  'Secretaría Demo',  NULL, NULL),
  ('00000000-0000-0000-0001-000000000007', 'porteria',    ARRAY['porteria'],    'Portería Demo',    NULL, NULL),
  ('00000000-0000-0000-0001-000000000008', 'socio',       ARRAY['socio'],       'Socio Demo',       NULL, NULL);

-- The socio user needs a socios row (carnet, cuotas, agenda). Fake DNI.
-- numero_socio comes from its sequence default ('0001').
INSERT INTO public.socios (id, profile_id, dni, fecha_nacimiento, categoria_id, estado, sexo)
VALUES (
  '00000000-0000-0000-0004-000000000001',
  '00000000-0000-0000-0001-000000000008',
  '10000001', '1990-01-01',
  '00000000-0000-0000-0002-000000000001',
  'activo', 'M'
);

INSERT INTO public.socio_servicios (socio_id, servicio_id)
VALUES ('00000000-0000-0000-0004-000000000001', '00000000-0000-0000-0003-000000000001');
