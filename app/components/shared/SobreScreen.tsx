import { CLUB_CONFIG } from '@/config/club'
import {
  View, Text, ScrollView, TouchableOpacity,
  ActivityIndicator, StyleSheet, TextInput, Image,
  KeyboardAvoidingView, Platform, Linking, Alert,
} from 'react-native'
import { useState } from 'react'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { useRouter } from 'expo-router'
import { useSobre } from '@/hooks/useSobre'
import { useSignOut } from '@/hooks/useSignOut'
import { useTerminos } from '@/hooks/useTerminos'
import { useTheme } from '@/contexts/ThemeContext'
import { colors as paleta, fonts } from '@/constants/theme'
import { useAuthStore } from '@/stores/authStore'
import { supabase } from '@/lib/supabase'
import { ROL_LABELS, ROL_RUTA_INICIAL, type Rol } from '@/constants/roles'

// Fila "SOLICITAR BAJA DE LA CUENTA" de CUENTA (App Store 5.1.1(v): la baja
// se inicia desde la app). Decisión del club (2026-10-14): el botón abre la
// página pública que explica cómo pedir la baja a Secretaría, en vez de
// mandar la solicitud desde acá. El flujo in-app (useSolicitudBaja, tabla
// solicitudes_baja, lista en el panel de Secretaría) queda en el código sin
// usar, por si se vuelve a habilitar. Se exporta para el Mi perfil del tutor.
export const URL_ELIMINAR_CUENTA = `${CLUB_CONFIG.siteUrl}/eliminar-cuenta`

export function FilaSolicitudBaja() {
  const { colors } = useTheme()
  return (
    <TouchableOpacity
      style={[s.rowBtn, s.bajaBtn, { backgroundColor: colors.card, borderColor: colors.grisClaro }]}
      onPress={() => Linking.openURL(URL_ELIMINAR_CUENTA).catch(() =>
        Alert.alert('No se pudo abrir', `Entrá a ${URL_ELIMINAR_CUENTA} desde el navegador.`))}
      activeOpacity={0.8}
      accessibilityRole="link"
      accessibilityHint="Abre la página que explica cómo pedir la baja"
    >
      <Text style={[s.bajaTexto, { color: colors.texto }]}>SOLICITAR BAJA DE LA CUENTA</Text>
    </TouchableOpacity>
  )
}

// Selector "VISTA ACTIVA" (solo si la cuenta tiene más de un rol). Se exporta
// para el Mi perfil del tutor: un cliente gimnasio que además es tutor tiene
// que poder volver a su propio carnet desde la vista de tutor.
export function SelectorVistaActiva() {
  const router = useRouter()
  const { colors } = useTheme()
  const { rol, roles, setRolActivo } = useAuthStore()
  const [cambiando, setCambiando] = useState(false)

  // The active role lives in profiles.rol (routing, RLS and socios-qr read it),
  // so only switch the local view once the write succeeded.
  async function cambiarRol(nuevoRol: Rol) {
    if (nuevoRol === rol || cambiando) return
    setCambiando(true)
    try {
      const { data: { user } } = await supabase.auth.getUser()
      if (!user) throw new Error('Sin sesión')
      const { error } = await supabase.from('profiles').update({ rol: nuevoRol }).eq('id', user.id)
      if (error) throw error
      setRolActivo(nuevoRol)
      router.replace(ROL_RUTA_INICIAL[nuevoRol] as any)
    } catch {
      Alert.alert('No se pudo cambiar la vista', 'Revisá tu conexión y probá de nuevo.')
    } finally {
      setCambiando(false)
    }
  }

  // Only roles with a mobile label (web-only roles like beneficios never show).
  const rolesMovil = roles.filter(r => Object.prototype.hasOwnProperty.call(ROL_LABELS, r))
  if (rolesMovil.length <= 1) return null

  return (
    <View style={s.section}>
      <Text style={[s.sectionTitle, { color: colors.oro }]}>VISTA ACTIVA</Text>
      <View style={s.rolesRow}>
        {rolesMovil.map((r) => (
          <TouchableOpacity
            key={r}
            style={[
              s.rolBtn,
              { borderColor: r === rol ? colors.oro : colors.grisClaro },
              r === rol && { backgroundColor: colors.oro },
              cambiando && { opacity: 0.6 },
            ]}
            onPress={() => cambiarRol(r)}
            disabled={cambiando}
            activeOpacity={0.8}
            accessibilityRole="button"
            accessibilityState={{ selected: r === rol, disabled: cambiando, busy: cambiando }}
          >
            <Text style={[s.rolBtnTexto, { color: r === rol ? colors.sobreOro : colors.muted }]}>
              {ROL_LABELS[r].toUpperCase()}
            </Text>
          </TouchableOpacity>
        ))}
      </View>
    </View>
  )
}

