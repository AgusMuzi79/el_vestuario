import { CLUB_CONFIG } from '@/config/club'
import {
  View, Text, StyleSheet, ScrollView, ActivityIndicator,
  TouchableOpacity, Modal, Image, Dimensions, StatusBar, RefreshControl,
} from 'react-native'
import { useRef, useState, useCallback } from 'react'
import { Feather } from '@expo/vector-icons'
const LOGO = require('@/assets/images/logo.png')
import { useRouter, type Href } from 'expo-router'
import { useScrollToTop } from '@react-navigation/native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { Header } from '@/components/shared/Header'
import { QRCarnet, CuentaRegresivaQR } from '@/components/socio/CarnetQR'
import { TutorMenorSelector } from '@/components/shared/TutorMenorSelector'
import { useCarnet, useDependientesMenores } from '@/hooks/useCarnet'
import { useSocioObjetivo } from '@/hooks/useSocioObjetivo'
import { useBeneficios, useGrupoBeneficios } from '@/hooks/useBeneficios'
import { colors, fonts } from '@/constants/theme'

// ─── Helpers ─────────────────────────────────────────────────────────────────

function formatCodigo(code: string): string {
  return code.length === 6 ? `${code.slice(0, 3)} · ${code.slice(3)}` : code
}

function fechaEdicion(): string {
  const d    = new Date()
  const dias = ['DOM', 'LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB']
  const dd   = String(d.getDate()).padStart(2, '0')
  const mm   = String(d.getMonth() + 1).padStart(2, '0')
  const yy   = String(d.getFullYear()).slice(2)
  return `${dias[d.getDay()]} ${dd}.${mm}.${yy}`
}

const ESTADO_COLOR: Record<string, string> = {
  activo:   colors.estadoActivo,
  moroso:   colors.rojoUrgente,
  pendiente: colors.estadoPendiente,
  inactivo:  colors.rojoUrgente,
}
const ESTADO_LABEL: Record<string, string> = {
  activo:   'ACTIVO',
  moroso:   'MOROSO',
  pendiente: 'PENDIENTE',
  inactivo:  'INACTIVO',
}

// El badge del carnet no es socios.estado tal cual: un socio 'activo' con
// semáforo 'rojo' (2+ períodos impagos, ver importador de deuda NUVIX) se
// muestra como 'moroso' en rojo. pendiente/inactivo no se tocan.
function estadoVisual(data: { estado: string; semaforo: string | null }): string {
  if (data.estado === 'activo' && data.semaforo === 'rojo') return 'moroso'
  return data.estado
}

// Texto del badge de estado: oscuro sobre verde / naranja (el blanco no llega
// a 4.5:1), blanco sobre rojo (MOROSO / INACTIVO, 4.82).
function estadoTextoColor(estado: string): string {
  return estado === 'activo' || estado === 'pendiente' ? colors.sobreOro : colors.blanco
}

// ─── Tarjeta física ───────────────────────────────────────────────────────────

// Ancho máximo para que en iPad (supportsTablet) no se estire a ~720pt.
const CARD_WIDTH  = Math.min(Dimensions.get('window').width - 48, 420)
const CARD_HEIGHT = Math.round(CARD_WIDTH * 0.63) // proporción ID card 85.6×54mm

const ESTADO_BG: Record<string, string> = {
  activo:    colors.estadoActivo,
  moroso:    colors.rojoUrgente,
  pendiente: colors.estadoPendiente,
  inactivo:  colors.rojoUrgente,
}

const ROL_LABEL: Record<string, string> = {
  socio:        'SOCIO',
  entrenador:   'ENTRENADOR',
  coordinador:  'COORDINADOR',
  manager:      'MANAGER',
  secretaria:   'SECRETARÍA',
  porteria:     'GIMNASIO',
  subcomision:  'SUBCOMISIÓN',
  admin:        'ADMIN',
}

function RolesChips({ roles }: { roles: string[] }) {
  const visibles = roles.filter(r => r !== 'socio')
  if (visibles.length === 0) return <Text style={tm.rolText}>SOCIO</Text>
  return (
    <View style={tm.rolesRow}>
      {visibles.map(r => (
        <View key={r} style={tm.rolChip}>
          <Text style={tm.rolChipText}>{ROL_LABEL[r] ?? r.toUpperCase()}</Text>
        </View>
      ))}
    </View>
  )
}

