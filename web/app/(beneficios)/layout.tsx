import { CLUB_CONFIG } from '@/config/club'
import type { Metadata } from 'next'
import PanelShell from '@/components/PanelShell'

export const metadata: Metadata = {
  title: {
    template: `%s — Beneficios · ${CLUB_CONFIG.nombre}`,
    default: `Beneficios — ${CLUB_CONFIG.nombre}`,
  },
}

export default function BeneficiosLayout({ children }: { children: React.ReactNode }) {
  return <PanelShell panel="beneficios">{children}</PanelShell>
}