export function SobreScreen() {
  const insets = useSafeAreaInsets()
  const {
    perfil, loading,
    nombre, setNombre, guardandoNombre, nombreGuardado, guardarNombre,
    enviandoReset, resetEnviado, enviarResetPassword,
    foto, cambiandoFoto, cambiarFoto,
    socioId,
  } = useSobre()
  const { signOut }              = useSignOut()
  const { pdfUrl }               = useTerminos()
  const { colors } = useTheme()

  if (loading) {
    return (
      <View style={[s.root, s.center, { backgroundColor: colors.fondo, paddingTop: insets.top }]}>
        <ActivityIndicator color={colors.oro} />
      </View>
    )
  }

  const rolDisplay = perfil && perfil.divisiones.length === 1
    ? `${perfil.rolLabel.toUpperCase()} · ${perfil.divisiones[0].toUpperCase()}`
    : perfil?.rolLabel.toUpperCase() ?? ''

  const iniciales = (perfil?.nombre ?? '?')
    .split(' ')
    .map(w => w[0])
    .filter(Boolean)
    .slice(0, 2)
    .join('')
    .toUpperCase()

  const border = colors.grisClaro

  return (
    <KeyboardAvoidingView
      style={[s.root, { backgroundColor: colors.fondo, paddingTop: insets.top }]}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
    >
      <ScrollView
        contentContainerStyle={[s.scroll, { paddingBottom: insets.bottom + 40 }]}
        showsVerticalScrollIndicator={false}
        // Sin esto el primer toque en "Guardar" sólo cierra el teclado
        keyboardShouldPersistTaps="handled"
      >

        {/* ── Header ──────────────────────────────────────────────── */}
        <View style={s.headerZone}>
          <Text style={[s.seccion, { color: colors.oro }]}>SECCIÓN · SOBRE</Text>
          <Text style={[s.titulo, { color: colors.texto }]}>Mi perfil</Text>
          <View style={[s.headerLine, { backgroundColor: border }]} />
        </View>

        {/* ── Foto + rol ───────────────────────────────────────────── */}
        <View style={[s.card, { backgroundColor: colors.card }]}>
          <View style={[s.cardAccent, { backgroundColor: colors.oro }]} />
          <TouchableOpacity
            onPress={cambiarFoto}
            style={s.fotoWrap}
            activeOpacity={0.8}
            disabled={cambiandoFoto}
            accessibilityRole="button"
            accessibilityLabel="Cambiar foto de perfil"
            accessibilityState={{ disabled: cambiandoFoto, busy: cambiandoFoto }}
          >
            {cambiandoFoto ? (
              <View style={[s.fotoCirculo, { backgroundColor: colors.grisClaro }]}>
                <ActivityIndicator color={colors.oro} />
              </View>
            ) : foto ? (
              <Image source={{ uri: foto }} style={s.fotoImg} />
            ) : (
              <View style={[s.fotoCirculo, { backgroundColor: colors.grisClaro }]}>
                <Text style={[s.fotoIniciales, { color: colors.oro }]}>{iniciales}</Text>
              </View>
            )}
            {!cambiandoFoto && (
              <View style={[s.fotoBadge, { backgroundColor: colors.oro }]}>
                <Text style={s.fotoBadgeTexto}>✎</Text>
              </View>
            )}
          </TouchableOpacity>
          <Text style={[s.rolLabel, { color: colors.oroHondo }]}>{rolDisplay}</Text>
          {perfil && perfil.divisiones.length > 1 && (
            <Text style={[s.divisionesExtra, { color: colors.muted }]}>
              {perfil.divisiones.join(' · ')}
            </Text>
          )}
        </View>

        {/* ── Selector de rol (solo si hay más de un rol) ─────────── */}
        <SelectorVistaActiva />

        {/* ── Nombre ──────────────────────────────────────────────── */}
        <View style={s.section}>
          <Text style={[s.sectionTitle, { color: colors.oro }]}>NOMBRE</Text>
          <View style={[s.inputRow, { backgroundColor: colors.card, borderColor: border }]}>
            <TextInput
              style={[s.inputField, { color: colors.texto, fontFamily: fonts.cuerpo }]}
              value={nombre}
              onChangeText={setNombre}
              autoCapitalize="words"
              autoCorrect={false}
              placeholderTextColor={colors.muted}
            />
            <TouchableOpacity
              style={[
                s.guardarBtn,
                { backgroundColor: nombreGuardado ? colors.confirmacion : colors.oro, opacity: guardandoNombre ? 0.6 : 1 },
              ]}
              onPress={guardarNombre}
              disabled={guardandoNombre}
              activeOpacity={0.8}
            >
              {guardandoNombre
                ? <ActivityIndicator size="small" color={colors.sobreOro} />
                : <Text style={s.guardarBtnTexto}>{nombreGuardado ? '✓' : 'Guardar'}</Text>
              }
            </TouchableOpacity>
          </View>
          {/* El carnet usa socios.nombre_padron, no este nombre (T12) */}
          {socioId !== null && (
            <Text style={[s.nombreHint, { color: colors.muted }]}>
              En tu carnet figura el nombre del padrón del club.
            </Text>
          )}
        </View>

        {/* ── Seguridad ───────────────────────────────────────────── */}
        <View style={s.section}>
          <Text style={[s.sectionTitle, { color: colors.oro }]}>SEGURIDAD</Text>
          <TouchableOpacity
            style={[s.rowBtn, { backgroundColor: colors.card, borderColor: border, opacity: enviandoReset ? 0.6 : 1 }]}
            onPress={enviarResetPassword}
            disabled={enviandoReset}
            activeOpacity={0.8}
          >
            {enviandoReset
              ? <ActivityIndicator color={colors.oro} />
              : <Text style={[s.rowBtnTexto, { color: resetEnviado ? colors.confirmacion : colors.texto }]}>
                  {resetEnviado ? '✓ Email enviado' : 'Cambiar contraseña'}
                </Text>
            }
          </TouchableOpacity>
        </View>

        {/* ── Cuenta ──────────────────────────────────────────────── */}
        <View style={s.section}>
          <Text style={[s.sectionTitle, { color: colors.oro }]}>CUENTA</Text>
          {!!pdfUrl && (
            <TouchableOpacity
              style={[s.rowBtn, s.terminosBtn, { backgroundColor: colors.card, borderColor: border }]}
              onPress={() => Linking.openURL(pdfUrl).catch(() =>
                Alert.alert('No se pudo abrir', 'Probá de nuevo más tarde.'))}
              activeOpacity={0.8}
              accessibilityRole="link"
            >
              <Text style={[s.rowBtnTexto, { color: colors.texto }]}>Términos y condiciones</Text>
            </TouchableOpacity>
          )}
          <FilaSolicitudBaja />
          <TouchableOpacity
            style={[s.signOutBtn, { borderColor: colors.rojoTexto }]}
            onPress={signOut}
            activeOpacity={0.75}
          >
            <Text style={[s.signOutTexto, { color: colors.rojoTexto }]}>CERRAR SESIÓN</Text>
          </TouchableOpacity>
        </View>

        <Text style={[s.version, { color: colors.muted }]}>{CLUB_CONFIG.appNombre.toUpperCase()} · V1.0</Text>

      </ScrollView>
    </KeyboardAvoidingView>
  )
}

