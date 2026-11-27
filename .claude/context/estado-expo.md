# Estado Expo — Pantallas, Hooks, Navegación y Tema

## Archivos base de la app

- `app/app/index.tsx` — redirect automático a `/(auth)/login`
- `app/app/_layout.tsx` — root layout con auth guard, `ThemeProvider`. Parsea deep links: PKCE (`?code=`) via `exchangeCodeForSession`, implicit (`#access_token=`) via `setSession`. Maneja `PASSWORD_RECOVERY` → `isPasswordRecovery` → `/(auth)/reset-password`. Detecta `type=invite` → `isNuevoUsuario(true)` → `/(auth)/registro`. **CRÍTICO**: dep de useEffect es `session?.access_token` (string primitivo), NO el objeto `session` — evita loop infinito por TOKEN_REFRESHED.
- `app/app/(auth)/_layout.tsx` — stack sin header
- `app/app/(subcomision|coordinador|entrenador|manager)/_layout.tsx` — tab navigation oscura (fondo `#0E0E0E`, activo `#E8B53C`, inactivo `#666666`), iconos Feather, `tabBarShowLabel: false`

### Stores / contextos

- `app/stores/authStore.ts` — Zustand: `session, rol, loading, isPasswordRecovery, isNuevoUsuario, setSession, setRol, clearAuth, setPasswordRecovery, setNuevoUsuario`
- `app/contexts/ThemeContext.tsx` — `ThemeProvider` + `useTheme()`. Tema oscuro **fijo**: no hay modos light/system, ni toggle, ni persistencia (`@tema` ya no existe). `useTheme()` devuelve `{ colors: THEME_COLORS, isDark: true }`, con `THEME_COLORS = { ...colors, acento: colors.oro }` derivado de `constants/theme.ts` (fuente única desde T17 de la auditoría UX socio, 2026-10-14). `ThemeColors = typeof colors & { acento }`: las claves históricas (`fondo, texto, acento, card, tinta, papel, oro, oroHondo, blanco, grisClaro, rojoUrgente, muted`) más todos los semánticos de `theme.ts`.

### Librerías / constantes

- `app/lib/supabase.ts` — cliente con AsyncStorage + AppState, `detectSessionInUrl: false`
- `app/lib/offlineQueue.ts` — `encolar/obtenerCola/eliminarDeCola/tamañoCola` (tipo `OperacionOffline`)
- `app/lib/notifications.ts` — `registerPushToken()`: permisos → canal Android → `getExpoPushTokenAsync()` → upsert en `push_tokens`
- `app/lib/totp-client.ts` — TOTP RFC 6238 client-side: `generateTOTP(secret)` (síncrono) + `secondsUntilRefresh()`. **Pure JS SHA-1 + HMAC-SHA1** sin `crypto.subtle` — compatible con Hermes/React Native en todas las versiones.
- `app/constants/roles.ts` — `admin` mapeado a `/(subcomision)/diario`. Roles v2: `secretaria→/(secretaria)/diario`, `porteria→/(porteria)/scanner`, `socio→/(socio)/carnet`
- `app/constants/theme.ts` — **única fuente de valores de color** (la importan directo las pantallas y `ThemeContext`). Sistema "La Bitácora": `colors` de marca (tinta/oro/oroHondo/papel/blanco/grisClaro/rojoUrgente; desde la identidad nueva `tinta` es claro `#F3EFE4` y `papel` oscuro `#15110A`) + semánticos (texto sobre color: `sobreOro`, `oroSobreClaro`, `rojoTexto`; superficie/texto/estado: `fondo`, `card`, `texto`, `muted`, `textoSecundario`, `borde`, `bordeRealce`, `exito`, `confirmacion`, `estadoActivo`, `estadoPendiente`) + `fonts`. Un rediseño cambia valores acá, no nombres. Guardas en `test:admin`: `lib/tokens.check.ts` (valores) y `lib/contraste.check.ts` (pares ≥ 4.5:1) (titulo=PlayfairDisplay_900Black_Italic, cuerpo=Lora_400Regular, label=ArchivoNarrow_400Regular)

**Tablas v2 en hooks**: usar `const db = supabase as any` — `database.types.ts` no incluye tablas v2 hasta regenerar types con Docker local.

### Hooks auth