function TarjetaFisicaModal({
  visible,
  data,
  onClose,
}: {
  visible: boolean
  data: import('@/hooks/useCarnet').CarnetData
  onClose: () => void
}) {
  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={onClose}>
      <StatusBar backgroundColor="rgba(0,0,0,0.88)" />
      <View style={tm.overlay}>
        <TouchableOpacity style={tm.overlayBg} activeOpacity={1} onPress={onClose} />

        <View style={tm.sheet}>
          {/* Tarjeta */}
          {/* minHeight (no height): con letra grande del sistema la tarjeta crece en vez de recortar */}
          <View style={[tm.card, { width: CARD_WIDTH, minHeight: CARD_HEIGHT }]}>

            {/* Franja superior */}
            <View style={tm.cardHeader}>
              <Text style={tm.cardClub}>{CLUB_CONFIG.nombre.toUpperCase()}</Text>
              <Text style={tm.cardYear}>{new Date().getFullYear()}</Text>
            </View>

            {/* Cuerpo: foto + datos */}
            <View style={tm.cardBody}>
              {/* Foto */}
              {data.fotoUrl ? (
                <Image source={{ uri: data.fotoUrl }} style={tm.foto} />
              ) : (
                <View style={[tm.foto, tm.fotoPlaceholder]}>
                  <Feather name="user" size={28} color={colors.oroHondo} />
                </View>
              )}

              {/* Datos */}
              <View style={tm.datosCol}>
                <Text style={tm.nombre} numberOfLines={2} adjustsFontSizeToFit>
                  {data.nombre}
                </Text>
                <View style={tm.numRow}>
                  <Text style={tm.numLabel}>Nº </Text>
                  <Text style={tm.numValue}>{data.numero_socio}</Text>
                </View>
                <View style={tm.dividerLine} />
                <Text style={tm.categoriaText}>{data.categoria.toUpperCase()}</Text>

                {/* División y deporte */}
                {data.division && (
                  <Text style={tm.divisionText}>
                    {data.deporte ? `${data.deporte.toUpperCase()} · ` : ''}{data.division.toUpperCase()}
                  </Text>
                )}

                {/* Roles */}
                <RolesChips roles={data.roles} />

                <View style={[tm.estadoChip, { backgroundColor: ESTADO_BG[estadoVisual(data)] ?? '#555' /* único: estado desconocido */ }]}>
                  <Text style={[tm.estadoChipText, { color: estadoTextoColor(estadoVisual(data)) }]}>
                    {ESTADO_LABEL[estadoVisual(data)] ?? estadoVisual(data).toUpperCase()}
                  </Text>
                </View>
              </View>
            </View>

            {/* Logo esquina inferior derecha */}
            <Image source={LOGO} style={tm.logoEsquina} resizeMode="contain" />

            {/* Franja inferior */}
            <View style={tm.cardFooter}>
              <Text style={tm.cardFooterText}>CARNET DE SOCIO</Text>
            </View>
          </View>

          <TouchableOpacity style={tm.cerrarBtn} onPress={onClose} activeOpacity={0.75}>
            <Text style={tm.cerrarText}>CERRAR</Text>
          </TouchableOpacity>
        </View>
      </View>
    </Modal>
  )
}

// ─── Screen ───────────────────────────────────────────────────────────────────

