import { CLUB_CONFIG } from '@/config/club'
import { useState, useEffect } from 'react'
import { Alert } from 'react-native'
import * as SecureStore from 'expo-secure-store'
import * as LocalAuthentication from 'expo-local-authentication'
import { supabase } from '@/lib/supabase'
import { useAuthStore } from '@/stores/authStore'
import { aplicarPerfilMovil, SIN_ACCESO_MOVIL } from '@/lib/rolMovil'
import { mensajeLogin, statusErrorFunction } from '@/lib/errorFunction'
import { esErrorDeRed } from '@/lib/offlineSync'

export const EMAIL_KEY    = 'biometria_email'
export const PASSWORD_KEY = 'biometria_password'

export function useLogin() {
  const [loading, setLoading]                       = useState(false)
  const [error, setError]                           = useState<string | null>(null)
  const [biometriaDisponible, setBiometriaDisponible] = useState(false)
  const [credencialesGuardadas, setCredencialesGuardadas] = useState(false)
  const { setSession, setRol, setRoles, setAvisoAuth } = useAuthStore()

  useEffect(() => {
    void verificarBiometria()
  }, [])

  async function verificarBiometria() {
    const hardware = await LocalAuthentication.hasHardwareAsync()
    const enrolled = await LocalAuthentication.isEnrolledAsync()
    if (!hardware || !enrolled) return

    const savedEmail = await SecureStore.getItemAsync(EMAIL_KEY)
    setBiometriaDisponible(true)
    setCredencialesGuardadas(!!savedEmail)
  }

  async function login(dni: string, password: string): Promise<void> {
    setError(null)
    setAvisoAuth(null)
    if (!dni.trim() || !password) {
      setError(mensajeLogin({ status: 400 }))
      return
    }
    setLoading(true)

    try {
      // login-dni resuelve DNI -> email real (sintético o propio) del lado
      // del servidor y valida la contraseña ahí mismo — el cliente nunca ve
      // el email, sólo recibe los tokens de sesión ya armados.
      const { data: loginData, error: loginError } = await supabase.functions.invoke('login-dni', {
        body: { dni, password },
      })

      // Cada falla dice lo suyo: credenciales, demasiados intentos, servidor
      // o sin red (antes todo era "Credenciales incorrectas").
      if (loginError) {
        const sinRed = (loginError as { name?: string }).name === 'FunctionsFetchError'
        setError(mensajeLogin({ sinRed, status: statusErrorFunction(loginError) }))
        return
      }
      if (!loginData?.access_token || !loginData?.refresh_token) {
        setError(mensajeLogin({ status: 500 }))
        return
      }

      const { data, error: sessionError } = await supabase.auth.setSession({
        access_token: loginData.access_token,
        refresh_token: loginData.refresh_token,
      })

      if (sessionError || !data.session || !data.user) {
        setError(esErrorDeRed(sessionError) ? mensajeLogin({ sinRed: true }) : mensajeLogin({ status: 500 }))
        return
      }

      const { data: profile, error: profileError } = await supabase
        .from('profiles')
        .select('rol, roles')
        .eq('id', data.user.id)
        .single()

      // Sin perfil no hay rol ni pantalla a dónde ir: cerrar la sesión y
      // decirlo, en vez de quedarse en el login sin explicación.
      if (profileError || !profile) {
        await supabase.auth.signOut()
        setError('No pudimos cargar tu perfil. Revisá la conexión y volvé a intentar.')
        return
      }

      // Ofrecer biometría solo si está disponible y no hay credenciales guardadas aún.
      // Se guarda el email real ya resuelto (no el DNI) — loginConBiometria sigue
      // llamando a signInWithPassword directo, sin pasar por login-dni de nuevo.
      if (biometriaDisponible) {
        const existingEmail = await SecureStore.getItemAsync(EMAIL_KEY)
        if (!existingEmail && data.user.email) {
          const emailResuelto = data.user.email
          Alert.alert(
            'Acceso rápido',
            '¿Querés ingresar con huella o Face ID la próxima vez?',
            [
              { text: 'No, gracias', style: 'cancel' },
              {
                text: 'Activar',
                onPress: async () => {
                  await SecureStore.setItemAsync(EMAIL_KEY, emailResuelto)
                  await SecureStore.setItemAsync(PASSWORD_KEY, password)
                  setCredencialesGuardadas(true)
                },
              },
            ],
          )
        }
      }

      // setSession dispara onAuthStateChange en _layout.tsx, que setea rol/roles
      // y registra el push token — centralizado ahí para cubrir también la
      // sesión restaurada al abrir la app, no sólo el login explícito.
      if (!(await aplicarPerfil(data.user.id, profile))) return
      setSession(data.session)
    } catch {
      setError('Ocurrió un error. Intentá de nuevo.')
    } finally {
      setLoading(false)
    }
  }

  // Applies the mobile roles of a freshly loaded profile (lib/rolMovil.ts):
  // drops web-only roles and writes a web-only active rol back as socio. An
  // account with no mobile role is signed out with an explanation (false).
  async function aplicarPerfil(
    userId: string,
    profile: { rol?: string | null; roles?: string[] | null } | null,
  ): Promise<boolean> {
    const movil = await aplicarPerfilMovil(profile ?? {}, nuevoRol =>
      supabase.from('profiles').update({ rol: nuevoRol }).eq('id', userId))
    if (profile && !movil.rol) {
      await supabase.auth.signOut()
      setError(SIN_ACCESO_MOVIL)
      return false
    }
    setRol(movil.rol)
    setRoles(movil.roles)
    return true
  }

  async function loginConBiometria(): Promise<void> {
    setLoading(true)
    setError(null)

    try {
      const result = await LocalAuthentication.authenticateAsync({
        promptMessage: `Ingresá a ${CLUB_CONFIG.nombre}`,
        fallbackLabel: 'Usar contraseña',
        disableDeviceFallback: true,
      })

      if (!result.success) {
        setLoading(false)
        return
      }

      const email    = await SecureStore.getItemAsync(EMAIL_KEY)
      const password = await SecureStore.getItemAsync(PASSWORD_KEY)

      if (!email || !password) {
        setError('No se encontraron credenciales guardadas.')
        setCredencialesGuardadas(false)
        setLoading(false)
        return
      }

      const { data, error: authError } = await supabase.auth.signInWithPassword({ email, password })

      if (authError || !data.session) {
        // Credenciales guardadas ya no son válidas — limpiar y pedir login manual
        await SecureStore.deleteItemAsync(EMAIL_KEY)
        await SecureStore.deleteItemAsync(PASSWORD_KEY)
        setCredencialesGuardadas(false)
        setError('Sesión expirada. Ingresá con tu contraseña.')
        setLoading(false)
        return
      }

      const { data: profile } = await supabase
        .from('profiles')
        .select('rol, roles')
        .eq('id', data.user.id)
        .single()

      if (!(await aplicarPerfil(data.user.id, profile))) return
      setSession(data.session)
    } catch {
      setError('Ocurrió un error. Intentá de nuevo.')
    } finally {
      setLoading(false)
    }
  }

  return {
    login,
    loginConBiometria,
    loading,
    error,
    biometriaDisponible,
    credencialesGuardadas,
  }
}
