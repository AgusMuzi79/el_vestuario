// TODO(multi-tenant): read from the clubs table (per club) instead of this static config.
//
// Single source of club data for Edge Functions. Same shape as
// app/config/club.ts and web/config/club.ts: keep them in sync.
// Values are neutral placeholders (no real club data).

export interface ClubConfig {
  /** Product (app) name shown in headers and footers. */
  readonly appNombre: string
  /** Full club name, e.g. in headers, emails and legal pages. */
  readonly nombre: string
  /** Short club name, e.g. email subjects and the web logotype. */
  readonly nombreCorto: string
  /** Founding year shown next to the club name ("EST. ..."). */
  readonly fundacion: string
  /** Public web base URL, without trailing slash. */
  readonly siteUrl: string
  /** Deep link scheme of the mobile app (app.config.js `scheme`). */
  readonly appScheme: string
  /** Domain of the synthetic emails the importer assigns (socio-{n}@<domain>). */
  readonly syntheticEmailDomain: string
  readonly contacto: {
    readonly email: string
    /** WhatsApp number in wa.me format (digits only, with country code). */
    readonly whatsappSecretaria: string
    /** Same number, human readable. */
    readonly whatsappLegible: string
  }
  readonly pagos: {
    /** Bank transfer alias for the membership fee. */
    readonly aliasTransferencia: string
    /** Default bank transfer alias for tennis bookings (tenis_config.alias_pago fallback). */
    readonly aliasTenis: string
  }
  /** Sports the club manages. Must match the CHECK constraints in the database. */
  readonly deportes: readonly ['rugby', 'hockey', 'tenis']
}

// Guarded so the pure *.check.ts files can import this module under Node (tsx).
type DenoEnv = { Deno?: { env: { get(name: string): string | undefined } } }
function env(name: string): string | undefined {
  return (globalThis as DenoEnv).Deno?.env.get(name)
}

const siteUrl = (env('SITE_URL') || 'http://localhost:3000').replace(/\/+$/, '')

export const CLUB_CONFIG: ClubConfig = {
  appNombre: 'El Vestuario',
  nombre: 'Club Demo',
  nombreCorto: 'Demo',
  fundacion: '2000',
  siteUrl,
  appScheme: 'elvestuario',
  syntheticEmailDomain: 'elvestuario.local',
  contacto: {
    email: 'contacto@example.com',
    whatsappSecretaria: '5490000000000',
    whatsappLegible: '+54 9 000 000-0000',
  },
  pagos: {
    aliasTransferencia: 'club.demo.alias',
    aliasTenis: 'club.demo.tenis',
  },
  deportes: ['rugby', 'hockey', 'tenis'],
}
