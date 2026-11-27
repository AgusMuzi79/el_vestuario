// TODO(multi-tenant): Mercado Pago flow to be redesigned per club (plan Gestión). Card debit actions removed.
// Edge Function: socios-pagos
// Gestión de pagos de cuotas — Mercado Pago.
// NUVIX es el único registro de pagos y el que manda los comprobantes: el pago
// manual de Secretaría y los comprobantes PDF por mail se sacaron (2026-10-26).
//
// Actions:
//   checkout              — Crea una preferencia de pago en Mercado Pago (llamada por el socio)
//   webhook               — Webhook de Mercado Pago al confirmar pago (sin JWT — MP lo llama directamente)
//   manual                — 410: se sacó el "Registrar pago" de Secretaría (NUVIX es la fuente)
//   declarar-comprobante  — 410 (aprobar-comprobante / rechazar-comprobante se
//    borraron el 2026-10-26 con la pantalla /secretaria/comprobantes: los
//    comprobantes llegan por WhatsApp; sin ellas una cuota declarada quedaba
//    'en_revision' para siempre)
//
// Deploy: supabase functions deploy socios-pagos --no-verify-jwt
//   (necesario para que el webhook de MP funcione sin JWT)
//
// Secrets requeridos:
//   MERCADOPAGO_ACCESS_TOKEN

import { CLUB_CONFIG } from '../_shared/club.ts'
import { supabaseAdmin } from '../_shared/supabase-admin.ts'
import { corsHeaders, jsonOk, jsonError } from '../_shared/cors.ts'

const MP_API = 'https://api.mercadopago.com'

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })

  const url    = new URL(req.url)
  const action = url.searchParams.get('action') ?? ''

  // webhook de MP llega sin JWT → manejarlo primero
  if (action === 'webhook' || req.method === 'POST' && url.pathname.endsWith('webhook')) {
    return handleWebhook(req)
  }

  // Para el resto, verificar JWT manualmente
  const jwt = req.headers.get('Authorization')?.replace('Bearer ', '')
  if (!jwt) return jsonError(401, 'Sin autorización')

  const { data: { user: caller }, error: authErr } = await supabaseAdmin.auth.getUser(jwt)
  if (authErr || !caller) return jsonError(401, 'Token inválido')

  const { data: callerProfile } = await supabaseAdmin
    .from('profiles')
    .select('rol')
    .eq('id', caller.id)
    .single()

  const callerRol = callerProfile?.rol ?? ''

  let body: Record<string, unknown>
  try { body = await req.json() } catch { return jsonError(400, 'Body inválido') }

  const bodyAction = body.action as string | undefined

  if (bodyAction === 'checkout')              return handleCheckout(body, callerRol, caller.id)
  if (bodyAction === 'manual') {
    return jsonError(410, 'El registro manual de pagos ya no existe: los pagos se cargan en NUVIX.')
  }
  // Sin aprobar/rechazar, una cuota declarada quedaba en 'en_revision' para
  // siempre: el comprobante se manda por WhatsApp y Secretaría lo carga en NUVIX.
  if (bodyAction === 'declarar-comprobante') {
    return jsonError(410, 'El comprobante se manda por WhatsApp a Secretaría.')
  }

  return jsonError(400, `Acción desconocida: ${bodyAction}`)
})

// ─── Crear preferencia de Mercado Pago ───────────────────────────────────────

