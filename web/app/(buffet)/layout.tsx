import { CLUB_CONFIG } from '@/config/club'
import type { Metadata } from 'next'
import PanelShell from '@/components/PanelShell'

export const metadata: Metadata = {
  title: {
    template: `%s — Buffet · ${CLUB_CONFIG.nombre}`,
    default: `Buffet — ${CLUB_CONFIG.nombre}`,
  },
}

export default function BuffetLayout({ children }: { children: React.ReactNode }) {
  return <PanelShell panel="buffet">{children}</PanelShell>
}