- `app/hooks/useLogin.ts` — signIn + fetch profile.rol + `registerPushToken()` (fire-and-forget)
- `app/hooks/useForgotPassword.ts` — invoca la Edge Function `login-dni` con `action: 'reset'` (DNI o mail); el mail sale con `REDIRECT_RECUPERO` = `https://<club-domain>/reset-password` (página web, desde 2026-11-19)
- `app/hooks/useResetPassword.ts` — validación (match + mínimo 8 chars), `updateUser({ password })`, signOut, `setPasswordRecovery(false)`
- `app/hooks/useSignOut.ts` — signOut + clearAuth

## Estructura de tabs por rol

| Rol | Tab 1 | Tab 2 | Tab 3 | Tab 4 | href:null (ocultos) |
|---|---|---|---|---|---|
| Subcomisión | home→diario | users→usuarios | activity→cronica | user→sobre | salir, dashboard, eventos, informes, notificaciones, protocolos |
| Coordinador | home→diario | calendar→calendario | activity→cronica | user→sobre | salir, asistencia |
| Entrenador | home→diario | list→asistencia | activity→cronica | user→sobre | salir, lesiones, partido |
| Manager | home→diario | dollar-sign→cobranzas | activity→cronica | user→sobre | salir, fichajes, eventos |

El tab "salir" no tiene `tabBarButton` custom. La sesión se cierra desde la pantalla Sobre.

## Componentes UI compartidos

- `app/components/ui/DatePickerField.tsx` — picker nativo fecha/hora. Props: `label, value, onChange, mode, maximumDate, minimumDate, onClear`. Usa `react-native-modal-datetime-picker` + Ionicons.
- `app/components/shared/Header.tsx` — logo + "UNCAS RUGBY CLUB". Usa `useTheme()`.
- `app/components/shared/CronicaScreen.tsx` — feed multi-fuente (lesiones, fichajes, resultados, notificaciones), items urgentes con fondo oscuro, botón "+ NUEVA NOTIFICACIÓN" solo subcomisión/admin. Usa `useTheme()`.
- `app/components/shared/SobreScreen.tsx` — Mi Perfil compartida. Foto editable (AsyncStorage `@foto_perfil`), nombre editable, botón cambiar contraseña, botón cerrar sesión. (El toggle de tema CLARO/AUTO/OSCURO ya no existe: el tema es oscuro fijo.)

## Pantallas — Subcomisión

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(subcomision)/diario.tsx` | `useDiarioSubcomision.ts` | 5 queries paralelas — asistencia±30D/variación, lesiones activas grado≥3, fichajes 7D, notif recientes |
| `(subcomision)/usuarios.tsx` | `useUsuarios.ts` | Lista/detalle/crear/desactivar/reactivar. Detalle invoca `getUser` para email. Edición divisiones in-place + actualización optimista |
| `(subcomision)/eventos.tsx` | `useEventos.ts` | `EventoItem` con join `cobranzas(estado,monto)`. `monto_sugerido` en campo `descripcion`. Cerrar = UPDATE estado='cerrado' con confirmación. Exporta `EventosPantalla({ modo })`; en modo `subcomision` lista todos los eventos y sólo crea recaudaciones (toggle "Todo el club" o elegir divisiones). Alta vía RPC `crear_evento_financiero`. Divisiones del evento desde `eventos_financieros_divisiones` (helpers `divisionesDeEvento`/`etiquetaDivisiones` exportados por `useEventos.ts`, etiqueta "M15 · M16"; los usan también diarios, dashboard, informes y cobranzas) |
| `(subcomision)/informes.tsx` | `useInformes.ts` | Asistencia per-jugador (join 3-nivel), W/L/D, fichajes+financiero con `forma_de_pago` breakdown. Filtro client-side por `divisionFiltro` |
| `(subcomision)/notificaciones.tsx` | `useNotificaciones.ts` | Modal nueva notif (título/mensaje/rol), historial, push via Edge Function |
| `(subcomision)/cronica.tsx` | `useCronica.ts` | Compartido |
| `(subcomision)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

**`useDashboard`**: suscripción Realtime canal único `dashboard-subcomision` (asistencias, fichajes, resultados, cobranzas). Pantalla oculta (href:null) pero el hook existe.