async function handleCheckout(
  body: Record<string, unknown>,
  callerRol: string,
  callerId: string
): Promise<Response> {
  if (callerRol !== 'socio') return jsonError(403, 'Solo el socio puede iniciar el pago')

  const periodo = (body.periodo as string | undefined)?.trim()
  if (!periodo || !/^\d{4}-\d{2}$/.test(periodo)) {
    return jsonError(400, 'periodo inválido. Formato: YYYY-MM')
  }

  // Obtener datos del socio + categoría
  const { data: socio, error: socioErr } = await supabaseAdmin
    .from('socios')
    .select('id, numero_socio, estado, categorias_socio ( monto_mensual )')
    .eq('profile_id', callerId)
    .single()

  if (socioErr || !socio)       return jsonError(404, 'Socio no encontrado')
  if (socio.estado === 'inactivo') return jsonError(403, 'Socio inactivo')

  const categoria = socio.categorias_socio as { monto_mensual: number } | null
  if (!categoria) return jsonError(500, 'Categoría no encontrada')

  // Sumar servicios opcionales activos — importe real del vínculo manda sobre
  // el precio de catálogo (que sólo es informativo desde la reconciliación
  // con el Padrón de Servicios de NUVIX, 2026-08-05).
  const { data: serviciosActivos } = await supabaseAdmin
    .from('socio_servicios')
    .select('importe, servicios_opcionales ( monto_mensual )')
    .eq('socio_id', socio.id)

  const montoServicios = (serviciosActivos ?? []).reduce((sum, s) => {
    const srv = s.servicios_opcionales as { monto_mensual: number } | null
    return sum + (s.importe ?? srv?.monto_mensual ?? 0)
  }, 0)

  const montoTotal = categoria.monto_mensual + montoServicios

  // Verificar que no esté ya pagado
  const { data: cuotaExistente } = await supabaseAdmin
    .from('cuotas')
    .select('id, estado')
    .eq('socio_id', socio.id)
    .eq('periodo', periodo)
    .single()

  if (cuotaExistente?.estado === 'pagado') {
    return jsonError(409, `La cuota de ${periodo} ya está pagada`)
  }

  // Crear o reusar cuota
  let cuotaId: string
  if (cuotaExistente) {
    cuotaId = cuotaExistente.id
  } else {
    const { data: nuevaCuota, error: cuotaErr } = await supabaseAdmin
      .from('cuotas')
      .insert({
        socio_id: socio.id,
        periodo,
        monto:    montoTotal,
        estado:   'pendiente',
      })
      .select('id')
      .single()

    if (cuotaErr || !nuevaCuota) return jsonError(500, 'Error al crear cuota: ' + cuotaErr?.message)
    cuotaId = nuevaCuota.id
  }

  const monto = montoTotal
  const accessToken = Deno.env.get('MERCADOPAGO_ACCESS_TOKEN')!
  const supabaseUrl = Deno.env.get('SUPABASE_URL')!

  // Crear preferencia en Mercado Pago
  const mpRes = await fetch(`${MP_API}/checkout/preferences`, {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${accessToken}`,
      'Content-Type':  'application/json',
    },
    body: JSON.stringify({
      items: [{
        title:      `Cuota ${periodo} — Socio ${socio.numero_socio}`,
        quantity:   1,
        unit_price: monto,
        currency_id: 'ARS',
      }],
      external_reference:  cuotaId,
      notification_url:    `${supabaseUrl}/functions/v1/socios-pagos?action=webhook`,
      back_urls: {
        success: `${CLUB_CONFIG.appScheme}://pago-exitoso`,
        failure: `${CLUB_CONFIG.appScheme}://pago-fallido`,
        pending: `${CLUB_CONFIG.appScheme}://pago-pendiente`,
      },
      auto_return: 'approved',
    }),
  })

  if (!mpRes.ok) {
    const errBody = await mpRes.text()
    console.error('MP error:', errBody)
    return jsonError(502, 'Error al crear la preferencia de pago')
  }

  const mpData = await mpRes.json()
  return jsonOk({ checkout_url: mpData.init_point, cuota_id: cuotaId })
}

// ─── Webhook de Mercado Pago ──────────────────────────────────────────────────

