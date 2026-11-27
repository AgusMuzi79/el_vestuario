import { useEffect, useRef, useState } from 'react'
import { Linking, StyleSheet, View } from 'react-native'
import { Slot, useRouter, useSegments } from 'expo-router'
import * as SplashScreen from 'expo-splash-screen'
import {
  useFonts,
  Barlow_400Regular,
  Barlow_600SemiBold,
  Barlow_700Bold,
  Barlow_900Black,
} from '@expo-google-fonts/barlow'
import {
  BarlowSemiCondensed_400Regular,
  BarlowSemiCondensed_600SemiBold,
  BarlowSemiCondensed_700Bold,
} from '@expo-google-fonts/barlow-semi-condensed'
import { JetBrainsMono_400Regular } from '@expo-google-fonts/jetbrains-mono'
import NetInfo from '@react-native-community/netinfo'
import { supabase } from '@/lib/supabase'
import { esErrorDeRed } from '@/lib/offlineSync'
import { useAuthStore } from '@/stores/authStore'
import { destinoGuard, yaEstaEnDestino } from '@/lib/guardRaiz'
import { aplicarPerfilMovil, SIN_ACCESO_MOVIL } from '@/lib/rolMovil'
import {
  ESPERA_LINK_MS, accionLinkTardio, avisoFallaLink, conTiempoMaximo, parsearLinkAuth, type AvisoLink,
} from '@/lib/linkAuth'
import { ThemeProvider } from '@/contexts/ThemeContext'
import { colors } from '@/constants/theme'
import { registerPushToken } from '@/lib/notifications'
import { useTerminos } from '@/hooks/useTerminos'
import { useAccesoRestringido } from '@/hooks/useAccesoRestringido'
import { useMailSintetico } from '@/hooks/useMailSintetico'

SplashScreen.preventAutoHideAsync()

// Reintentos del perfil sin red (2 s … 1 min, unos 2 minutos en total).
const REINTENTOS_PERFIL = 6