## Pantallas — Coordinador

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(coordinador)/diario.tsx` | `useDiarioCoordinador.ts` | 4 queries paralelas — divisiones, eventos próximos 7D, eventos últimos 30D, cobranzas activas. Calcula `EventoSemana[]`, `AlertaJugador[]`, `BarraAsistencia[]`. Cobranzas activas = globales + las que incluyen alguna de sus divisiones (tabla `eventos_financieros_divisiones`) |
| `(coordinador)/calendario.tsx` | `useCalendario.ts` | Divisiones desde `profile.divisiones`. Rango -30/+60 días. `crearEvento` con validación; inserta una fila por división elegida (varias en entrenamientos, hasta 2 sólo en partidos de rugby). `cancelarEvento` titula "Partido/Entrenamiento cancelado" según el tipo |
| `(coordinador)/asistencia.tsx` | `useAsistenciaCoordinador.ts` | 3 queries paralelas. Consecutivas: últimos 4 eventos de la división todos 'ausente'. Selector división con refetch |
| `(coordinador)/cronica.tsx` | `useCronica.ts` | Compartido |
| `(coordinador)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Pantallas — Entrenador

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(entrenador)/diario.tsx` | `useDiarioEntrenador.ts` | 6 queries paralelas. `TareaPendiente[]`: partidos sin resultado, partido sin mesa, lesiones 7D |
| `(entrenador)/asistencia.tsx` | `useAsistencia.ts` | Pre-carga asistencias del día. Guardar crea evento de entrenamiento. Verifica 4 ausencias → invoca `notifications`. Fondo papel, header "SECCIÓN·CANCHA", contadores PRESENTES/AUSENTES/JUSTIF. |
| `(entrenador)/partido.tsx` | `usePartido.ts` | 4 pasos: equipo+partido → asistencia → mesa (≤15 titulares, ≤8 suplentes) → resultado. Header dinámico PlayfairDisplay |
| `(entrenador)/lesiones.tsx` | `useLesiones.ts` | Online (insert DB + notifications) / offline (encolar). Badge grado progresivo: 1=verde…5=rojo oscuro. Grado≥3: card TINTA+ORO. Validación fecha: `if (!fecha)` (no regex) |
| `(entrenador)/cronica.tsx` | `useCronica.ts` | Compartido |
| `(entrenador)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Pantallas — Manager

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(manager)/diario.tsx` | `useDiarioManager.ts` | 3 queries paralelas. Usa todas las divisiones del manager. `EventoProgreso` incluye `esGlobal` (evento sin divisiones), `pct`, `montoCobrado`, `montoTotal` |
| `(manager)/cobranzas.tsx` | `useCobranzas.ts` | Upsert por `evento_financiero_id,jugador_id`. Barra progreso ORO, modal PAGADO/PENDIENTE, forma de pago (3 botones). Usa todas las divisiones del manager: eventos globales o que incluyen alguna suya; jugadores = activos de (divisiones del evento ∩ suyas), o todas las suyas si es global, con la división de cada jugador cuando hay más de una; % cobrado sobre ese mismo conjunto |
| `(manager)/eventos.tsx` | `useEventos.ts` (modo `manager`) | Tab oculto. Reusa `EventosPantalla` de `(subcomision)/eventos.tsx`: lista viajes/tercer tiempos que creó o que incluyen alguna de sus divisiones (todas, no sólo `[0]`), crea (tipo viaje/tercer tiempo + chips multi-selección de divisiones activas de su disciplina, las suyas preseleccionadas, mínimo una) y cierra. Accesos: botón en `(manager)/diario.tsx` y `(manager)/cobranzas.tsx` |
| `(manager)/fichajes.tsx` | `useFichajes.ts` | Upload docs a Storage bucket `fichajes` (base64 via expo-file-system). `abrirDocumento`: signed URL 60s → `Linking.openURL`. Validación fecha: `if (!fechaNacimiento)` (no regex) |
| `(manager)/cronica.tsx` | `useCronica.ts` | Compartido |
| `(manager)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Crónica — Feed compartido (`useCronica`)

Queries últimos 7 días: `lesiones` → LESIÓN (urgente si grado≥3), `jugadores` recientes → FICHAJE, `resultados` con join `eventos(rival,division_id,divisiones(nombre))` → RESULTADO, `notificaciones` → ASISTENCIA/INFO. Filtrado por división para no-subcomisión. `enviarNotificacion(titulo, mensaje)` inserta en DB + invoca Edge Function.

## Perfil (`useSobre`)

fetch `profiles` + join `divisiones`. `cambiarFoto()`: expo-image-picker → base64 → AsyncStorage `@foto_perfil`. Biometría: `expo-local-authentication` + `expo-secure-store` (keys: `biometria_email`, `biometria_password`). Toggle off = delete keys.

