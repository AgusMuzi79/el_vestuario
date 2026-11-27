import { CLUB_CONFIG } from '@/config/club'
import { useState, useEffect, useRef } from 'react'
import {
  View,
  Text,
  TextInput,
  TouchableOpacity,
  ActivityIndicator,
  KeyboardAvoidingView,
  Platform,
  ScrollView,
  StyleSheet,
} from 'react-native'
import { useRouter } from 'expo-router'
import { BotonVerPassword } from '@/components/ui/BotonVerPassword'
import { ErrorCampo } from '@/components/ui/ErrorCampo'
import {
  erroresVisibles, hayErrores, todosTocados, validarFormRegistro,
  type CampoRegistro, type Tocados,
} from '@/lib/validacionAuth'
import { supabase } from '@/lib/supabase'
import { useAuthStore } from '@/stores/authStore'
import { ROL_RUTA_INICIAL, type Rol } from '@/constants/roles'
import { normalizarRolesMovil } from '@/lib/rolMovil'
import { MIN_PASSWORD, mensajeErrorAuth } from '@/lib/errorFunction'
import { colors, fonts } from '@/constants/theme'

const PLACEHOLDER = '#9B9A8F'
const CAMPOS_REGISTRO: readonly CampoRegistro[] = ['nombre', 'password', 'confirmacion']

