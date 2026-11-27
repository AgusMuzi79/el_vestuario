import {
  View,
  Text,
  ScrollView,
  TouchableOpacity,
  TextInput,
  Modal,
  ActivityIndicator,
  KeyboardAvoidingView,
  Platform,
  StyleSheet,
  Alert,
} from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { useRef } from 'react'
import { useScrollToTop } from '@react-navigation/native'
import { useUsuarios, rolLabel, DEPORTE_SUBCO_OPCIONES } from '@/hooks/useUsuarios'
import type { Usuario, RolCreable, DivisionOpcion } from '@/hooks/useUsuarios'
import { useAuthStore } from '@/stores/authStore'
import { colors, fonts } from '@/constants/theme'
import { CLUB_CONFIG } from '@/config/club'
import { AvatarPerfil } from '@/components/shared/Header'
import { ROL_LABELS } from '@/constants/roles'
import { useBackDelDetalle } from '@/components/shared/useBackDelDetalle'
import { confirmarDescarte } from '@/components/shared/confirmarDescarte'
import { divisionesCambiaron } from '@/lib/usuariosForm'
import { ErrorCampo } from '@/components/ui/ErrorCampo'

const MUTED = colors.muted
const ROJO  = '#EF4444'
const VERDE = '#22C55E'

const ROL_COLOR: Record<string, string> = {
  subcomision: '#7C3AED',
  coordinador: '#2563EB',
  entrenador:  '#059669',
  colaborador: '#4D7C0F',
  manager:     '#D97706',
  secretaria:  '#0891B2',
  porteria:    '#65A30D',
  canchero:    '#0D9488',
  buffet:      '#EA580C',
  pileta:      '#0284C7',
  admin:       '#DC2626',
}

const DEPORTE_LABEL: Record<string, string> = {
  rugby:  'Rugby',
  hockey: 'Hockey',
  tenis:  'Tenis',
}
const DEPORTE_ORDEN: readonly string[] = CLUB_CONFIG.deportes

function agruparPorDeporte(divisiones: DivisionOpcion[]) {
  const grupos = new Map<string, DivisionOpcion[]>()
  for (const d of divisiones) {
    const lista = grupos.get(d.deporte) ?? []
    lista.push(d)
    grupos.set(d.deporte, lista)
  }
  return [...grupos.entries()].sort(([a], [b]) => {
    const ia = DEPORTE_ORDEN.indexOf(a)
    const ib = DEPORTE_ORDEN.indexOf(b)
    return (ia === -1 ? DEPORTE_ORDEN.length : ia) - (ib === -1 ? DEPORTE_ORDEN.length : ib)
  })
}

// ─── Screen ───────────────────────────────────────────────────────────────────
// Shared by the (subcomision) and (admin) route groups; admin-only branches
// below key off the logged-in role.

export function UsuariosScreen() {
  const hook = useUsuarios()
  // Interino (auditoría auth T12): el detalle es un estado `paso`, no una ruta
  // de Stack, así que el Back de Android salía de la pestaña. Con el detalle
  // abierto vuelve a la lista, igual que "‹ Usuarios". Pendiente: pasar el
  // detalle a una ruta real `usuarios/[id]`.
  useBackDelDetalle(hook.paso === 'detalle', () => pedirVolverALista(hook))

  if (hook.loading) {
    return (
      <View style={s.centrado}>
        <ActivityIndicator size="large" color={colors.oro} />
      </View>
    )
  }

  if (hook.paso === 'detalle' && hook.usuarioSeleccionado) {
    return <VistaDetalle hook={hook} />
  }

  return <VistaLista hook={hook} />
}

// Volver del detalle a la lista; si hay divisiones tildadas sin guardar,
// pregunta antes de descartarlas.
function pedirVolverALista(hook: ReturnType<typeof useUsuarios>) {
  const u = hook.usuarioSeleccionado
  if (u && divisionesCambiaron(u.divisiones, hook.divisionesEditDetalle)) {
    confirmarDescarte({
      titulo:      'Cambios sin guardar',
      textoSeguir: 'Seguir editando',
      mensaje:     `Cambiaste las divisiones de ${u.nombre} y no las guardaste. ¿Descartar los cambios?`,
      onDescartar: hook.volverALista,
    })
    return
  }
  hook.volverALista()
}

// ─── Vista lista ──────────────────────────────────────────────────────────────

