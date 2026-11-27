import { CLUB_CONFIG } from '../_shared/club.ts'
import { supabaseAdmin } from '../_shared/supabase-admin.ts'
import { corsHeaders, jsonOk, jsonError } from '../_shared/cors.ts'
import { enviarEmail, emailTemplate } from '../_shared/email.ts'
import {
  type AccionSobreUsuario,
  type Destino,
  type RolCreable,
  ROLES_POR_CALLER,
  autorizarAccion,
  esRolSoloWeb,
  rolesTrasAsignar,
  rolesTrasQuitarStaff,
} from '../_shared/permisos-usuarios.ts'
import { normalizarDni } from '../_shared/login-identificador.ts'

type Deporte = 'rugby' | 'hockey' | 'tenis'
const DEPORTES_VALIDOS: readonly Deporte[] = CLUB_CONFIG.deportes

// Sólo admin asigna la disciplina de una subco (ver guard_profile_role_update
// en la migración 20260914000000) — si el caller es subcomisión, se ignora
// lo que mande el body en vez de confiar en el cliente.
function resolverDeporte(rol: string | undefined, callerRol: string, deporte: unknown): Deporte | null {
  if (rol !== 'subcomision' || callerRol !== 'admin') return null
  return DEPORTES_VALIDOS.includes(deporte as Deporte) ? (deporte as Deporte) : null
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  // ─── Verificar JWT y rol del caller ───────────────────────────────────────
  const authHeader = req.headers.get('Authorization')
  if (!authHeader) return jsonError(401, 'Sin autorización')

  const jwt = authHeader.replace('Bearer ', '')
  const { data: { user: caller }, error: authErr } = await supabaseAdmin.auth.getUser(jwt)
  if (authErr || !caller) return jsonError(401, 'Token inválido')

  const { data: callerProfile } = await supabaseAdmin
    .from('profiles')
    .select('rol')
    .eq('id', caller.id)
    .single()

  if (callerProfile?.rol !== 'subcomision' && callerProfile?.rol !== 'admin') {
    return jsonError(403, 'Solo la Subcomisión puede gestionar usuarios')
  }

  // ─── Routing por action ───────────────────────────────────────────────────
  let body: Record<string, unknown>
  try {
    body = await req.json()
  } catch {
    return jsonError(400, 'Body inválido')
  }

  const { action } = body

  if (action === 'create') return handleCreate(body, callerProfile.rol)
  if (action === 'assign-role') return handleAssignRole(body, callerProfile.rol)
  const ACCIONES_SOBRE_USUARIO: AccionSobreUsuario[] = ['deactivate', 'reactivate', 'delete', 'getUser', 'remove-role']
  if (!ACCIONES_SOBRE_USUARIO.includes(action as AccionSobreUsuario)) {
    return jsonError(400, `Acción desconocida: ${action}`)
  }

  // Acciones sobre una cuenta existente: el rol del caller no alcanza, también
  // se mira la cuenta destino (ver _shared/permisos-usuarios.ts).
  const userId = body.userId as string | undefined
  if (!userId) return jsonError(400, 'userId es requerido')
  const destino = await cargarDestino(userId)
  if (destino instanceof Response) return destino
  const rechazo = autorizarAccion({ id: caller.id, rol: callerProfile.rol }, destino, action as AccionSobreUsuario)
  if (rechazo) return jsonError(rechazo.status, rechazo.mensaje)

  if (action === 'deactivate') return handleDesactivar(userId)
  if (action === 'reactivate') return handleReactivar(userId)
  if (action === 'delete') return handleEliminar(userId)
  if (action === 'remove-role') return handleQuitarRol(destino, callerProfile.rol)
  return handleGetUser(userId)
})

