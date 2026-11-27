import { CLUB_CONFIG } from '@/config/club'
import type { Metadata } from 'next'
import PanelShell from '@/components/PanelShell'

export const metadata: Metadata = {
  title: {
    template: `%s — Subcomisión · ${CLUB_CONFIG.nombre}`,
    default: `Subcomisión — ${CLUB_CONFIG.nombre}`,
  },
}

export default function SubcomisionLayout({ children }: { children: React.ReactNode }) {
  return <PanelShell panel="subcomision">{children}</PanelShell>
}