`enviarResetPassword()`: tiene `try/catch/finally` + timeout de 15s vía `Promise.race` — si Supabase tarda o falla, el spinner siempre para y muestra error. `useForgotPassword` tiene el mismo timeout.

## Pantallas — Secretaría

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(secretaria)/diario.tsx` | `useDiarioSecretaria.ts` | Stats (activos/morosos/pendientes/inactivos) + últimos 6 pagos aprobados |
| `(secretaria)/socios.tsx` | `useSociosSecretaria.ts` | Lista con filtro por estado, FAB crear, detalle con foto/validación. Modal: `KeyboardAvoidingView` es el contenedor raíz con `flex:1 behavior='padding'`; backdrop `TouchableOpacity flex:1` adentro (se achica cuando sube teclado). Si `categorias.filter(c => c.activa)` retorna vacío, muestra mensaje "Sin categorías — verificar seed en Supabase". |
| `(secretaria)/noticias.tsx` | `useNoticias(false)` | CRUD noticias con toggle publicar/borrador. FAB + modal |
| `(secretaria)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Pantallas — Portería

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(porteria)/scanner.tsx` | `useScanner.ts` | `CameraView` con `barcodeScannerSettings: { barcodeTypes: ['qr'] }` + `onBarcodeScanned`. Overlay visor con esquinas. Parsea `{numero_socio}:{6-digit-totp}` → valida con `socios-qr` Edge Function |
| `(porteria)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Pantallas — Socio

| Pantalla | Hook | Notas clave |
|---|---|---|
| `(socio)/carnet.tsx` | `useCarnet.ts` | QR con `react-native-qrcode-svg`. Countdown 60s con barra de progreso. Botón "VER CARNET" abre `TarjetaFisicaModal` con: logo del club, foto, nombre, Nº socio, categoría, deporte+división (si es jugador), chips de roles, estado. |
| `(socio)/cuotas.tsx` | `useCuotas.ts` | Cards expandibles por cuota. Estados: pendiente/en_revision/pagado. Pendiente → modal con alias `club.demo.alias` + subir comprobante (foto). Sin MercadoPago. |
| `(socio)/noticias.tsx` | `useNoticias(true)` | Solo noticias publicadas |
| `(socio)/sobre.tsx` | `useSobre.ts` | Re-exporta `SobreScreen` |

## Pantallas — Familiar / Tutor (rol `tutor`, 2026-10-07)

Adulto no socio vinculado a uno o más menores (`tutores_menores`). Sin fila en `socios`: los hooks reciben el `socioId` del menor seleccionado.

| Pantalla | Notas clave |
|---|---|
| `(auth)/acceso-restringido.tsx` | Link "¿Sos su familiar o tutor?" → `registro-tutor` con el DNI del menor; cierra la sesión del menor. |
| `(auth)/registro-tutor.tsx` | 2 pasos: datos (nombre, relación, mail, fecha nac., DNI menor) → código de 6 dígitos + contraseña. `useRegistroTutor` llama a la Edge Function `registro-tutor`; flag `registroSinSesion` en `authStore` evita que el guard raíz redirija al login. |
| `(tutor)/_layout.tsx` | Tabs carnet, cuotas, noticias, calendario, sobre (sin turnos). Carga menores con `useMenoresTutor`; estado vacío/error con reintentar y cerrar sesión. |
| `(tutor)/carnet|cuotas|noticias|calendario` | Re-exportan las pantallas de socio. `useSocioObjetivo()` devuelve el menor seleccionado (`tutorStore`) sólo si `rol === 'tutor'`. `TutorMenorSelector` en carnet/cuotas. Sólo lectura (sin subir comprobante ni foto). |
| `(tutor)/sobre.tsx` | Datos propios del tutor + menores vinculados + reset de contraseña + cerrar sesión. |

Al cerrar sesión se limpia `tutorStore` y los secretos QR cacheados de los menores.

## Hooks v2

- `useCarnet` — secret SecureStore → socios-qr → TOTP cada 60s. `CarnetData` incluye `roles[]`, `division`, `deporte` (query a `jugadores → divisiones`). Foto gestionada en `useSobre`.
- `useCuotas` — lista cuotas + `subirComprobante()` (ImagePicker → bucket `comprobantes` → estado `en_revision`). Sin MercadoPago.
- `useNoticias(soloPublicadas)` — CRUD o solo lectura según param
- `useDiarioSecretaria` — stats socios + pagos recientes
- `useSociosSecretaria` — CRUD socios via admin-socios + fotoSignedUrl
- `useScanner` — parseo QR + validación via socios-qr + signed URL foto