function VistaLista({ hook }: { hook: ReturnType<typeof useUsuarios> }) {
  const insets = useSafeAreaInsets()
  const scrollRef = useRef<ScrollView>(null)
  useScrollToTop(scrollRef)
  const { rol }   = useAuthStore()
  const activos   = hook.usuarios.filter(u => u.activo)
  const inactivos = hook.usuarios.filter(u => !u.activo)

  return (
    <View style={s.root}>
      <View style={[s.header, { paddingTop: insets.top + 16 }]}>
        <View style={s.labelFila}>
          <Text style={s.headerLabel}>{rol ? ROL_LABELS[rol]?.toUpperCase() ?? '' : ''}</Text>
          <AvatarPerfil />
        </View>
        <Text style={s.headerTitle}>Usuarios</Text>
        <Text style={s.headerSub}>{activos.length} activos · {inactivos.length} inactivos</Text>
      </View>

      <ScrollView ref={scrollRef} style={s.scroll} contentContainerStyle={s.scrollContent} showsVerticalScrollIndicator={false}>
        {hook.errorLista ? (
          <View accessibilityRole="alert">
            <Text style={s.vacio}>{hook.errorLista}</Text>
            <TouchableOpacity onPress={() => { void hook.reintentarLista() }} accessibilityRole="button" style={{ minHeight: 44, justifyContent: 'center' }}>
              <Text style={[s.vacio, { color: colors.oro }]}>REINTENTAR</Text>
            </TouchableOpacity>
          </View>
        ) : hook.usuarios.length === 0 ? (
          <Text style={s.vacio}>Sin usuarios registrados.</Text>
        ) : (
          hook.usuarios.map(u => (
            <UsuarioFila key={u.id} usuario={u} onPress={() => hook.seleccionarUsuario(u)} />
          ))
        )}
      </ScrollView>

      <TouchableOpacity style={s.fab} onPress={hook.abrirModal} activeOpacity={0.85}>
        <Text style={s.fabTexto}>+ Nuevo usuario</Text>
      </TouchableOpacity>

      <ModalNuevoUsuario hook={hook} />
    </View>
  )
}

function UsuarioFila({ usuario, onPress }: { usuario: Usuario; onPress: () => void }) {
  // color + '22' is dynamic (varies by role) — must remain inline
  const color = ROL_COLOR[usuario.rol] ?? MUTED
  const inicial = usuario.nombre.charAt(0).toUpperCase()

  return (
    <TouchableOpacity style={[s.card, !usuario.activo && s.cardInactivo]} onPress={onPress} activeOpacity={0.7}>
      <View style={[s.avatar, { backgroundColor: color + '22' }]}>
        <Text style={[s.avatarLetra, { color }]}>{inicial}</Text>
      </View>
      <View style={s.filaInfo}>
        <Text style={[s.cardNombre, !usuario.activo && s.textoInactivo]}>{usuario.nombre}</Text>
        <View style={s.rolFila}>
          <View style={[s.rolBadge, { backgroundColor: color + '22', borderColor: color }]}>
            <Text style={s.rolTexto}>{rolLabel(usuario.rol)}</Text>
          </View>
          {!usuario.activo && (
            <View style={s.inactivoBadge}>
              <Text style={s.inactivoTexto}>INACTIVO</Text>
            </View>
          )}
        </View>
      </View>
      <Text style={s.chevron}>›</Text>
    </TouchableOpacity>
  )
}

// ─── Vista detalle ────────────────────────────────────────────────────────────