export default function RegistroScreen() {
  const router              = useRouter()
  const { session, setNuevoUsuario } = useAuthStore()

  const [cargando, setCargando]               = useState(true)
  const [nombre, setNombre]                   = useState('')
  const [nombreOriginal, setNombreOriginal]   = useState('')
  const [rol, setRol]                         = useState<Rol | null>(null)
  const [password, setPassword]               = useState('')
  const [confirmacion, setConfirmacion]       = useState('')
  const [mostrarPassword, setMostrarPassword] = useState(false)
  const passwordRef                           = useRef<TextInput>(null)
  const confirmacionRef                       = useRef<TextInput>(null)
  const [loading, setLoading]                 = useState(false)
  const [error, setError]                     = useState<string | null>(null)
  const [tocados, setTocados]                 = useState<Tocados<CampoRegistro>>({})

  useEffect(() => {
    void cargarPerfil()
  }, [])

  async function cargarPerfil() {
    if (!session?.user) { setCargando(false); return }
    const { data } = await supabase
      .from('profiles')
      .select('nombre, rol, roles')
      .eq('id', session.user.id)
      .single()
    if (data) {
      setNombre(data.nombre ?? '')
      setNombreOriginal(data.nombre ?? '')
      // Same mobile view as the root layout (web-only roles have no route here).
      setRol(normalizarRolesMovil(data.rol, data.roles).rol)
    }
    setCargando(false)
  }

  // Errores por campo (lib/validacionAuth.ts): se muestran al salir del campo
  // y todos al enviar. Las contraseñas se validan sin espacios en los bordes,
  // igual que se guardan.
  const valores = { nombre, password: password.trim(), confirmacion: confirmacion.trim() }
  const errs = erroresVisibles(validarFormRegistro(valores), tocados)
  const tocar = (campo: CampoRegistro) => setTocados(t => (t[campo] ? t : { ...t, [campo]: true }))

  async function guardar() {
    const nombreTrim = nombre.trim()
    const pass       = valores.password

    setTocados(todosTocados(CAMPOS_REGISTRO))
    setError(null)
    if (hayErrores(validarFormRegistro(valores))) return

    setLoading(true)

    const { error: passErr } = await supabase.auth.updateUser({ password: pass })
    if (passErr) { setError(mensajeErrorAuth(passErr, 'No se pudo guardar la contraseña. Probá de nuevo.')); setLoading(false); return }

    if (nombreTrim !== nombreOriginal && session?.user) {
      await supabase
        .from('profiles')
        .update({ nombre: nombreTrim })
        .eq('id', session.user.id)
    }

    setNuevoUsuario(false)
    setLoading(false)
    router.replace((rol ? ROL_RUTA_INICIAL[rol] : '/(auth)/login') as Parameters<typeof router.replace>[0])
  }

  if (cargando) {
    return (
      <View style={styles.loadingWrap}>
        <ActivityIndicator color={colors.oro} />
      </View>
    )
  }

  return (
    <KeyboardAvoidingView
      style={styles.kav}
      behavior={Platform.OS === 'ios' ? 'padding' : 'height'}
    >
      <ScrollView contentContainerStyle={styles.scrollContent} keyboardShouldPersistTaps="handled">
        <View style={styles.container}>

          <Text style={styles.clubName}>{`${CLUB_CONFIG.nombre.toUpperCase()} · EST. ${CLUB_CONFIG.fundacion}`}</Text>
          <Text style={styles.title}>{CLUB_CONFIG.appNombre}</Text>
          <View style={styles.divider} />
          <Text style={styles.subtitle}>Bienvenido. Confirmá tu nombre y elegí una contraseña de acceso.</Text>

          {/* Nombre */}
          <View style={styles.fieldWrap}>
            <Text style={styles.label}>NOMBRE COMPLETO</Text>
            <TextInput
              style={[styles.input, !!errs.nombre && styles.inputConError]}
              value={nombre}
              onChangeText={setNombre}
              onBlur={() => tocar('nombre')}
              autoCapitalize="words"
              autoCorrect={false}
              placeholder="Tu nombre completo"
              placeholderTextColor={PLACEHOLDER}
              editable={!loading}
              accessibilityLabel="Nombre completo"
              textContentType="name"
              autoComplete="name"
              returnKeyType="next"
              submitBehavior="submit"
              onSubmitEditing={() => passwordRef.current?.focus()}
            />
            <ErrorCampo mensaje={errs.nombre} />
          </View>

          {/* Contraseña */}
          <View style={styles.fieldWrap}>
            <Text style={styles.label}>NUEVA CONTRASEÑA</Text>
            <View style={styles.passwordRow}>
              <TextInput
                ref={passwordRef}
                style={[styles.passwordInput, !!errs.password && styles.inputConError]}
                value={password}
                onChangeText={setPassword}
                onBlur={() => tocar('password')}
                secureTextEntry={!mostrarPassword}
                placeholder={`Mínimo ${MIN_PASSWORD} caracteres`}
                placeholderTextColor={PLACEHOLDER}
                editable={!loading}
                accessibilityLabel="Nueva contraseña"
                textContentType="newPassword"
                autoComplete="new-password"
                passwordRules={`minlength: ${MIN_PASSWORD};`}
                autoCapitalize="none"
                returnKeyType="next"
                submitBehavior="submit"
                onSubmitEditing={() => confirmacionRef.current?.focus()}
              />
              <BotonVerPassword
                style={styles.eyeButton}
                visible={mostrarPassword}
                onToggle={() => setMostrarPassword(v => !v)}
              />
            </View>
            <ErrorCampo mensaje={errs.password} />
          </View>

          {/* Confirmar */}
          <View style={styles.fieldWrapLast}>
            <Text style={styles.label}>CONFIRMAR CONTRASEÑA</Text>
            <TextInput
              ref={confirmacionRef}
              style={[styles.input, !!errs.confirmacion && styles.inputConError]}
              value={confirmacion}
              onChangeText={setConfirmacion}
              onBlur={() => tocar('confirmacion')}
              secureTextEntry={!mostrarPassword}
              placeholder="Repetí tu contraseña"
              placeholderTextColor={PLACEHOLDER}
              editable={!loading}
              accessibilityLabel="Confirmar contraseña"
              textContentType="newPassword"
              autoComplete="new-password"
              passwordRules={`minlength: ${MIN_PASSWORD};`}
              autoCapitalize="none"
              returnKeyType="go"
              onSubmitEditing={() => { if (!loading) void guardar() }}
            />
            <ErrorCampo mensaje={errs.confirmacion} />
          </View>

          {error !== null && (
            <View style={styles.errorBanner}>
              <Text style={styles.errorText}>{error}</Text>
            </View>
          )}

          <TouchableOpacity
            style={[styles.button, loading && styles.buttonLoading]}
            onPress={guardar}
            disabled={loading}
            activeOpacity={0.85}
          >
            {loading
              ? <ActivityIndicator color={colors.oro} size="small" />
              : <Text style={styles.buttonText}>INGRESAR AL SISTEMA →</Text>
            }
          </TouchableOpacity>

          <Text style={styles.footer}>{CLUB_CONFIG.appNombre.toUpperCase()} · V1.0</Text>

        </View>
      </ScrollView>
    </KeyboardAvoidingView>
  )
}