## Push Notifications

- `registerPushToken()` llamado en `useLogin` (fire-and-forget)
- `useLesiones`, `useFichajes`, `useAsistencia` invocan la Edge Function `notifications`
- **Dev build** (`app.elvestuario.dev`): FCM **no está configurado** para este package — el token se registra en `push_tokens` pero las notificaciones nunca llegan. La Edge Function corre OK y entrega los tokens a Expo, pero FCM los descarta porque el package no está en Firebase. **Push solo funciona con el preview build** (`app.elvestuario`). Para agregar soporte dev: registrar el package en Firebase Console y regenerar `google-services.json`.
- `google-services.json` en `app/` excluido de git (`.gitignore`). En EAS Build se pasa como file env var (`GOOGLE_SERVICES_JSON`).
- En Expo Go SDK 53: detectar con `Constants.appOwnership === 'expo'` y saltear push

## Deep Linking — Flujo completo

Desde 2026-11-19 el mail de recupero (`login-dni` y `useSobre.ts`) apunta a la página web `https://<club-domain>/reset-password`, así que el cambio de contraseña se hace en el navegador y estos pasos sólo aplican a links viejos o builds anteriores con el deep link:

1. `resetPasswordForEmail(email, { redirectTo: 'elvestuario://reset-password' })`
2. Link recibido: `elvestuario://reset-password#access_token=...&type=recovery`
3. `_layout.tsx` parsea → `setSession` → `setPasswordRecovery(true)`
4. También maneja evento `PASSWORD_RECOVERY` de `onAuthStateChange`
5. Nav guard detecta `isPasswordRecovery` → navega a `/(auth)/reset-password`
6. `useResetPassword` → `updateUser({ password })` → signOut → redirect login con banner

**Flujo invite**: link con `type=invite` → `setNuevoUsuario(true)` → `/(auth)/registro.tsx` → al completar, redirige al diario del rol y limpia flag.

## Notas de comportamiento (2026-06-24)

- `useSobre` — foto busca siempre en `socios` (no solo `rol === 'socio'`). Staff con doble rol ve su foto del carnet. `socioIdRef` determina si subir al bucket o AsyncStorage.
- **EAS builds coexisten:** `eas.json` perfil `development` setea `APP_VARIANT=development` → `app.config.js` usa package `app.elvestuario.dev` y name `"Uncas (Dev)"`. Preview usa `app.elvestuario`. Ambos instalables en el mismo teléfono.
- **Cuotas sin MercadoPago:** flujo de pago es alias bancario `club.demo.alias` + subida de comprobante. Estado `en_revision` intermedio hasta que secretaría apruebe.
- **`(socio)/calendario.tsx`** usa `<Header />` + barra de edición igual al resto de tabs. Tab renombrada de "fixture" a "calendario".

## Tema — Arquitectura (oscuro fijo, tokens en `constants/theme.ts`)

No hay modo claro ni "system": la app es oscura siempre. Los valores viven sólo en `app/constants/theme.ts`; `ThemeContext` no define colores propios, sólo re-expone `colors` (+ `acento`) con `isDark: true`.

Dos formas equivalentes de leer un color (mismos valores):
```tsx
import { colors } from '@/constants/theme'          // en StyleSheet.create o fuera de componentes
const { colors } = useTheme()                        // dentro de componentes (claves históricas + semánticos)
style={[s.root, { backgroundColor: colors.fondo }]}
```

- Usar tokens semánticos (`fondo`, `card`, `texto`, `muted`, `borde`, `sobreOro`, `rojoTexto`, …), no literales hex: T17 sacó los literales de las pantallas de socio; los pocos que quedan llevan comentario (QR negro sobre blanco fijo para el lector, etc.).
- Texto sobre oro / naranja / verde → `sobreOro`; texto de error sobre fondo oscuro → `rojoTexto` (no `rojoUrgente`, que da 3.90:1 sobre `fondo`).
- Un par de color nuevo va a `lib/contraste.check.ts`; no cambiar el valor de un token existente sin revisar ese check y `lib/tokens.check.ts`.
- Pantallas de otros roles (`CronicaScreen`, `UsuariosScreen`, etc.) todavía tienen literales hex y el mismo bug de `tinta` invertida en algunos lugares (fuera del alcance de la auditoría de socio).