export default function RootLayout() {
  const [fontsLoaded] = useFonts({
    Barlow_400Regular,
    Barlow_600SemiBold,
    Barlow_700Bold,
    Barlow_900Black,
    BarlowSemiCondensed_400Regular,
    BarlowSemiCondensed_600SemiBold,
    BarlowSemiCondensed_700Bold,
    JetBrainsMono_400Regular,
  })

  // Flag simple de mounted — evita suscribirse a useRootNavigationState()
  // que usa useNavigation() internamente y genera re-renders en loop con RN v7
  const [mounted, setMounted] = useState(false)
  useEffect(() => { setMounted(true) }, [])

  const router = useRouter()
  const segments = useSegments()
  const {
    session, rol, loading, isPasswordRecovery, isNuevoUsuario, procesandoLink, avisoLink,
    setSession, setRol, setRoles, clearAuth, setPasswordRecovery, setNuevoUsuario, setAvisoAuth,
    setProcesandoLink, setAvisoLink,
  } = useAuthStore()
  // Perfil (rol) de la sesión. Si no carga, la persona quedaba en el login sin
  // ninguna explicación. Sin red: se avisa y se reintenta solo con espera
  // creciente (no se cierra la sesión: el carnet tiene que poder abrirse sin
  // señal). Cualquier otro error: se cierra la sesión y se explica.
  // Un único reintento pendiente a la vez, atado a la cuenta: se cancela si la
  // sesión cambia, así nunca se aplica el rol de la cuenta anterior.
  const reintentoPerfil = useRef<ReturnType<typeof setTimeout> | null>(null)
  // Agotados los reintentos, un único listener vuelve a probar al recuperar la red.
  const esperaRedPerfil = useRef<(() => void) | null>(null)
  function cancelarReintentoPerfil() {
    if (reintentoPerfil.current) clearTimeout(reintentoPerfil.current)
    reintentoPerfil.current = null
    esperaRedPerfil.current?.()
    esperaRedPerfil.current = null
  }

  // Lee el perfil y aplica rol/roles. true = quedó cargado.
  async function cargarPerfil(userId: string, intento = 0): Promise<boolean> {
    cancelarReintentoPerfil()
    const { data: profile, error } = await supabase
      .from('profiles')
      .select('rol, roles')
      .eq('id', userId)
      .single()
    // La sesión cambió mientras se esperaba la respuesta: no es de esta cuenta.
    if (useAuthStore.getState().session?.user.id !== userId) return false
    if (profile && !error) {
      // Web-only roles (beneficios) are dropped; a web-only active rol is
      // written back as socio (lib/rolMovil.ts).
      const movil = await aplicarPerfilMovil(profile, nuevoRol =>
        supabase.from('profiles').update({ rol: nuevoRol }).eq('id', userId))
      if (useAuthStore.getState().session?.user.id !== userId) return false
      if (!movil.rol) {
        await supabase.auth.signOut()
        setAvisoAuth(SIN_ACCESO_MOVIL)
        return false
      }
      setAvisoAuth(null)
      setRol(movil.rol)
      setRoles(movil.roles)
      // Cubre login fresco, login biométrico Y sesión restaurada al abrir la
      // app — antes sólo se llamaba desde useLogin.ts, así que una sesión ya
      // activa cuando se instala una build nueva nunca registraba el token nuevo.
      void registerPushToken()
      return true
    }
    if (esErrorDeRed(error)) {
      if (intento < REINTENTOS_PERFIL) {
        setAvisoAuth('Sin conexión: no pudimos cargar tu perfil. Se reintenta solo.')
        const espera = Math.min(60_000, 2_000 * 2 ** intento) // 2 s, 4 s, 8 s … hasta 1 min
        reintentoPerfil.current = setTimeout(() => { void cargarPerfil(userId, intento + 1) }, espera)
      } else {
        setAvisoAuth('Sin conexión: no pudimos cargar tu perfil. Se reintenta solo cuando vuelva la conexión.')
        // NetInfo avisa enseguida el estado actual: sólo se reintenta en un
        // cambio de "sin red" a "con red", así no se arma un bucle.
        // cargarPerfil ya canceló todo al empezar; igual se desarma uno previo.
        esperaRedPerfil.current?.()
        let habiaRed: boolean | null = null
        esperaRedPerfil.current = NetInfo.addEventListener(estado => {
          const hayRed = !!estado.isConnected && estado.isInternetReachable !== false
          const volvio = habiaRed === false && hayRed
          habiaRed = hayRed
          // Se desarma antes de reintentar: un único reintento por reconexión.
          if (volvio) { cancelarReintentoPerfil(); void cargarPerfil(userId, 0) }
        })
      }
      return false
    }
    await supabase.auth.signOut()
    setAvisoAuth('No pudimos cargar tu perfil. Volvé a iniciar sesión; si sigue pasando, avisá en Secretaría.')
    return false
  }

  const { pendiente: terminosPendiente, loading: terminosLoading } = useTerminos()
  const { restringido, loading: restringidoLoading } = useAccesoRestringido()
  const { pendiente: mailSinteticoPendiente, loading: mailSinteticoLoading } = useMailSintetico()

  // Esconde la splash recién cuando ya sabemos a dónde navegar — evita el
  // "flash" del login antes del redirect cuando hay una sesión guardada
  // (fuentes cargan rápido, pero perfil/rol y términos tardan un viaje de red).
  // Recovery/nuevo-usuario no esperan perfil/términos — mismo orden que el guard de abajo.
  useEffect(() => {
    if (!fontsLoaded || loading) return
    const esperandoPerfilOTerminos =
      session && !isPasswordRecovery && !isNuevoUsuario
      && (rol === null || terminosLoading || restringidoLoading || mailSinteticoLoading)
    if (esperandoPerfilOTerminos) return
    SplashScreen.hideAsync()
  }, [fontsLoaded, loading, session, rol, terminosLoading, restringidoLoading, mailSinteticoLoading, isPasswordRecovery, isNuevoUsuario])

  // Red de seguridad — si Supabase nunca responde, la splash no puede quedar
  // trabada para siempre. Peor caso: cae al login (index.tsx redirige ahí
  // incondicionalmente) y el usuario reintenta, en vez de ver una pantalla
  // negra infinita.
  useEffect(() => {
    const timer = setTimeout(() => { SplashScreen.hideAsync() }, 8000)
    return () => clearTimeout(timer)
  }, [])

  // Parsear deep links de recovery/invite (lib/linkAuth.ts). Un link vencido
  // o ya usado llega con error_code (otp_expired): se manda a pedir uno nuevo.
  // Los flags de recovery / usuario nuevo se marcan recién cuando la sesión
  // del link abrió: antes se marcaban primero y, si fallaba, todo redirigía a
  // reset-password sin sesión para siempre. Mientras se abre, `procesandoLink`
  // frena el guard: la sesión del link les llega a los listeners antes que el
  // flag, y sin eso el guard la mandaba al inicio del rol.
  // Si falla, no se navega desde acá (el navegador puede no estar montado y
  // competiría con el guard): se deja el código en el store y el guard lleva
  // a forgot-password a quien no tiene sesión. Con sesión no se la saca.
  useEffect(() => {
    // Número del último link en curso: una sesión tardía de un link anterior
    // no cierra la de uno más nuevo.
    let ultimoLink = 0

    function avisarFalla(aviso: AvisoLink) {
      setPasswordRecovery(false)
      setNuevoUsuario(false)
      if (!useAuthStore.getState().session) setAvisoLink(aviso)
      setProcesandoLink(false)
    }

    async function handleUrl(url: string) {
      const link = parsearLinkAuth(url)
      if (link.tipo === 'nada') return
      if (link.tipo === 'error') {
        console.warn('link de auth con error:', link.codigoError)
        avisarFalla('vencido')
        return
      }
      const intento = ++ultimoLink
      setProcesandoLink(true)
      try {
        const abrir = link.tipo === 'codigo'
          ? supabase.auth.exchangeCodeForSession(link.code)
          : supabase.auth.setSession({ access_token: link.accessToken, refresh_token: link.refreshToken })
        // Con tope (lib/linkAuth.ts): una red colgada no deja el guard frenado.
        // Si la sesión abre después del tope, se cierra en este teléfono.
        const carrera = await conTiempoMaximo(abrir, ESPERA_LINK_MS, (tarde) => {
          const abrio = 'valor' in tarde && !tarde.valor.error
          if (accionLinkTardio(abrio, intento === ultimoLink) !== 'cerrar_sesion_local') return
          console.warn('link de auth: la sesión abrió después del tope, se cierra')
          supabase.auth.signOut({ scope: 'local' }).catch(e => console.warn('link de auth: signOut tardío', e))
        })
        if (carrera.tipo === 'vencido') {
          console.warn(`link de auth: no abrió en ${ESPERA_LINK_MS / 1000} s`)
          // Si ya se abrió otro link, el estado (y el guard) es de ese.
          if (intento === ultimoLink) avisarFalla('sin_red')
          return
        }
        const { error } = carrera.valor
        if (error) {
          avisarFalla(avisoFallaLink(esErrorDeRed(error)))
          return
        }
      } catch (e) {
        avisarFalla(avisoFallaLink(esErrorDeRed(e)))
        return
      }
      // Primero el flag, después se libera el guard.
      if (link.flujo === 'recovery') setPasswordRecovery(true)
      if (link.flujo === 'nuevo') setNuevoUsuario(true)
      setProcesandoLink(false)
    }

    // Ningún rechazo queda suelto ni deja el guard frenado.
    function abrirLink(url: string) {
      handleUrl(url).catch(e => {
        console.warn('link de auth:', e)
        avisarFalla(avisoFallaLink(esErrorDeRed(e)))
      })
    }
    Linking.getInitialURL()
      .then(url => { if (url) abrirLink(url) })
      .catch(e => console.warn('getInitialURL:', e))
    const sub = Linking.addEventListener('url', ({ url }) => abrirLink(url))
    return () => sub.remove()
  }, [])

  // Listener de cambios de sesión Supabase
  useEffect(() => {
    const { data: { subscription } } = supabase.auth.onAuthStateChange(
      (event, newSession) => {
        if (event === 'PASSWORD_RECOVERY') {
          setSession(newSession!)
          setPasswordRecovery(true)
          return
        }
        if (!newSession) {
          cancelarReintentoPerfil()
          clearAuth()
          return
        }
        // Con sesión el aviso de un link fallido ya no aplica (p. ej. el link
        // falló mientras se restauraba la sesión guardada).
        setAvisoLink(null)
        // Setea la sesión ANTES de esperar el perfil — useTerminos depende
        // de `session` en el store, así que dispara su query en paralelo
        // con la de perfil en vez de esperarla (antes eran secuenciales).
        setSession(newSession)
        // Ninguna llamada a Supabase puede hacerse DENTRO de este callback:
        // GoTrue lo corre bajo un lock exclusivo, y una query nuestra que
        // también necesita ese lock (cualquier .from()/.auth.*) se
        // deadlockea esperándolo para siempre — bug documentado de
        // supabase-js, no nuestro. setTimeout(...,0) la corre recién cuando
        // el callback ya terminó y el lock se liberó.
        // https://supabase.com/docs/guides/troubleshooting/why-is-my-supabase-api-call-not-returning-PGzXw0
        setTimeout(async () => {
          // cargarPerfil también registra el push token (ahí, para que un
          // reintento que carga el perfil más tarde lo registre igual).
          await cargarPerfil(newSession.user.id)
        }, 0)
      }
    )
    return () => subscription.unsubscribe()
  }, [])

  // Guard de navegación — espera a que el layout esté montado y auth resuelto.
  // Sólo redirige si la persona no está ya donde tiene que estar: el refresh
  // del token (cada hora, o al volver a la app) ya no la saca de lo que estaba
  // haciendo (lib/guardRaiz.ts).
  useEffect(() => {
    if (!mounted || loading) return
    const destino = destinoGuard({
      haySesion: !!session,
      rol,
      nuevoUsuario: isNuevoUsuario,
      recuperandoPassword: isPasswordRecovery,
      // registro-tutor runs without a session and signs out the restricted
      // minor on mount: that sign-out must not bounce it to the login. Read
      // from getState(), not as a dependency, so toggling the flag never
      // re-runs the guard by itself.
      registroSinSesion: useAuthStore.getState().registroSinSesion,
      procesandoLink,
      avisoLinkPendiente: avisoLink !== null,
      restringido, restringidoLoading,
      terminosPendiente, terminosLoading,
      mailPendiente: mailSinteticoPendiente, mailLoading: mailSinteticoLoading,
    })
    if (!destino || yaEstaEnDestino(destino, segments)) return
    router.replace(destino as Parameters<typeof router.replace>[0])
  }, [
    mounted, session?.access_token, rol, loading, isPasswordRecovery, isNuevoUsuario, procesandoLink, avisoLink,
    terminosPendiente, terminosLoading, restringido, restringidoLoading,
    mailSinteticoPendiente, mailSinteticoLoading, segments[0],
  ])

  // Siempre renderizamos el árbol — el SplashScreen oculta la UI hasta que
  // fuentes/auth/perfil/términos resuelven. Retornar null aquí desmontaría la
  // navegación y causaría re-suscripciones en loop en React Navigation v7 + New Architecture.
  return (
    <ThemeProvider>
      <View style={s.root}>
        <Slot />
      </View>
    </ThemeProvider>
  )
}

const s = StyleSheet.create({
  root: { flex: 1, backgroundColor: colors.fondo },
})
