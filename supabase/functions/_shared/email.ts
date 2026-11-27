// Envío de mails vía Resend — usado por admin-usuarios (bienvenida) y
// socios-pagos (comprobantes). Fire-and-forget: si falta RESEND_API_KEY o
// CLUB_EMAIL_FROM, no envía y no rompe el flujo que lo llama (igual que antes).
//
// Cuando el club tenga su propia cuenta de Resend con el dominio verificado,
// alcanza con setear los 2 secrets — no hace falta tocar código:
//   supabase secrets set RESEND_API_KEY=re_xxx CLUB_EMAIL_FROM="Club Demo <no-reply@dominio-del-club.com>"

import { CLUB_CONFIG } from './club.ts'
import { EMAIL_COLORS } from './email-theme.ts'

const RESEND_API = 'https://api.resend.com/emails'

type EmailAttachment = { filename: string; content: string }

type EnviarEmailParams = {
  to: string
  subject: string
  html: string
  attachments?: EmailAttachment[]
}

export async function enviarEmail({ to, subject, html, attachments }: EnviarEmailParams): Promise<boolean> {
  const resendKey = Deno.env.get('RESEND_API_KEY')
  const from = Deno.env.get('CLUB_EMAIL_FROM')
  if (!resendKey || !from || !to) return false

  try {
    const res = await fetch(RESEND_API, {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        from,
        to: [to],
        subject,
        html,
        ...(attachments ? { attachments } : {}),
      }),
    })
    if (!res.ok) {
      console.error('Resend respondió con error:', res.status, await res.text())
      return false
    }
    return true
  } catch (err) {
    console.error('Error enviando email vía Resend:', err)
    return false
  }
}

// Shared visual shell for every club email. Colors live in email-theme.ts.
export function emailTemplate(bodyHtml: string): string {
  return `
    <div style="font-family:sans-serif;max-width:520px;margin:0 auto;color:#1a1a1a">
      <div style="background:${EMAIL_COLORS.header};padding:32px 24px;text-align:center">
        <h1 style="color:${EMAIL_COLORS.titulo};font-size:22px;margin:0;letter-spacing:2px">${CLUB_CONFIG.nombre.toUpperCase()}</h1>
      </div>
      <div style="padding:32px 24px;background:#ffffff">
        ${bodyHtml}
      </div>
      <div style="background:${EMAIL_COLORS.header};padding:16px 24px;text-align:center">
        <p style="color:${EMAIL_COLORS.pie};font-size:12px;margin:0">${CLUB_CONFIG.nombre} · Gestión Operativa</p>
      </div>
    </div>
  `
}