function VistaDetalle({ hook }: { hook: ReturnType<typeof useUsuarios> }) {
  const insets = useSafeAreaInsets()
  const u     = hook.usuarioSeleccionado!
  const color  = ROL_COLOR[u.rol] ?? MUTED
  const inicial = u.nombre.charAt(0).toUpperCase()
  const { rol: rolPropio } = useAuthStore()
  const esAdmin = rolPropio === 'admin'
  const esSocio = (u.roles ?? []).includes('socio')

  function confirmarQuitarRol() {
    Alert.alert(
      '¿Quitar el rol de staff?',
      `${u.nombre} vuelve a su vista de socio. Su cuenta de socio sigue igual.`,
      [
        { text: 'Cancelar', style: 'cancel' },
        { text: 'Quitar rol', style: 'destructive', onPress: hook.quitarRolStaff },
      ],
    )
  }

  function confirmarEliminar() {
    Alert.alert(
      '¿Estás seguro?',
      `Vas a eliminar a ${u.nombre} permanentemente.`,
      [
        { text: 'Cancelar', style: 'cancel' },
        {
          text: 'Sí, continuar',
          style: 'destructive',
          onPress: () =>
            Alert.alert(
              'Última confirmación',
              'Esta acción no se puede deshacer.',
              [
                { text: 'Cancelar', style: 'cancel' },
                { text: 'Eliminar definitivamente', style: 'destructive', onPress: hook.eliminarUsuario },
              ],
            ),
        },
      ],
    )
  }

  return (
    <View style={s.root}>
      <View style={[s.header, { paddingTop: insets.top + 16 }]}>
        <TouchableOpacity
          onPress={() => pedirVolverALista(hook)}
          style={s.backBtn}
          accessibilityRole="button"
          accessibilityLabel="Volver a Usuarios"
        >
          <Text style={s.backTexto}>‹ Usuarios</Text>
        </TouchableOpacity>
        <Text style={s.headerTitle}>Detalle</Text>
      </View>

      <ScrollView style={s.scroll} contentContainerStyle={s.scrollContent}>
        {/* Info del usuario */}
        <View style={s.detalleCard}>
          {/* color + '22' for avatar bg — dynamic by role, must remain inline */}
          <View style={[s.avatarGrande, { backgroundColor: color + '22' }]}>
            <Text style={[s.avatarLetraGrande, { color }]}>{inicial}</Text>
          </View>
          <Text style={s.detalleNombre}>{u.nombre}</Text>
          {hook.cargandoEmail ? (
            <ActivityIndicator size="small" color={colors.oro} />
          ) : hook.emailUsuario ? (
            <Text style={s.detalleEmail}>{hook.emailUsuario}</Text>
          ) : null}
          {/* rolBadge with dynamic color */}
          <View style={[s.rolBadge, s.rolBadgeCenter, { backgroundColor: color + '22', borderColor: color }]}>
            <Text style={s.rolTexto}>{rolLabel(u.rol)}</Text>
          </View>
          {/* estadoBadge with dynamic color — VERDE + '22' or ROJO + '22' */}
          <View style={[s.estadoBadge, { backgroundColor: u.activo ? VERDE + '22' : ROJO + '22' }]}>
            <Text style={[s.estadoTexto, { color: u.activo ? VERDE : colors.rojoTexto }]}>
              {u.activo ? 'ACTIVO' : 'INACTIVO'}
            </Text>
          </View>
        </View>

        {/* Disciplina — sólo admin, sólo si el rol es subcomisión */}
        {esAdmin && u.rol === 'subcomision' && (
          <View style={s.seccionDetalle}>
            <Text style={s.seccionLabel}>DISCIPLINA</Text>
            <View style={s.divisionesGrid}>
              {DEPORTE_SUBCO_OPCIONES.map(o => {
                const activa = (u.deporte ?? null) === o.value
                return (
                  <TouchableOpacity
                    key={o.label}
                    style={[s.divPill, activa && s.divPillActiva]}
                    onPress={() => hook.guardarDeporte(o.value)}
                    activeOpacity={0.7}
                  >
                    <Text style={[s.divPillTexto, activa && s.divPillTextoActivo]}>{o.label}</Text>
                  </TouchableOpacity>
                )
              })}
            </View>
            {hook.deporteGuardadoOk && (
              <View style={s.bannerOkMt}>
                <Text style={s.bannerTexto}>✓ Disciplina actualizada.</Text>
              </View>
            )}
            {hook.guardandoDeporte && <ActivityIndicator color={colors.oro} style={s.activityMt12} />}
          </View>
        )}

        {/* Divisiones editables */}
        <View style={s.seccionDetalle}>
          <Text style={s.seccionLabel}>DIVISIONES ASIGNADAS</Text>
          <DivisionesMultiselect
            divisiones={hook.divisiones}
            seleccionadas={hook.divisionesEditDetalle}
            onToggle={hook.toggleDivisionDetalle}
          />
          {hook.divisionesGuardadasOk && (
            <View style={s.bannerOkMt}>
              <Text style={s.bannerTexto}>✓ Divisiones actualizadas.</Text>
            </View>
          )}
          {hook.guardandoDivisiones ? (
            <ActivityIndicator color={colors.oro} style={s.activityMt12} />
          ) : (
            <TouchableOpacity
              style={s.botonGuardar}
              onPress={hook.guardarDivisiones}
              activeOpacity={0.8}
            >
              <Text style={s.botonGuardarTexto}>GUARDAR CAMBIOS</Text>
            </TouchableOpacity>
          )}
        </View>

        {/* Feedback estado */}
        {hook.estadoCambiadoOk && (
          <View style={s.bannerOk}>
            <Text style={s.bannerTexto}>
              {hook.usuarioSeleccionado?.activo ? '✓ Usuario reactivado.' : '✓ Usuario desactivado.'}
            </Text>
          </View>
        )}
        {hook.errorEstado && (
          <View style={s.bannerError}>
            <Text style={s.bannerTexto}>{hook.errorEstado}</Text>
          </View>
        )}

        {/* Acción estado */}
        {hook.cambiandoEstado ? (
          <ActivityIndicator color={colors.oro} style={s.activityMt16} />
        ) : u.activo ? (
          <TouchableOpacity
            style={s.botonPeligro}
            onPress={() => hook.cambiarEstado('deactivate')}
            activeOpacity={0.8}
          >
            <Text style={s.botonPeligroTexto}>Desactivar usuario</Text>
          </TouchableOpacity>
        ) : (
          <TouchableOpacity
            style={s.botonOk}
            onPress={() => hook.cambiarEstado('reactivate')}
            activeOpacity={0.8}
          >
            <Text style={s.botonOkTexto}>Reactivar usuario</Text>
          </TouchableOpacity>
        )}

        {/* Socio con rol de staff → quitar el rol (la cuenta no se borra).
            Cuenta sólo de staff → eliminar, sólo admin, doble confirmación. */}
        {hook.eliminando ? (
          <ActivityIndicator color={ROJO} style={s.activityMt8} />
        ) : esSocio ? (
          <TouchableOpacity
            style={s.botonEliminar}
            onPress={confirmarQuitarRol}
            activeOpacity={0.8}
          >
            <Text style={s.botonEliminarTexto}>QUITAR ROL DE STAFF</Text>
          </TouchableOpacity>
        ) : esAdmin ? (
          <TouchableOpacity
            style={s.botonEliminar}
            onPress={confirmarEliminar}
            activeOpacity={0.8}
          >
            <Text style={s.botonEliminarTexto}>ELIMINAR USUARIO</Text>
          </TouchableOpacity>
        ) : null}
      </ScrollView>
    </View>
  )
}