export default function CarnetScreen() {
  const scrollRef = useRef<ScrollView>(null)
  useScrollToTop(scrollRef)
  const router = useRouter()
  const insets = useSafeAreaInsets()
  const { dependientes } = useDependientesMenores()
  const [verComoId, setVerComoId] = useState<string | null>(null)
  // Tutor (also served from app/(tutor)/carnet.tsx): always the selected minor's
  // carnet. For every other role socioIdTutor is undefined -> unchanged.
  const { esTutor, socioId: socioIdTutor } = useSocioObjetivo()
  const { loading, error, data, refresh, avisoSinConexion } = useCarnet(socioIdTutor ?? verComoId ?? undefined)
  const esCarnetAjeno = esTutor || !!verComoId
  const [verTarjeta,  setVerTarjeta]  = useState(false)
  const [refreshing,  setRefreshing]  = useState(false)
  // Club de beneficios banner: hidden while loading, on error or with none.
  const { beneficios, error: errorBeneficios } = useBeneficios()
  const grupoBeneficios = useGrupoBeneficios()
  const cantBeneficios = errorBeneficios ? 0 : beneficios.length

  const handleRefresh = useCallback(async () => {
    setRefreshing(true)
    await refresh()
    setRefreshing(false)
  }, [refresh])

  return (
    <ScrollView
      ref={scrollRef}
      style={s.root}
      contentContainerStyle={[s.scrollContent, { paddingTop: insets.top }]}
      showsVerticalScrollIndicator={false}
      refreshControl={
        <RefreshControl
          refreshing={refreshing}
          onRefresh={handleRefresh}
          tintColor={colors.oro}
          colors={[colors.oro]}
        />
      }
    >
      <Header />

      <View style={s.edicionBar}>
        <Text style={s.edicionLabel}>SECCIÓN · SOCIOS</Text>
        <Text style={s.edicionFecha}>{fechaEdicion()}</Text>
      </View>

      <View style={s.saludoContainer}>
        <Text style={s.saludoTexto}>
          {esCarnetAjeno ? 'Carnet' : 'Tu carnet'}{data ? `, ${data.nombre.split(' ')[0]}.` : '.'}
        </Text>
        <View style={s.divider} />
      </View>

      <TutorMenorSelector />

      {/* ── Selector "MI CARNET" / dependientes menores de 13 a cargo ── */}
      {!esTutor && dependientes.length > 0 && (
        <View style={s.familiaRow}>
          <TouchableOpacity
            style={[s.familiaChip, !verComoId && s.familiaChipActivo]}
            onPress={() => setVerComoId(null)}
            activeOpacity={0.75}
            accessibilityRole="button"
            accessibilityState={{ selected: !verComoId }}
          >
            <Text style={[s.familiaChipTexto, !verComoId && s.familiaChipTextoActivo]}>MI CARNET</Text>
          </TouchableOpacity>
          {dependientes.map(d => (
            <TouchableOpacity
              key={d.id}
              style={[s.familiaChip, verComoId === d.id && s.familiaChipActivo]}
              onPress={() => setVerComoId(d.id)}
              activeOpacity={0.75}
              accessibilityRole="button"
              accessibilityLabel={`Carnet de ${d.nombre}`}
              accessibilityState={{ selected: verComoId === d.id }}
            >
              <Text style={[s.familiaChipTexto, verComoId === d.id && s.familiaChipTextoActivo]} numberOfLines={1}>
                {d.nombre.split(' ')[0]}
              </Text>
            </TouchableOpacity>
          ))}
        </View>
      )}

      {loading ? (
        <ActivityIndicator color={colors.oro} style={s.activityIndicator} />
      ) : error ? (
        <View style={s.errorContainer}>
          <Text style={s.errorText}>{error}</Text>
          <TouchableOpacity
            onPress={handleRefresh}
            disabled={refreshing}
            style={s.reintentarBtn}
            activeOpacity={0.8}
          >
            {refreshing
              ? <ActivityIndicator color={colors.oro} size="small" />
              : <Text style={s.reintentarTexto}>Reintentar</Text>}
          </TouchableOpacity>
        </View>
      ) : data ? (
        <>
          {/* ── SIN CONEXIÓN: el QR sigue rotando; los datos son de la última lectura ── */}
          {avisoSinConexion && (
            <View style={[s.banner, s.bannerSinConexion]} accessibilityRole="alert">
              <Feather name="wifi-off" size={14} color={colors.texto} />
              <Text style={s.bannerText}>{avisoSinConexion}</Text>
            </View>
          )}

          {/* ── AVISO: falta foto de perfil (solo mi propio carnet — no hay
              forma de subirle la foto a un dependiente todavía) ── */}
          {!esCarnetAjeno && !data.fotoUrl && (
            <TouchableOpacity
              style={[s.banner, s.bannerFoto]}
              onPress={() => router.navigate('/(socio)/sobre')}
              activeOpacity={0.8}
            >
              <Feather name="camera" size={14} color={colors.sobreOro} />
              <Text style={[s.bannerText, { color: colors.sobreOro }]}>
                Todavía no subiste tu foto de perfil. Tocá para subirla desde Mi Perfil.
              </Text>
            </TouchableOpacity>
          )}

          {/* ── CARNET DIGITAL ── */}
          <View style={s.section}>
            <View style={s.secRow}>
              <Text style={s.secTitle}>CARNET DIGITAL</Text>
              <View style={s.secLine} />
            </View>

            <View style={s.carnetCard}>
              {/* Número de socio */}
              <Text style={s.numLabel}>Nº DE SOCIO</Text>
              <Text style={s.numValue}>{data.numero_socio}</Text>

              {/* QR Code */}
              <View style={s.qrWrapper}>
                <QRCarnet value={data.qrContent} />
              </View>

              {/* Countdown — con su propio intervalo (no re-renderiza la pantalla) */}
              <CuentaRegresivaQR />

              {/* Estado */}
              <View style={[s.estadoBadge, { backgroundColor: ESTADO_COLOR[estadoVisual(data)] ?? colors.grisClaro }]}>
                <Text style={[s.estadoText, { color: estadoTextoColor(estadoVisual(data)) }]}>
                  {ESTADO_LABEL[estadoVisual(data)] ?? estadoVisual(data).toUpperCase()}
                </Text>
              </View>

              <Text style={s.categoriaText}>
                CATEGORÍA: {data.categoria.toUpperCase()}
              </Text>
            </View>
          </View>

          {/* ── VER CARNET FÍSICO ── */}
          <TouchableOpacity
            style={s.verCarnetBtn}
            onPress={() => setVerTarjeta(true)}
            activeOpacity={0.8}
          >
            <Feather name="credit-card" size={14} color={colors.oro} />
            <Text style={s.verCarnetText}>VER CARNET</Text>
          </TouchableOpacity>

          {/* ── CLUB DE BENEFICIOS ── */}
          {cantBeneficios > 0 && (
            <TouchableOpacity
              style={s.beneficiosCard}
              onPress={() => router.navigate(`${grupoBeneficios}/beneficios` as Href)}
              activeOpacity={0.8}
              accessibilityRole="button"
              accessibilityLabel={`Tus beneficios, ${cantBeneficios} ${cantBeneficios === 1 ? 'local adherido' : 'locales adheridos'}`}
            >
              <Feather name="gift" size={22} color={colors.oro} />
              <View style={s.beneficiosTextos}>
                <Text style={s.beneficiosTitulo}>Tus beneficios</Text>
                <Text style={s.beneficiosSub}>
                  {cantBeneficios} {cantBeneficios === 1 ? 'local adherido' : 'locales adheridos'}
                </Text>
              </View>
              <Feather name="chevron-right" size={18} color={colors.muted} />
            </TouchableOpacity>
          )}

          {/* ── CÓDIGO MANUAL ── */}
          <View style={s.sectionCodigo}>
            <View style={s.secRow}>
              <Text style={s.secTitle}>CÓDIGO MANUAL · CAMBIA CADA MINUTO</Text>
              <View style={s.secLine} />
            </View>
            <Text style={s.codigoHint}>
              Si la cámara no lee tu QR, en el lector elegí «Ingresar código» y escribí (o dictá) tu Nº de socio y este código.
            </Text>
            <Text style={s.codigoValue}>
              {formatCodigo(data.code)}
            </Text>
          </View>
          <TarjetaFisicaModal
            visible={verTarjeta}
            data={data}
            onClose={() => setVerTarjeta(false)}
          />
        </>
      ) : null}
    </ScrollView>
  )
}