async function cargarDestino(userId: string): Promise<Destino | Response> {
  const [profileRes, socioRes] = await Promise.all([
    supabaseAdmin.from('profiles').select('rol, roles').eq('id', userId).maybeSingle(),
    supabaseAdmin.from('socios').select('id', { count: 'exact', head: true }).eq('profile_id', userId),
  ])
  if (profileRes.error) return jsonError(500, 'Error leyendo la cuenta: ' + profileRes.error.message)
  if (socioRes.error) return jsonError(500, 'Error leyendo la cuenta: ' + socioRes.error.message)
  if (!profileRes.data) return jsonError(404, 'Usuario no encontrado')
  return {
    id: userId,
    rol: profileRes.data.rol as string | null,
    roles: profileRes.data.roles as string[] | null,
    tieneSocio: (socioRes.count ?? 0) > 0,
  }
}

// ─── Crear usuario ────────────────────────────────────────────────────────────

async function handleCreate(body: Record<string, unknown>, callerRol: string): Promise<Response> {
  const nombre     = (body.nombre as string | undefined)?.trim()
  const email      = (body.email  as string | undefined)?.trim().toLowerCase()
  // Sólo dígitos: es la contraseña inicial y lo que login-dni busca en profiles.dni.
  const dni        = normalizarDni(body.dni as string | undefined)
  const rol        = body.rol as RolCreable | undefined
  const divisiones = body.divisiones as string[] | undefined
  const deporte    = resolverDeporte(rol, callerRol, body.deporte)

  if (!nombre) return jsonError(400, 'El nombre es requerido')
  if (!email)  return jsonError(400, 'El email es requerido')
  if (!dni)    return jsonError(400, 'El DNI es requerido')

  const rolesPermitidos = ROLES_POR_CALLER[callerRol] ?? []
  if (!rol || !rolesPermitidos.includes(rol)) {
    return jsonError(403, `No tenés permiso para crear usuarios con rol "${rol}"`)
  }
  // Un rol sólo web no puede ser el rol activo de la app: se asigna a un socio
  // existente (assign-role), que conserva su vista de socio.
  if (esRolSoloWeb(rol)) {
    return jsonError(400, `El rol "${rol}" se asigna a un socio existente, no se crea una cuenta nueva`)
  }

  // Crear usuario con DNI como contraseña inicial (sin email de confirmación)
  const { data: userData, error: createErr } = await supabaseAdmin.auth.admin.createUser({
    email,
    password:      dni,
    email_confirm: true,
    user_metadata: { nombre },
  })

  if (createErr || !userData.user) {
    const msg = createErr?.message ?? 'Error al crear el usuario'
    if (msg.toLowerCase().includes('already') || msg.toLowerCase().includes('exists')) {
      return jsonError(409, 'Ya existe un usuario con ese email')
    }
    return jsonError(500, msg)
  }

  const userId = userData.user.id

  // Insertar perfil — roles[] debe incluir el rol activo desde el inicio.
  // dni se guarda acá también (no sólo como password inicial) porque esta
  // cuenta no tiene fila en socios — es la única forma de que el login por
  // DNI (login-dni, profiles.dni) la pueda resolver.
  const { error: profileErr } = await supabaseAdmin
    .from('profiles')
    .insert({
      id:         userId,
      nombre,
      rol,
      roles:      [rol],
      divisiones: divisiones && divisiones.length > 0 ? divisiones : null,
      deporte,
      dni,
    })

  if (profileErr) {
    await supabaseAdmin.auth.admin.deleteUser(userId)
    const dniDuplicado = profileErr.message?.toLowerCase().includes('duplicate')
      && profileErr.message?.toLowerCase().includes('dni')
    return jsonError(500, dniDuplicado
      ? 'Ya existe un usuario con ese DNI'
      : 'Error al crear el perfil: ' + profileErr.message)
  }

  // Email de bienvenida — fire and forget, no falla si Resend no está configurado
  EdgeRuntime.waitUntil(enviarEmailBienvenida(nombre, email))

  return jsonOk({ id: userId, email, nombre, rol })
}

// ─── Asignar rol de staff a socio existente ───────────────────────────────────