const s = StyleSheet.create({
  root:   { flex: 1 },
  center: { justifyContent: 'center', alignItems: 'center' },
  scroll: { paddingHorizontal: 20 },

  // Header
  headerZone: { paddingTop: 24, paddingBottom: 20 },
  seccion:    { fontFamily: fonts.label, fontSize: 12, letterSpacing: 3, marginBottom: 8 },
  titulo:     { fontFamily: fonts.titulo, fontSize: 32, lineHeight: 38, marginBottom: 20 },
  headerLine: { height: 1 },

  // Foto card
  card:       { marginTop: 24, borderRadius: 2, padding: 24, overflow: 'hidden', alignItems: 'center' },
  cardAccent: { position: 'absolute', top: 0, left: 24, width: 40, height: 3 },
  fotoWrap:   { position: 'relative', marginBottom: 14, marginTop: 8 },
  fotoImg:    { width: 80, height: 80, borderRadius: 40 },
  fotoCirculo: { width: 80, height: 80, borderRadius: 40, justifyContent: 'center', alignItems: 'center' },
  fotoIniciales: { fontFamily: fonts.titulo, fontSize: 28 },
  fotoBadge:    { position: 'absolute', bottom: 0, right: 0, width: 24, height: 24, borderRadius: 12, justifyContent: 'center', alignItems: 'center' },
  fotoBadgeTexto: { fontSize: 14, color: paleta.sobreOro },
  rolLabel:        { fontFamily: fonts.label, fontSize: 13, letterSpacing: 2, marginTop: 4 },
  divisionesExtra: { fontFamily: fonts.label, fontSize: 13, letterSpacing: 1, marginTop: 4 },

  // Sections
  section:      { marginTop: 28 },
  sectionTitle: { fontFamily: fonts.label, fontSize: 12, letterSpacing: 3, marginBottom: 10 },

  // Nombre
  inputRow:        { flexDirection: 'row', alignItems: 'center', borderRadius: 2, borderWidth: 1, overflow: 'hidden' },
  inputField:      { flex: 1, paddingHorizontal: 16, paddingVertical: 14, fontSize: 17 },
  guardarBtn:      { paddingHorizontal: 16, paddingVertical: 14, justifyContent: 'center', alignItems: 'center', minWidth: 80 },
  guardarBtnTexto: { fontFamily: fonts.label, fontSize: 13, letterSpacing: 1, color: paleta.sobreOro },
  nombreHint:      { fontFamily: fonts.cuerpo, fontStyle: 'italic', fontSize: 14, lineHeight: 20, marginTop: 8 },

  // Seguridad
  rowBtn:      { borderRadius: 2, borderWidth: 1, paddingVertical: 16, paddingHorizontal: 20, alignItems: 'center' },
  rowBtnTexto: { fontFamily: fonts.cuerpo, fontSize: 16 },
  terminosBtn: { marginBottom: 10 },
  bajaBtn:     { marginBottom: 10 },
  bajaTexto:   { fontFamily: fonts.label, fontSize: 14, letterSpacing: 2, textAlign: 'center' },

  // Cuenta
  signOutBtn:   { borderWidth: 1.5, paddingVertical: 16, alignItems: 'center', borderRadius: 2 },
  signOutTexto: { fontFamily: fonts.label, fontSize: 14, letterSpacing: 3 },

  // Selector de rol
  rolesRow:    { flexDirection: 'row', gap: 8, flexWrap: 'wrap' },
  rolBtn:      { borderWidth: 1.5, borderRadius: 2, paddingVertical: 10, paddingHorizontal: 16 },
  rolBtnTexto: { fontFamily: fonts.label, fontSize: 13, letterSpacing: 2 },

  // Footer
  version: { fontFamily: fonts.label, fontSize: 12, letterSpacing: 2, textAlign: 'center', marginTop: 40 },
})