// ─── Styles ───────────────────────────────────────────────────────────────────

const s = StyleSheet.create({
  root:          { flex: 1, backgroundColor: colors.fondo },
  scrollContent: { paddingBottom: 60 },
  activityIndicator: { marginTop: 60 },

  edicionBar: {
    flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center',
    paddingHorizontal: 20, paddingVertical: 10, backgroundColor: colors.tinta,
  },
  edicionLabel: {
    fontFamily: fonts.label, fontSize: 12, letterSpacing: 2,
    textTransform: 'uppercase', color: colors.oroSobreClaro,
  },
  edicionFecha: {
    fontFamily: fonts.label, fontSize: 12, letterSpacing: 1.5,
    textTransform: 'uppercase', color: colors.grisClaro,
  },

  saludoContainer: { paddingHorizontal: 20, paddingTop: 18, paddingBottom: 4 },
  saludoTexto:     { fontFamily: fonts.titulo, fontSize: 32, color: colors.texto, marginBottom: 14 },
  divider:         { height: 1, backgroundColor: colors.borde },

  familiaRow: {
    flexDirection: 'row', flexWrap: 'wrap', gap: 8,
    paddingHorizontal: 20, paddingTop: 14,
  },
  familiaChip: {
    paddingHorizontal: 14, paddingVertical: 8, borderRadius: 22, minHeight: 44, justifyContent: 'center',
    backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.borde,
  },
  familiaChipActivo: {
    backgroundColor: colors.oro + '33', borderColor: colors.oro,
  },
  familiaChipTexto: {
    fontFamily: fonts.label, fontSize: 12, letterSpacing: 1.5,
    textTransform: 'uppercase', color: colors.muted,
  },
  familiaChipTextoActivo: {
    color: colors.oro,
  },

  banner: {
    flexDirection: 'row', alignItems: 'center', gap: 10,
    paddingHorizontal: 14, paddingVertical: 10, borderRadius: 4,
    marginHorizontal: 20, marginTop: 14,
  },
  bannerFoto:  { backgroundColor: colors.estadoPendiente },
  bannerSinConexion: { backgroundColor: colors.card, borderWidth: 1, borderColor: colors.borde },
  bannerText:  { fontFamily: fonts.label, fontSize: 13, letterSpacing: 1, flex: 1, color: colors.texto },

  section:      { paddingHorizontal: 20, paddingTop: 22 },
  sectionCodigo:{ paddingHorizontal: 20, paddingTop: 22, marginTop: 18 },
  secRow:   { flexDirection: 'row', alignItems: 'center', marginBottom: 16, gap: 10 },
  secTitle: { fontFamily: fonts.label, fontSize: 12, letterSpacing: 2.5, textTransform: 'uppercase', color: colors.oroHondo },
  secLine:  { flex: 1, height: 1, backgroundColor: colors.borde },

  carnetCard: {
    borderWidth: 1, borderRadius: 6, padding: 24,
    alignItems: 'center', gap: 12,
    backgroundColor: colors.card, borderColor: colors.borde,
  },
  numLabel:  { fontFamily: fonts.label, fontSize: 11, letterSpacing: 2, textTransform: 'uppercase', color: colors.muted },
  numValue:  { fontFamily: fonts.titulo, fontSize: 42, lineHeight: 48, color: colors.texto },

  qrWrapper: {
    padding: 16, backgroundColor: colors.blanco,
    borderRadius: 6, borderWidth: 1, borderColor: colors.grisClaro,
    marginVertical: 4,
  },

  estadoBadge: {
    paddingHorizontal: 14, paddingVertical: 5, borderRadius: 3, marginTop: 6,
  },
  estadoText: {
    fontFamily: fonts.label, fontSize: 13, letterSpacing: 2,
    textTransform: 'uppercase', color: colors.blanco,
  },
  categoriaText: { fontFamily: fonts.label, fontSize: 12, letterSpacing: 1.5, marginTop: 2, color: colors.muted },

  codigoHint:  { fontFamily: fonts.cuerpo, fontSize: 14, fontStyle: 'italic', marginBottom: 10, color: colors.muted },
  codigoValue: {
    fontFamily: fonts.titulo, fontSize: 38, letterSpacing: 4,
    textAlign: 'center', color: colors.texto,
  },

  errorContainer: { padding: 40, alignItems: 'center', gap: 12 },
  reintentarBtn:  { minHeight: 44, justifyContent: 'center', marginTop: 8, paddingVertical: 8, paddingHorizontal: 16, borderWidth: 1, borderColor: colors.oro, borderRadius: 4 },
  reintentarTexto:{ fontFamily: fonts.label, fontSize: 13, color: colors.oro, letterSpacing: 1 },
  errorText:      { fontFamily: fonts.cuerpo, fontSize: 16, textAlign: 'center', color: colors.rojoTexto },

  verCarnetBtn: {
    flexDirection: 'row', alignItems: 'center', justifyContent: 'center',
    gap: 8, marginTop: 8, marginHorizontal: 20,
    borderWidth: 1, borderColor: colors.oroHondo, borderRadius: 4,
    paddingVertical: 12, minHeight: 44,
  },
  verCarnetText: {
    fontFamily: fonts.label, fontSize: 13, letterSpacing: 2,
    textTransform: 'uppercase', color: colors.oro,
  },

  beneficiosCard: {
    flexDirection: 'row', alignItems: 'center', gap: 14,
    marginTop: 12, marginHorizontal: 20, padding: 16, minHeight: 44,
    borderWidth: 1, borderColor: colors.oroHondo, borderRadius: 6, backgroundColor: colors.card,
  },
  beneficiosTextos: { flex: 1, gap: 2 },
  beneficiosTitulo: { fontFamily: fonts.titulo, fontSize: 20, lineHeight: 24, color: colors.texto },
  beneficiosSub:    { fontFamily: fonts.label, fontSize: 12, letterSpacing: 1.5, textTransform: 'uppercase', color: colors.textoSecundario },
})

