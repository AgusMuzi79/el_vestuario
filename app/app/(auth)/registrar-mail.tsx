import { CLUB_CONFIG } from '@/config/club'
import { useState } from 'react'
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
import { useRegistrarMail } from '@/hooks/useRegistrarMail'
import { useAuthStore } from '@/stores/authStore'
import { ROL_RUTA_INICIAL } from '@/constants/roles'
import { colors, fonts } from '@/constants/theme'

export default function RegistrarMailScreen() {
  const [email, setEmail] = useState('')
  const { guardar, omitir, guardando, omitiendo, error } = useRegistrarMail()
  const router = useRouter()
  const rol = useAuthStore(s => s.rol)

  const irALaApp = () => { if (rol) router.replace(ROL_RUTA_INICIAL[rol]) }

  const handleGuardar = async () => {
    const ok = await guardar(email)
    if (ok) irALaApp()
  }

  const handleOmitir = async () => {
    const ok = await omitir()
    if (ok) irALaApp()
  }

  return (
    <KeyboardAvoidingView
      style={styles.kav}
      behavior={Platform.OS === 'ios' ? 'padding' : 'height'}
    >
      <ScrollView contentContainerStyle={styles.scrollContent} keyboardShouldPersistTaps="handled">
        <View style={styles.container}>

          <Text style={styles.clubName}>{`${CLUB_CONFIG.nombre.toUpperCase()} · EST. ${CLUB_CONFIG.fundacion}`}</Text>
          <Text style={styles.title}>Registrá{'\n'}tu mail</Text>
          <View style={styles.divider} />
          <Text style={styles.subtitle}>
            Tu cuenta todavía no tiene un mail propio cargado. Registrá uno real para
            poder recibir avisos del club y para que te sea más fácil ingresar. Podés
            hacerlo ahora o más tarde desde "Mi Perfil".
          </Text>

          <Text style={styles.label}>TU MAIL</Text>
          <TextInput
            style={styles.input}
            value={email}
            onChangeText={setEmail}
            placeholder="tu-mail@ejemplo.com"
            placeholderTextColor={colors.muted}
            autoCapitalize="none"
            autoCorrect={false}
            keyboardType="email-address"
            accessibilityLabel="Tu mail"
            textContentType="emailAddress"
            autoComplete="email"
            returnKeyType="go"
            onSubmitEditing={() => {
              if (email.trim() && !guardando && !omitiendo) void handleGuardar()
            }}
          />

          {error !== null && (
            <View style={styles.errorBanner}>
              <Text style={styles.errorText}>{error}</Text>
            </View>
          )}

          <TouchableOpacity
            style={[styles.button, (!email.trim() || guardando) && styles.buttonDisabled]}
            onPress={handleGuardar}
            disabled={!email.trim() || guardando || omitiendo}
            activeOpacity={0.85}
          >
            {guardando
              ? <ActivityIndicator color={colors.sobreOro} size="small" />
              : <Text style={styles.buttonText}>GUARDAR →</Text>
            }
          </TouchableOpacity>

          <TouchableOpacity
            style={styles.skipButton}
            onPress={handleOmitir}
            disabled={guardando || omitiendo}
            activeOpacity={0.7}
            accessibilityRole="button"
            accessibilityLabel="Ahora no"
          >
            {omitiendo
              ? <ActivityIndicator color={colors.textoSecundario} size="small" />
              : <Text style={styles.skipButtonText}>Ahora no</Text>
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
    fontSize: 36,
    color: colors.texto,
    marginBottom: 16,
    lineHeight: 42,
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
    borderWidth: 1,
    borderColor: colors.borde,
    borderRadius: 4,
    paddingHorizontal: 16,
    paddingVertical: 14,
    fontFamily: fonts.cuerpo,
    fontSize: 17,
    color: colors.texto,
    marginBottom: 20,
  },
  button: {
    backgroundColor: colors.oro,
    paddingVertical: 16,
    alignItems: 'center',
    borderRadius: 4,
  },
  buttonDisabled: {
    opacity: 0.4,
  },
  buttonText: {
    fontFamily: fonts.label,
    fontSize: 14,
    letterSpacing: 2.5,
    color: colors.sobreOro,
  },
  skipButton: {
    marginTop: 8,
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 12,
    minHeight: 44,
  },
  skipButtonText: {
    fontFamily: fonts.cuerpo,
    fontSize: 15,
    fontStyle: 'italic',
    color: colors.textoSecundario,
    textDecorationLine: 'underline',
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
    textAlign: 'center',
    color: colors.texto,
  },
  footer: {
    fontFamily: fonts.label,
    textAlign: 'center',
    fontSize: 12,
    letterSpacing: 1.5,
    color: '#9B9A8F',
    marginTop: 48,
  },
})
