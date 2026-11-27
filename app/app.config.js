/** @type {import('expo/config').ExpoConfig} */
const IS_DEV = process.env.APP_VARIANT === 'development'

// Native colors (splash, adaptive icon, notification). Mirror of
// constants/theme.ts (dark `fondo` and `oro`); app.config.js cannot import TS.
// TODO(pizarra): replace provisional neutral palette with the Pizarra design system tokens.
const NATIVE_BG = '#18181B'
const NATIVE_ACCENT = '#60A5FA'

const config = {
  name: IS_DEV ? 'El Vestuario (Dev)' : 'El Vestuario',
  slug: 'el-vestuario',
  scheme: 'elvestuario',
  version: '1.0.9',
  orientation: 'portrait',
  icon: './assets/images/logo.png',
  userInterfaceStyle: 'dark',
  newArchEnabled: true,
  splash: {
    image: './assets/images/logo.png',
    resizeMode: 'contain',
    backgroundColor: NATIVE_BG,
  },
  ios: {
    // Se mantiene en true: la 1.0.8 salió con soporte de iPad y App Store
    // Connect rechaza un build que saca una familia de dispositivos. En iPad
    // el carnet queda con ancho máximo (CARD_WIDTH en (socio)/carnet.tsx).
    supportsTablet: true,
    bundleIdentifier: IS_DEV ? 'app.elvestuario.dev' : 'app.elvestuario',
    // Apple rechaza el ícono si tiene canal alfa — a diferencia de `icon`/Android,
    // no puede reusar logo.png. Ver assets/images/icon-store-512.png.
    icon: './assets/images/icon-ios-1024.png',
    infoPlist: {
      // La app solo usa HTTPS estándar (Supabase/Expo), sin cifrado propio —
      // declarar esto evita que Apple pida la respuesta manual en cada revisión.
      ITSAppUsesNonExemptEncryption: false,
    },
  },
  android: {
    icon: './assets/images/logo.png',
    adaptiveIcon: {
      foregroundImage: './assets/adaptive-icon.png',
      backgroundColor: NATIVE_BG,
    },
    edgeToEdgeEnabled: true,
    predictiveBackGestureEnabled: false,
    package: IS_DEV ? 'app.elvestuario.dev' : 'app.elvestuario',
    usesCleartextTraffic: true,
    // En EAS Build, GOOGLE_SERVICES_JSON es el path al archivo subido como file env var.
    // En local, cae al archivo del repo (excluido de git, presente en la máquina de dev).
    googleServicesFile: process.env.GOOGLE_SERVICES_JSON ?? './google-services.json',
  },
  web: {
    favicon: './assets/favicon.png',
  },
  // EAS Update (OTA) — atado a la versión nativa (`policy: 'appVersion'`): un
  // cambio 100% JS llega por `eas update` a los clientes que ya tengan
  // instalada esa misma versión (1.0.6, etc.), sin pasar por revisión de
  // tienda. Un cambio nativo (nueva librería, permiso, plugin) sigue
  // necesitando build + submit igual que siempre.
  runtimeVersion: {
    policy: 'appVersion',
  },
  // updates.url and extra.eas.projectId are intentionally absent: `eas init`
  // regenerates them for the new EAS project.
  plugins: [
    'expo-router',
    'expo-asset',
    'expo-font',
    'expo-secure-store',
    // Orden importante: los mods de Info.plist de Expo se aplican en orden
    // INVERSO al de este array (el último plugin listado corre primero). Con
    // expo-camera después de expo-image-picker, el cameraPermission:false de
    // este último terminaba corriendo al final y borrando el texto real de
    // la cámara (build iOS #2 salió sin NSCameraUsageDescription, rechazado
    // por Apple). expo-camera va primero para que sea el último en aplicarse.
    [
      'expo-camera',
      {
        cameraPermission: 'El Vestuario usa la cámara para escanear el carnet QR de los socios en portería.',
        microphonePermission: false,
      },
    ],
    [
      'expo-image-picker',
      {
        photosPermission: 'El Vestuario usa tu galería para que subas tu foto de perfil y el comprobante de pago de tu cuota.',
        // NO poner cameraPermission: false acá. A diferencia de iOS (donde
        // false solo omite el string de Info.plist), en Android el plugin de
        // expo-image-picker interpreta cameraPermission: false como "bloqueame
        // este permiso para toda la app" (withBlockedPermissions, agrega
        // tools:node="remove" al manifest) — le borraba a expo-camera el
        // <uses-permission CAMERA/> que sí necesitamos para el scanner de
        // Lector, en TODOS los builds de Android hasta ahora (2026-09-03).
      },
    ],
    [
      'expo-notifications',
      {
        // White-on-transparent silhouette, as Android requires for notifications.
        icon: './assets/images/notification-icon.png',
        color: NATIVE_ACCENT,
      },
    ],
    'expo-audio',
    [
      'expo-local-authentication',
      {
        faceIDPermission: 'El Vestuario usa Face ID para que ingreses más rápido la próxima vez.',
      },
    ],
  ],
  extra: {
    router: {},
  },
}

module.exports = { expo: config }