async function handleWebhook(req: Request): Promise<Response> {
  let payload: Record<string, unknown>
  try { payload = await req.json() } catch { return new Response('ok', { status: 200 }) }

  // MP envía notificaciones de distintos tipos — solo procesar payment.updated
  if (payload.type !== 'payment') return new Response('ok', { status: 200 })

  const paymentId = (payload.data as { id?: string } | undefined)?.id
  if (!paymentId) return new Response('ok', { status: 200 })

  // Obtener detalle del pago desde MP
  const accessToken = Deno.env.get('MERCADOPAGO_ACCESS_TOKEN')!
  const mpRes = await fetch(`${MP_API}/v1/payments/${paymentId}`, {
    headers: { 'Authorization': `Bearer ${accessToken}` },
  })
  if (!mpRes.ok) return new Response('ok', { status: 200 })

  const payment = await mpRes.json()
  if (payment.status !== 'approved') return new Response('ok', { status: 200 })

  const cuotaId = payment.external_reference as string | undefined
  if (!cuotaId) return new Response('ok', { status: 200 })

  // Verificar que no esté ya procesado (deduplicación por mp_payment_id)
  const { data: pagoExistente } = await supabaseAdmin
    .from('pagos_socios')
    .select('id')
    .eq('mp_payment_id', String(paymentId))
    .single()

  if (pagoExistente) return new Response('ok', { status: 200 }) // ya procesado

  // Obtener cuota
  const { data: cuota } = await supabaseAdmin
    .from('cuotas')
    .select('id, socio_id, periodo, monto, estado')
    .eq('id', cuotaId)
    .single()

  if (!cuota || cuota.estado === 'pagado') return new Response('ok', { status: 200 })

  // Actualizar cuota + insertar pago en paralelo
  const [cuotaRes, pagoRes] = await Promise.all([
    supabaseAdmin.from('cuotas').update({ estado: 'pagado' }).eq('id', cuotaId),
    supabaseAdmin.from('pagos_socios').insert({
      socio_id:      cuota.socio_id,
      cuota_id:      cuotaId,
      monto:         cuota.monto,
      forma_pago:    'mercadopago',
      estado:        'aprobado',
      mp_payment_id: String(paymentId),
    }).select('id').single(),
  ])

  if (cuotaRes.error) console.error('Error actualizando cuota:', cuotaRes.error.message)

  if (pagoRes.error) console.error('Error registrando pago:', pagoRes.error.message)

  return new Response('ok', { status: 200 })
}

// ─── Helpers compartidos ──────────────────────────────────────────────────────
// Currently unused (their only callers were the removed card-debit actions).
// Kept as reference for the per-club Mercado Pago redesign.

// deno-lint-ignore no-unused-vars
async function calcularMontoSocio(socioId: string, categoriaMontoMensual: number): Promise<number> {
  // importe real del vínculo manda sobre el precio de catálogo (ver nota en handleCheckout)
  const { data: serviciosActivos } = await supabaseAdmin
    .from('socio_servicios')
    .select('importe, servicios_opcionales ( monto_mensual )')
    .eq('socio_id', socioId)

  const montoServicios = (serviciosActivos ?? []).reduce((sum, s) => {
    const srv = s.servicios_opcionales as { monto_mensual: number } | null
    return sum + (s.importe ?? srv?.monto_mensual ?? 0)
  }, 0)

  return categoriaMontoMensual + montoServicios
}

// deno-lint-ignore no-unused-vars
async function notificarSecretaria(titulo: string, cuerpo: string): Promise<void> {
  const { data: profiles } = await supabaseAdmin
    .from('profiles')
    .select('id')
    .in('rol', ['secretaria', 'admin', 'subcomision'])

  if (!profiles?.length) return
  const profileIds = profiles.map(p => p.id)

  const { data: tokens } = await supabaseAdmin
    .from('push_tokens')
    .select('token')
    .in('usuario_id', profileIds)

  const expoPushTokens = (tokens ?? [])
    .map(t => t.token)
    .filter(t => t.startsWith('ExponentPushToken'))

  if (!expoPushTokens.length) return

  await fetch('https://exp.host/--/api/v2/push/send', {
    method:  'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(expoPushTokens.map(token => ({
      to: token, title: titulo, body: cuerpo, sound: 'default', priority: 'high',
    }))),
  })
}
