import { CLUB_CONFIG } from '@/config/club'
import type { Metadata } from 'next'
import PanelShell from '@/components/PanelShell'

export const metadata: Metadata = {
  title: {
    template: `%s — Secretaría · ${CLUB_CONFIG.nombre}`,
    default: `Secretaría — ${CLUB_CONFIG.nombre}`,
  },
}

export default function SecretariaLayout({ children }: { children: React.ReactNode }) {
  return <PanelShell panel="secretaria">{children}</PanelShell>
}