const styles = StyleSheet.create({
  kav:           { flex: 1, backgroundColor: colors.fondo },
  scrollContent: { flexGrow: 1 },
  loadingWrap: {
    flex: 1, backgroundColor: colors.fondo,
    justifyContent: 'center', alignItems: 'center',
  },
  container: {
    flex: 1,
    justifyContent: 'center',
    paddingHorizontal: 32,
    paddingVertical: 64,
  },
  clubName: {
    textAlign: 'center',
    fontFamily: fonts.label,
    fontSize: 13,
    letterSpacing: 2.5,
    color: colors.oro,
    marginBottom: 10,
  },
  title: {
    textAlign: 'center',
    fontFamily: fonts.titulo,
    fontSize: 48,
    color: colors.texto,
    marginBottom: 16,
    lineHeight: 54,
  },
  divider: {
    height: 1,
    backgroundColor: colors.borde,
    marginBottom: 24,
  },
  subtitle: {
    textAlign: 'center',
    fontFamily: fonts.cuerpo,
    fontStyle: 'italic',
    fontSize: 15,
    color: colors.textoSecundario,
    lineHeight: 20,
    marginBottom: 36,
  },
  fieldWrap: {
    marginBottom: 28,
  },
  fieldWrapLast: {
    marginBottom: 32,
  },
  label: {
    fontFamily: fonts.label,
    fontSize: 13,
    letterSpacing: 2,
    color: colors.texto,
    marginBottom: 8,
  },
  input: {
    fontFamily: fonts.cuerpo,
    fontSize: 18,
    color: colors.texto,
    paddingVertical: 8,
    borderBottomWidth: 1,
    borderBottomColor: colors.oro,
    backgroundColor: 'transparent',
  },
  inputConError: {
    borderBottomColor: colors.rojoTexto,
  },
  passwordRow: {
    flexDirection: 'row',
    alignItems: 'center',
  },
  passwordInput: {
    flex: 1,
    fontFamily: fonts.cuerpo,
    fontSize: 18,
    color: colors.texto,
    paddingVertical: 8,
    borderBottomWidth: 1,
    borderBottomColor: colors.oro,
    backgroundColor: 'transparent',
  },
  eyeButton: {
    paddingBottom: 4,
    paddingLeft: 8,
  },
  button: {
    backgroundColor: colors.oro,
    paddingVertical: 16,
    alignItems: 'center',
    borderRadius: 4,
  },
  buttonLoading: {
    backgroundColor: '#333',
  },
  buttonText: {
    fontFamily: fonts.label,
    fontSize: 14,
    letterSpacing: 2.5,
    color: colors.sobreOro,
  },
  errorBanner: {
    backgroundColor: colors.card,
    borderWidth: 1,
    borderColor: colors.rojoTexto,
    borderRadius: 6,
    paddingHorizontal: 16,
    paddingVertical: 12,
    marginBottom: 16,
  },
  errorText: {
    fontFamily: fonts.cuerpo,
    fontSize: 15,
    color: colors.texto,
    textAlign: 'center',
  },
  footer: {
    fontFamily: fonts.label,
    textAlign: 'center',
    fontSize: 12,
    letterSpacing: 1.5,
    color: PLACEHOLDER,
    marginTop: 48,
  },
})