// ─── Modal nuevo usuario ──────────────────────────────────────────────────────

const ROLES_CREABLES_SUBCO: { value: RolCreable; label: string }[] = [
  { value: 'coordinador', label: 'Coordinador' },
  { value: 'entrenador',  label: 'Entrenador'  },
  { value: 'colaborador', label: 'Colaborador' },
  { value: 'manager',     label: 'Manager'     },
  { value: 'subcomision', label: 'Subcomisión' },
]

const ROLES_CREABLES_ADMIN: { value: RolCreable; label: string }[] = [
  { value: 'coordinador', label: 'Coordinador' },
  { value: 'entrenador',  label: 'Entrenador'  },
  { value: 'colaborador', label: 'Colaborador' },
  { value: 'manager',     label: 'Manager'     },
  { value: 'secretaria',  label: 'Secretaría'  },
  { value: 'porteria',    label: 'Gimnasio'    },
  { value: 'canchero',    label: 'Canchero'    },
  { value: 'buffet',      label: 'Buffet'      },
  { value: 'pileta',      label: 'Pileta'      },
  { value: 'subcomision', label: 'Subcomisión' },
]

function ModalNuevoUsuario({ hook }: { hook: ReturnType<typeof useUsuarios> }) {
  const { rol } = useAuthStore()
  const rolesCreables = rol === 'admin' ? ROLES_CREABLES_ADMIN : ROLES_CREABLES_SUBCO
  const titulo = hook.modoModal === 'crear' ? 'Nuevo usuario' : 'Asignar rol de staff'

  return (
    <Modal visible={hook.modalVisible} animationType="slide" presentationStyle="pageSheet" onRequestClose={hook.cerrarModal}>
      <KeyboardAvoidingView style={s.modalRoot} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <View style={s.modalHeader}>
          <Text style={s.modalTitulo}>{titulo}</Text>
          <TouchableOpacity
            onPress={hook.cerrarModal}
            style={s.modalCerrarBtn}
            accessibilityRole="button"
            accessibilityLabel="Cerrar"
          >
            <Text style={s.modalCerrar}>✕</Text>
          </TouchableOpacity>
        </View>

        {/* Toggle de modo */}
        <View style={s.modoToggle}>
          <TouchableOpacity
            style={[s.modoBtn, hook.modoModal === 'asignar' && s.modoBtnActivo]}
            onPress={() => hook.setModoModal('asignar')}
            activeOpacity={0.7}
          >
            <Text style={[s.modoBtnTexto, hook.modoModal === 'asignar' && s.modoBtnTextoActivo]}>
              Desde socio existente
            </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style={[s.modoBtn, hook.modoModal === 'crear' && s.modoBtnActivo]}
            onPress={() => hook.setModoModal('crear')}
            activeOpacity={0.7}
          >
            <Text style={[s.modoBtnTexto, hook.modoModal === 'crear' && s.modoBtnTextoActivo]}>
              Nuevo usuario
            </Text>
          </TouchableOpacity>
        </View>

        <ScrollView contentContainerStyle={s.modalBody} keyboardShouldPersistTaps="handled">
          {hook.modoModal === 'asignar' ? (
            /* ── Modo: asignar rol a socio ── */
            hook.asignadoOk ? (
              <View style={s.bannerOk}>
                <Text style={s.bannerTexto}>
                  ✓ Rol asignado a {hook.socioEncontrado?.nombre}. Ya puede ingresar con su email y DNI.
                </Text>
              </View>
            ) : (
              <>
                {/* Búsqueda por DNI o nombre */}
                <Text style={s.inputLabel}>DNI o nombre del socio</Text>
                <View style={s.buscarRow}>
                  <TextInput
                    style={[s.input, s.buscarInput]}
                    value={hook.busquedaSocio}
                    onChangeText={hook.setBusquedaSocio}
                    placeholder="Ej: 12345678 o Juan Pérez"
                    placeholderTextColor={MUTED}
                    autoCapitalize="words"
                  />
                  <TouchableOpacity
                    style={[s.buscarBtn, hook.buscandoSocio && s.botonDesactivado]}
                    onPress={hook.buscarSocio}
                    disabled={hook.buscandoSocio}
                    activeOpacity={0.8}
                  >
                    {hook.buscandoSocio
                      ? <ActivityIndicator color={colors.sobreOro} size="small" />
                      : <Text style={s.buscarBtnTexto}>Buscar</Text>
                    }
                  </TouchableOpacity>
                </View>

                {hook.errorBusqueda && (
                  <View style={s.bannerError}>
                    <Text style={s.bannerTexto}>{hook.errorBusqueda}</Text>
                  </View>
                )}

                {/* Lista de resultados cuando hay varios */}
                {hook.resultadosBusqueda.length > 1 && (
                  <View style={s.resultadosList}>
                    {hook.resultadosBusqueda.map(r => (
                      <TouchableOpacity
                        key={r.id}
                        style={s.resultadoItem}
                        onPress={() => hook.elegirSocioDeResultados(r)}
                        activeOpacity={0.7}
                      >
                        <Text style={s.resultadoNombre}>{r.nombre}</Text>
                        <Text style={s.resultadoChevron}>›</Text>
                      </TouchableOpacity>
                    ))}
                  </View>
                )}

                {hook.socioEncontrado && (
                  <>
                    <View style={s.bannerOk}>
                      <Text style={s.bannerTexto}>✓ {hook.socioEncontrado.nombre}</Text>
                    </View>

                    {/* Rol */}
                    <Text style={s.inputLabel}>Rol a asignar</Text>
                    <RolSelector
                      roles={rolesCreables}
                      seleccionado={hook.rolAsignacion}
                      onElegir={hook.setRolAsignacion}
                      etiqueta="Rol a asignar"
                    />

                    {/* Disciplina — sólo admin, sólo si se elige rol subcomisión */}
                    {rol === 'admin' && hook.rolAsignacion === 'subcomision' && (
                      <>
                        <Text style={s.inputLabel}>Disciplina</Text>
                        <View style={s.divisionesGrid}>
                          {DEPORTE_SUBCO_OPCIONES.map(o => (
                            <TouchableOpacity
                              key={o.label}
                              style={[s.divPill, hook.deporteAsignacion === o.value && s.divPillActiva]}
                              onPress={() => hook.setDeporteAsignacion(o.value)}
                              activeOpacity={0.7}
                            >
                              <Text style={[s.divPillTexto, hook.deporteAsignacion === o.value && s.divPillTextoActivo]}>
                                {o.label}
                              </Text>
                            </TouchableOpacity>
                          ))}
                        </View>
                      </>
                    )}

                    {/* Divisiones */}
                    <Text style={s.inputLabel}>Divisiones asignadas</Text>
                    <DivisionesMultiselect
                      divisiones={hook.divisiones}
                      seleccionadas={hook.divisionesAsignacion}
                      onToggle={hook.toggleDivisionAsignacion}
                    />

                    {hook.errorAsignacion && (
                      <View style={s.bannerError}>
                        <Text style={s.bannerTexto}>{hook.errorAsignacion}</Text>
                      </View>
                    )}

                    <TouchableOpacity
                      style={[s.botonPrimario, hook.asignando && s.botonDesactivado]}
                      onPress={hook.asignarRol}
                      disabled={hook.asignando}
                      activeOpacity={0.8}
                    >
                      {hook.asignando
                        ? <ActivityIndicator color={colors.sobreOro} />
                        : <Text style={s.botonPrimarioTexto}>Asignar rol de staff</Text>
                      }
                    </TouchableOpacity>
                  </>
                )}
              </>
            )
          ) : (
            /* ── Modo: crear nuevo usuario ── */
            hook.creadoOk ? (
              <View style={s.bannerOk}>
                <Text style={s.bannerTexto}>✓ Usuario creado. Puede ingresar con su email y DNI.</Text>
              </View>
            ) : (
              <>
                {/* Nombre */}
                <Text style={s.inputLabel}>Nombre completo</Text>
                <TextInput
                  style={s.input}
                  value={hook.nombre}
                  onChangeText={hook.setNombre}
                  onBlur={() => hook.tocarCampoNuevo('nombre')}
                  placeholder="Ej: Juan Pérez"
                  placeholderTextColor={MUTED}
                  autoCapitalize="words"
                />
                <ErrorCampo mensaje={hook.erroresNuevo.nombre} />

                {/* Email */}
                <Text style={s.inputLabel}>Email</Text>
                <TextInput
                  style={s.input}
                  value={hook.email}
                  onChangeText={hook.setEmail}
                  onBlur={() => hook.tocarCampoNuevo('email')}
                  placeholder="correo@ejemplo.com"
                  placeholderTextColor={MUTED}
                  keyboardType="email-address"
                  autoCapitalize="none"
                  autoCorrect={false}
                />
                <ErrorCampo mensaje={hook.erroresNuevo.email} />

                {/* DNI */}
                <Text style={s.inputLabel}>DNI</Text>
                <TextInput
                  style={s.input}
                  value={hook.dni}
                  onChangeText={hook.setDni}
                  onBlur={() => hook.tocarCampoNuevo('dni')}
                  placeholder="Ej: 12345678"
                  placeholderTextColor={MUTED}
                  keyboardType="numeric"
                />
                <ErrorCampo mensaje={hook.erroresNuevo.dni} />

                {/* Rol */}
                <Text style={s.inputLabel}>Rol</Text>
                <RolSelector
                  roles={rolesCreables}
                  seleccionado={hook.rolSeleccionado}
                  onElegir={hook.setRolSeleccionado}
                  etiqueta="Rol"
                />
                <ErrorCampo mensaje={hook.erroresNuevo.rol} />

                {/* Disciplina — sólo admin, sólo si se elige rol subcomisión */}
                {rol === 'admin' && hook.rolSeleccionado === 'subcomision' && (
                  <>
                    <Text style={s.inputLabel}>Disciplina</Text>
                    <View style={s.divisionesGrid}>
                      {DEPORTE_SUBCO_OPCIONES.map(o => (
                        <TouchableOpacity
                          key={o.label}
                          style={[s.divPill, hook.deporteSeleccionado === o.value && s.divPillActiva]}
                          onPress={() => hook.setDeporteSeleccionado(o.value)}
                          activeOpacity={0.7}
                        >
                          <Text style={[s.divPillTexto, hook.deporteSeleccionado === o.value && s.divPillTextoActivo]}>
                            {o.label}
                          </Text>
                        </TouchableOpacity>
                      ))}
                    </View>
                  </>
                )}

                {/* Divisiones */}
                <Text style={s.inputLabel}>Divisiones asignadas</Text>
                <DivisionesMultiselect
                  divisiones={hook.divisiones}
                  seleccionadas={hook.divisionesSeleccionadas}
                  onToggle={hook.toggleDivision}
                />

                {hook.errorForm && (
                  <View style={s.bannerError}>
                    <Text style={s.bannerTexto}>{hook.errorForm}</Text>
                  </View>
                )}

                <TouchableOpacity
                  style={[s.botonPrimario, hook.creando && s.botonDesactivado]}
                  onPress={hook.crearUsuario}
                  disabled={hook.creando}
                  activeOpacity={0.8}
                >
                  {hook.creando ? (
                    <ActivityIndicator color={colors.sobreOro} />
                  ) : (
                    <Text style={s.botonPrimarioTexto}>Crear usuario</Text>
                  )}
                </TouchableOpacity>
                {hook.avisoValidacionNuevo && (
                  <Text style={s.avisoValidacion} accessibilityLiveRegion="polite" accessibilityRole="alert">
                    {hook.avisoValidacionNuevo}
                  </Text>
                )}
              </>
            )
          )}
        </ScrollView>
      </KeyboardAvoidingView>
    </Modal>
  )
}

