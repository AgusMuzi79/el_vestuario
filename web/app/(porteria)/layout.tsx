import { CLUB_CONFIG } from '@/config/club'
import type { Metadata } from 'next'
import PanelShell from '@/components/PanelShell'

export const metadata: Metadata = {
  title: {
    template: `%s — Gimnasio · ${CLUB_CONFIG.nombre}`,
    default: `Gimnasio — ${CLUB_CONFIG.nombre}`,
  },
}

export default function PorteriaLayout({ children }: { children: React.ReactNode }) {
  return <PanelShell panel="porteria">{children}</PanelShell>
}