async function handleAssignRole(body: Record<string, unknown>, callerRol: string): Promise<Response> {
  const socioId    = body.socioId  as string | undefined
  const nuevoRol   = body.nuevoRol as RolCreable | undefined
  const divisiones = body.divisiones as string[] | undefined
  const deporte    = resolverDeporte(nuevoRol, callerRol, body.deporte)

  if (!socioId) return jsonError(400, 'socioId es requerido')

  const rolesPermitidos = ROLES_POR_CALLER[callerRol] ?? []
  if (!nuevoRol || !rolesPermitidos.includes(nuevoRol)) {
    return jsonError(403, `No tenés permiso para asignar el rol "${nuevoRol}"`)
  }

  const { data: socio, error: socioErr } = await supabaseAdmin
    .from('socios')
    .select('id, dni, profile_id, profiles!socios_profile_id_fkey(nombre)')
    .eq('id', socioId)
    .single()

  if (socioErr || !socio) return jsonError(404, 'Socio no encontrado')
  if (!socio.profile_id) return jsonError(400, 'El socio no tiene cuenta de usuario asociada')
  if (!socio.dni)        return jsonError(400, 'El socio no tiene DNI registrado')

  const nombre = (socio.profiles as { nombre: string } | null)?.nombre ?? ''

  // Perfil existente — agregar rol al array
  const { data: profile } = await supabaseAdmin
    .from('profiles')
    .select('rol, roles, divisiones')
    .eq('id', socio.profile_id)
    .single()

  const rolesActuales = (profile?.roles as string[]) ?? []
  if (rolesActuales.includes(nuevoRol)) {
    return jsonError(409, 'El socio ya tiene ese rol asignado')
  }

  // Un rol sólo web (beneficios) se agrega a roles[] sin cambiar el rol activo.
  const asignado = rolesTrasAsignar(rolesActuales, (profile?.rol as string | null) ?? null, nuevoRol)

  // `divisiones` es un solo array por perfil, compartido entre todos los roles
  // del usuario (no hay un array por rol). Si lo pisáramos acá, asignar un
  // segundo/tercer rol sin volver a marcar divisiones le borraría las que ya
  // tenía cargadas de un rol anterior (ej. entrenador de M15 → se le asigna
  // coordinador sin re-marcar M15 → pierde el acceso a M15 como entrenador).
  // Por eso combinamos con lo que ya tenía en vez de reemplazar.
  const divisionesActuales = (profile?.divisiones as string[] | null) ?? []
  const divisionesCombinadas = [...new Set([...divisionesActuales, ...(divisiones ?? [])])]
  const divisionesVal = divisionesCombinadas.length > 0 ? divisionesCombinadas : null

  // deporte sólo se pisa cuando corresponde (admin asignando rol subcomision
  // con un valor válido) — si no, se deja como está (switchear a otro rol y
  // volver a subcomision más adelante no debe perder la disciplina ya asignada).
  const { error: updateErr } = await supabaseAdmin
    .from('profiles')
    .update({
      roles:      asignado.roles,
      rol:        asignado.rol,
      divisiones: divisionesVal,
      ...(nuevoRol === 'subcomision' && deporte ? { deporte } : {}),
    })
    .eq('id', socio.profile_id)

  if (updateErr) return jsonError(500, 'Error al actualizar perfil: ' + updateErr.message)
  return jsonOk({ ok: true, profileId: socio.profile_id, nombre })
}

// ─── Email de bienvenida ──────────────────────────────────────────────────────