// ─── Estilos tarjeta física ───────────────────────────────────────────────────

const tm = StyleSheet.create({
  overlay: {
    flex: 1, justifyContent: 'center', alignItems: 'center',
  },
  overlayBg: {
    ...StyleSheet.absoluteFillObject,
    backgroundColor: 'rgba(0,0,0,0.88)',
  },
  sheet: {
    alignItems: 'center', gap: 20,
  },

  // Tarjeta
  card: {
    borderRadius: 10, overflow: 'hidden',
    backgroundColor: colors.card,
    borderWidth: 1, borderColor: colors.bordeRealce,
  },
  cardHeader: {
    flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center',
    backgroundColor: colors.tinta,
    paddingHorizontal: 14, paddingVertical: 7,
    borderBottomWidth: 1, borderBottomColor: colors.oroHondo + '40',
  },
  cardClub: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 2.5,
    textTransform: 'uppercase', color: colors.oroSobreClaro,
  },
  cardYear: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1,
    color: colors.oroSobreClaro,
  },
  cardBody: {
    flex: 1, flexDirection: 'row', alignItems: 'center',
    paddingHorizontal: 14, paddingVertical: 10, gap: 14,
  },
  foto: {
    width: 72, height: 88, borderRadius: 4,
    borderWidth: 1, borderColor: colors.bordeRealce,
  },
  fotoPlaceholder: {
    // único: hueco de foto, más oscuro que la tarjeta
    backgroundColor: '#0E0B07', alignItems: 'center', justifyContent: 'center',
  },
  datosCol: {
    flex: 1, gap: 4,
  },
  nombre: {
    fontFamily: fonts.titulo, fontSize: 18, color: colors.texto, lineHeight: 22,
  },
  numRow: {
    flexDirection: 'row', alignItems: 'baseline', gap: 1, marginTop: 2,
  },
  numLabel: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1, color: colors.muted,
  },
  numValue: {
    fontFamily: fonts.titulo, fontSize: 19, color: colors.oro,
  },
  dividerLine: {
    height: 1, backgroundColor: colors.borde, marginVertical: 4,
  },
  categoriaText: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1.5, color: colors.muted,
  },
  divisionText: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1.2, color: colors.oro,
  },
  rolesRow: {
    flexDirection: 'row', flexWrap: 'wrap', gap: 4, marginTop: 2,
  },
  rolChip: {
    backgroundColor: colors.oroHondo + '33', borderRadius: 3,
    paddingHorizontal: 5, paddingVertical: 2,
  },
  rolChipText: {
    fontFamily: fonts.label, fontSize: 10, letterSpacing: 1, color: colors.oro,
  },
  rolText: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1.5, color: colors.muted, marginTop: 2,
  },
  estadoChip: {
    alignSelf: 'flex-start',
    paddingHorizontal: 8, paddingVertical: 3, borderRadius: 3, marginTop: 2,
  },
  estadoChipText: {
    fontFamily: fonts.label, fontSize: 11, letterSpacing: 1.5,
    textTransform: 'uppercase', color: colors.blanco,
  },
  logoEsquina: {
    position: 'absolute', bottom: 28, right: 10,
    width: 28, height: 28, opacity: 0.35,
  },
  cardFooter: {
    alignItems: 'center', paddingVertical: 6,
    borderTopWidth: 1, borderTopColor: colors.oroHondo + '30',
    backgroundColor: colors.tinta,
  },
  cardFooterText: {
    fontFamily: fonts.label, fontSize: 10, letterSpacing: 3,
    textTransform: 'uppercase', color: colors.oroSobreClaro,
  },

  // Botón cerrar
  cerrarBtn: {
    paddingHorizontal: 32, paddingVertical: 12, minHeight: 44, justifyContent: 'center',
    borderWidth: 1, borderColor: colors.bordeRealce, borderRadius: 4,
  },
  cerrarText: {
    fontFamily: fonts.label, fontSize: 13, letterSpacing: 2,
    textTransform: 'uppercase', color: colors.muted,
  },
})