// Selector de rol: hasta 9 opciones para admin. Antes iban todas en una fila
// (`flex: 1`, ~33 pt cada una, etiquetas ilegibles); ahora bajan de renglón,
// tres por fila, con 44 pt de alto y semántica de radio para el lector.
function RolSelector({
  roles,
  seleccionado,
  onElegir,
  etiqueta,
}: {
  roles: { value: RolCreable; label: string }[]
  seleccionado: RolCreable | null
  onElegir: (rol: RolCreable) => void
  etiqueta: string
}) {
  return (
    <View style={s.rolSelector} accessibilityRole="radiogroup" accessibilityLabel={etiqueta}>
      {roles.map(r => {
        const activo = seleccionado === r.value
        return (
          <TouchableOpacity
            key={r.value}
            style={[s.rolBtn, activo && s.rolBtnActivo]}
            onPress={() => onElegir(r.value)}
            activeOpacity={0.7}
            accessibilityRole="radio"
            accessibilityState={{ checked: activo }}
            accessibilityLabel={r.label}
          >
            <Text style={[s.rolBtnTexto, activo && s.rolBtnTextoActivo]} numberOfLines={1}>
              {r.label}
            </Text>
          </TouchableOpacity>
        )
      })}
    </View>
  )
}

function DivisionesMultiselect({
  divisiones,
  seleccionadas,
  onToggle,
}: {
  divisiones: DivisionOpcion[]
  seleccionadas: string[]
  onToggle: (id: string) => void
}) {
  if (divisiones.length === 0) {
    return <Text style={s.vacio}>Sin divisiones disponibles.</Text>
  }
  return (
    <View style={s.deporteGrupos}>
      {agruparPorDeporte(divisiones).map(([deporte, items]) => (
        <View key={deporte}>
          <Text style={s.deporteHeader}>{DEPORTE_LABEL[deporte] ?? deporte}</Text>
          <View style={s.divisionesGrid}>
            {items.map(d => {
              const activa = seleccionadas.includes(d.id)
              return (
                <TouchableOpacity
                  key={d.id}
                  style={[s.divPill, activa && s.divPillActiva]}
                  onPress={() => onToggle(d.id)}
                  activeOpacity={0.7}
                >
                  <Text style={[s.divPillTexto, activa && s.divPillTextoActivo]} numberOfLines={1}>
                    {d.nombre}
                  </Text>
                </TouchableOpacity>
              )
            })}
          </View>
        </View>
      ))}
    </View>
  )
}