async function enviarEmailBienvenida(nombre: string, email: string): Promise<void> {
  const html = emailTemplate(`
    <p style="font-size:16px">Hola <strong>${nombre}</strong>,</p>
    <p style="font-size:15px;line-height:1.6">
      Fuiste invitado a formar parte de la app de gestión de <strong>${CLUB_CONFIG.nombre}</strong>.
    </p>
    <div style="background:#f5f5f5;border-radius:8px;padding:20px;margin:24px 0">
      <p style="margin:0 0 8px;font-size:13px;color:#666;text-transform:uppercase;letter-spacing:1px">Tus datos de acceso</p>
      <p style="margin:4px 0;font-size:15px"><strong>Email:</strong> ${email}</p>
      <p style="margin:4px 0;font-size:15px"><strong>Contraseña inicial:</strong> tu número de DNI</p>
    </div>
    <p style="font-size:15px;line-height:1.6">
      Descargá la app desde la <strong>Play Store</strong> o <strong>App Store</strong>
      buscando <em>"${CLUB_CONFIG.appNombre}"</em> e ingresá con estos datos.
    </p>
    <p style="font-size:13px;color:#888;margin-top:32px">
      Si tenés alguna consulta, contactá a la secretaría del club.
    </p>
  `)

  await enviarEmail({ to: email, subject: `Bienvenido a la app de ${CLUB_CONFIG.nombre}`, html })
}

// ─── Desactivar usuario ───────────────────────────────────────────────────────

async function handleDesactivar(userId: string): Promise<Response> {

  const [banRes, profileRes] = await Promise.all([
    // ban_duration '876000h' ≈ 100 años — efectivamente permanente
    supabaseAdmin.auth.admin.updateUserById(userId, { ban_duration: '876000h' }),
    supabaseAdmin.from('profiles').update({ activo: false }).eq('id', userId),
  ])

  if (banRes.error) return jsonError(500, 'Error al banear: ' + banRes.error.message)
  if (profileRes.error) return jsonError(500, 'Error al actualizar perfil: ' + profileRes.error.message)

  return jsonOk({ ok: true })
}

// ─── Eliminar usuario ─────────────────────────────────────────────────────────

async function handleEliminar(userId: string): Promise<Response> {

  const { error: deleteErr } = await supabaseAdmin.auth.admin.deleteUser(userId)
  if (deleteErr) return jsonError(500, 'Error al eliminar: ' + deleteErr.message)

  return jsonOk({ ok: true })
}

// ─── Quitar rol de staff ──────────────────────────────────────────────────────
// Para cuentas de socio con un rol de staff: se le sacan los roles que el caller
// gestiona y vuelve a su vista de socio. La cuenta no se borra (cascada a
// socios → cuotas/pagos).

async function handleQuitarRol(destino: Destino, callerRol: string): Promise<Response> {
  const roles = [...new Set([...(destino.roles ?? []), ...(destino.rol ? [destino.rol] : [])])]
  const resultado = rolesTrasQuitarStaff(callerRol, roles)
  if (!resultado) return jsonError(409, 'La cuenta no tiene otro rol: desactivala en lugar de quitarle el rol.')

  const { error } = await supabaseAdmin
    .from('profiles')
    .update({ roles: resultado.roles, rol: resultado.rol })
    .eq('id', destino.id)
  if (error) return jsonError(500, 'Error al quitar el rol: ' + error.message)
  return jsonOk({ ok: true, roles: resultado.roles, rol: resultado.rol })
}

// ─── Obtener datos de usuario ─────────────────────────────────────────────────

async function handleGetUser(userId: string): Promise<Response> {

  const { data: { user }, error } = await supabaseAdmin.auth.admin.getUserById(userId)
  if (error || !user) return jsonError(500, error?.message ?? 'Usuario no encontrado')

  return jsonOk({ email: user.email ?? '' })
}

// ─── Reactivar usuario ────────────────────────────────────────────────────────

async function handleReactivar(userId: string): Promise<Response> {

  const [unbanRes, profileRes] = await Promise.all([
    supabaseAdmin.auth.admin.updateUserById(userId, { ban_duration: 'none' }),
    supabaseAdmin.from('profiles').update({ activo: true }).eq('id', userId),
  ])

  if (unbanRes.error) return jsonError(500, 'Error al reactivar: ' + unbanRes.error.message)
  if (profileRes.error) return jsonError(500, 'Error al actualizar perfil: ' + profileRes.error.message)

  return jsonOk({ ok: true })
}