// ─── Styles ───────────────────────────────────────────────────────────────────

const s = StyleSheet.create({
  root:    { flex: 1, backgroundColor: colors.fondo },
  centrado: { flex: 1, justifyContent: 'center', alignItems: 'center', backgroundColor: colors.fondo },

  activityMt8:  { marginTop: 8 },
  activityMt12: { marginTop: 12 },
  activityMt16: { marginTop: 16 },

  // Header
  header:      { paddingHorizontal: 20, paddingBottom: 14, backgroundColor: colors.fondo },
  labelFila:   { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  headerLabel: { fontFamily: fonts.label, fontSize: 13, letterSpacing: 2.5, color: colors.oro, marginBottom: 4 },
  headerTitle: { fontFamily: fonts.titulo, fontSize: 28, color: colors.texto },
  headerSub:   { fontFamily: fonts.cuerpo, fontSize: 14, color: colors.muted, marginTop: 4 },
  // 44 pt de área táctil, todos del botón: sube sobre el padding del header
  // (no hay nada arriba) y el título va debajo, sin pisarlo.
  backBtn:     { minHeight: 44, minWidth: 44, justifyContent: 'center', alignSelf: 'flex-start', marginTop: -12 },
  backTexto:   { fontFamily: fonts.label, color: colors.oro, fontSize: 16 },

  // Scroll
  scroll:        { flex: 1 },
  scrollContent: { padding: 16, paddingBottom: 100, gap: 10 },
  vacio:         { fontFamily: fonts.cuerpo, color: MUTED, fontStyle: 'italic', fontSize: 15, padding: 8 },

  // Lista — card de usuario
  card:         { flexDirection: 'row', alignItems: 'center', backgroundColor: colors.card, borderRadius: 10, padding: 14, gap: 12, borderWidth: 1, borderColor: colors.borde },
  cardInactivo: { opacity: 0.55 },
  avatar:       { width: 42, height: 42, borderRadius: 21, justifyContent: 'center', alignItems: 'center' },
  avatarLetra:  { fontFamily: fonts.titulo, fontSize: 19, fontWeight: '700' },
  filaInfo:     { flex: 1 },
  cardNombre:   { fontFamily: fonts.cuerpo, fontSize: 17, fontWeight: '600', color: colors.texto, marginBottom: 4 },
  textoInactivo: { color: MUTED },
  rolFila:      { flexDirection: 'row', alignItems: 'center', gap: 8 },
  rolBadge:     { borderWidth: 1.5, borderRadius: 4, paddingHorizontal: 8, paddingVertical: 2 },
  rolBadgeCenter: { alignSelf: 'center', marginTop: 6 },
  rolTexto:     { fontFamily: fonts.label, fontSize: 13, fontWeight: '700', letterSpacing: 0.5, color: colors.texto },
  inactivoBadge: { backgroundColor: ROJO + '22', borderRadius: 4, paddingHorizontal: 6, paddingVertical: 2 },
  inactivoTexto: { fontFamily: fonts.label, color: colors.rojoTexto, fontSize: 13, fontWeight: '700' },
  chevron:       { fontFamily: fonts.titulo, color: MUTED, fontSize: 23 },

  // Detalle
  detalleCard:        { backgroundColor: colors.card, borderRadius: 12, padding: 24, alignItems: 'center', gap: 8, borderWidth: 1, borderColor: colors.borde },
  avatarGrande:       { width: 64, height: 64, borderRadius: 32, justifyContent: 'center', alignItems: 'center', marginBottom: 4 },
  avatarLetraGrande:  { fontFamily: fonts.titulo, fontSize: 28, fontWeight: '700' },
  detalleNombre:      { fontFamily: fonts.cuerpo, fontSize: 21, fontWeight: '700', color: colors.texto },
  detalleEmail:       { fontFamily: fonts.cuerpo, fontSize: 15, color: MUTED, marginTop: 2 },
  estadoBadge:        { borderRadius: 6, paddingHorizontal: 12, paddingVertical: 4, marginTop: 8 },
  estadoTexto:        { fontFamily: fonts.label, fontSize: 14, fontWeight: '700', letterSpacing: 1 },
  seccionDetalle:     { marginTop: 8, backgroundColor: colors.card, borderRadius: 10, padding: 16, gap: 10, borderWidth: 1, borderColor: colors.borde },
  seccionLabel:       { fontFamily: fonts.label, fontSize: 13, fontWeight: '700', letterSpacing: 2, color: MUTED, textTransform: 'uppercase', marginBottom: 4 },
  botonGuardar:       { backgroundColor: colors.oro, borderRadius: 10, padding: 14, alignItems: 'center', marginTop: 4 },
  botonGuardarTexto:  { fontFamily: fonts.label, color: colors.sobreOro, fontWeight: '700', fontSize: 15, letterSpacing: 1 },

  // Feedback banners
  bannerOk:    { backgroundColor: VERDE + '22', borderRadius: 8, padding: 12 },
  bannerOkMt:  { backgroundColor: VERDE + '22', borderRadius: 8, padding: 12, marginTop: 8 },
  avisoValidacion: { fontFamily: fonts.cuerpo, fontSize: 14, color: colors.rojoTexto, textAlign: 'center', marginTop: 8 },
  bannerError: { backgroundColor: ROJO   + '22', borderRadius: 8, padding: 12 },
  bannerTexto: { fontFamily: fonts.cuerpo, fontSize: 15, color: colors.texto },

  // Botones de acción
  botonPeligro:      { backgroundColor: colors.rojoUrgente,  borderRadius: 10, padding: 14, alignItems: 'center', marginTop: 8 },
  botonPeligroTexto: { fontFamily: fonts.cuerpo, color: colors.blanco, fontWeight: '700', fontSize: 17, letterSpacing: 0.5 },
  botonOk:           { backgroundColor: VERDE, borderRadius: 10, padding: 14, alignItems: 'center', marginTop: 8 },
  botonOkTexto:      { fontFamily: fonts.cuerpo, color: colors.sobreOro, fontWeight: '700', fontSize: 17, letterSpacing: 0.5 },
  botonEliminar:     { borderRadius: 10, padding: 14, alignItems: 'center', marginTop: 16, borderWidth: 1.5, borderColor: ROJO },
  botonEliminarTexto: { fontFamily: fonts.label, color: ROJO, fontWeight: '700', fontSize: 16, letterSpacing: 1 },

  // FAB
  fab:      { position: 'absolute', bottom: 24, right: 20, backgroundColor: colors.oro, borderRadius: 30, paddingHorizontal: 20, paddingVertical: 14 },
  fabTexto: { fontFamily: fonts.label, color: colors.sobreOro, fontWeight: '700', fontSize: 16 },

  // Modal
  modalRoot:   { flex: 1, backgroundColor: colors.fondo },
  modalHeader: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', padding: 20, paddingTop: 24, backgroundColor: colors.fondo },
  modalTitulo: { fontFamily: fonts.titulo, fontSize: 19, fontWeight: '700', color: colors.texto },
  modalCerrarBtn: { minWidth: 44, minHeight: 44, alignItems: 'center', justifyContent: 'center', marginRight: -12, marginVertical: -12 },
  modalCerrar: { fontFamily: fonts.titulo, fontSize: 21, color: colors.oro, fontWeight: '600' },
  modalBody:   { padding: 20, gap: 12, paddingBottom: 48 },

  // Modo toggle
  modoToggle:       { flexDirection: 'row', backgroundColor: colors.card, borderBottomWidth: 1, borderBottomColor: colors.borde },
  modoBtn:          { flex: 1, paddingVertical: 12, alignItems: 'center' },
  modoBtnActivo:    { borderBottomWidth: 2, borderBottomColor: colors.oro },
  modoBtnTexto:     { fontFamily: fonts.label, fontSize: 13, letterSpacing: 1, color: MUTED },
  modoBtnTextoActivo: { color: colors.oro },

  // Buscar socio
  buscarRow:    { flexDirection: 'row', gap: 8 },
  buscarInput:  { flex: 1 },
  buscarBtn:    { backgroundColor: colors.oro, borderRadius: 8, paddingHorizontal: 14, justifyContent: 'center', alignItems: 'center', minWidth: 72 },
  buscarBtnTexto: { fontFamily: fonts.label, fontSize: 14, color: colors.sobreOro, fontWeight: '700' },
  resultadosList:  { borderRadius: 8, borderWidth: 1, borderColor: colors.borde, overflow: 'hidden' },
  resultadoItem:   { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', padding: 12, backgroundColor: colors.card, borderBottomWidth: 1, borderBottomColor: colors.borde },
  resultadoNombre: { fontFamily: fonts.cuerpo, fontSize: 16, color: colors.texto },
  resultadoChevron:{ fontFamily: fonts.titulo, color: MUTED, fontSize: 21 },

  // Inputs
  inputLabel: { fontFamily: fonts.label, fontSize: 14, fontWeight: '600', color: colors.texto, letterSpacing: 0.5, textTransform: 'uppercase' },
  input:      { backgroundColor: colors.card, borderRadius: 8, borderWidth: 1, borderColor: colors.borde, padding: 12, fontFamily: fonts.cuerpo, fontSize: 17, color: colors.texto },

  // Selector de rol
  rolSelector: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  rolBtn:      { flexBasis: '30%', flexGrow: 1, minHeight: 44, paddingVertical: 10, paddingHorizontal: 6, borderRadius: 8, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.borde, alignItems: 'center', justifyContent: 'center' },
  rolBtnActivo: { backgroundColor: colors.oro, borderColor: colors.oro },
  rolBtnTexto:  { fontFamily: fonts.label, fontSize: 14, fontWeight: '600', color: MUTED },
  rolBtnTextoActivo: { color: colors.sobreOro },

  // Divisiones multiselect
  deporteGrupos:  { gap: 12 },
  deporteHeader:  { fontFamily: fonts.label, fontSize: 12, fontWeight: '700', letterSpacing: 1.5, color: MUTED, textTransform: 'uppercase', marginBottom: 6 },
  divisionesGrid: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  divPill:        { paddingHorizontal: 12, paddingVertical: 8, borderRadius: 20, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.borde, maxWidth: '48%' },
  divPillActiva:  { backgroundColor: colors.oro + '33', borderColor: colors.oro },
  divPillTexto:   { fontFamily: fonts.cuerpo, fontSize: 14, color: MUTED, fontWeight: '500' },
  divPillTextoActivo: { color: colors.texto, fontWeight: '600' },

  // Botón primario
  botonPrimario:      { backgroundColor: colors.oro, borderRadius: 10, padding: 14, alignItems: 'center', marginTop: 8 },
  botonDesactivado:   { opacity: 0.6 },
  botonPrimarioTexto: { fontFamily: fonts.label, color: colors.sobreOro, fontWeight: '700', fontSize: 17, letterSpacing: 0.5 },
})
