// Guarda del refactor de tokens (auditoría UX, T17): los semánticos de
// constants/theme.ts resuelven a los mismos valores que antes estaban como
// literales en las pantallas del socio, y useTheme() expone la misma paleta
// histórica derivada de esa única fuente.
//   npx tsx app/lib/tokens.check.ts
// Sale con código distinto de 0 si algo falla. Si un rediseño cambia valores
// a propósito, se actualiza este archivo junto con theme.ts.

import assert from 'node:assert/strict'
import { colors } from '../constants/theme'
import { THEME_COLORS } from '../contexts/ThemeContext'

let casos = 0
function caso(nombre: string, fn: () => void) {
  fn()
  casos++
  console.log(`ok   - ${nombre}`)
}

// Pinned values of the provisional neutral dark palette (T5). If a redesign
// changes values on purpose, update this file together with theme.ts.
const existentes = {
  tinta:         '#F4F4F5',
  oro:           '#60A5FA',
  oroHondo:      '#3B82F6',
  papel:         '#18181B',
  blanco:        '#FFFFFF',
  grisClaro:     '#27272A',
  rojoUrgente:   '#CC4127',
  sobreOro:      '#09090B',
  oroSobreClaro: '#1D4ED8',
  rojoTexto:     '#E5634A',
}

const semanticos = {
  fondo:           '#18181B',
  card:            '#1F1F23',
  texto:           '#F4F4F5',
  muted:           '#A1A1AA',
  textoSecundario: '#D4D4D8',
  borde:           '#27272A',
  bordeRealce:     '#3F3F46',
  exito:           '#1A7A1A',
  confirmacion:    '#22C55E',
  estadoActivo:    '#2ECC71',
  estadoPendiente: '#E67E22',
}

caso('theme.ts: tokens existentes sin cambios de valor', () => {
  for (const [k, v] of Object.entries(existentes)) {
    assert.equal(colors[k as keyof typeof colors], v, k)
  }
})

caso('theme.ts: semánticos nuevos resuelven al literal que reemplazan', () => {
  for (const [k, v] of Object.entries(semanticos)) {
    assert.equal(colors[k as keyof typeof colors], v, k)
  }
})

// Keys useTheme() has always exposed, with the neutral dark values.
const paletaHistorica = {
  fondo:       '#18181B',
  texto:       '#F4F4F5',
  acento:      '#60A5FA',
  card:        '#1F1F23',
  tinta:       '#F4F4F5',
  papel:       '#18181B',
  oro:         '#60A5FA',
  oroHondo:    '#3B82F6',
  blanco:      '#FFFFFF',
  grisClaro:   '#27272A',
  rojoUrgente: '#CC4127',
  muted:       '#A1A1AA',
}

caso('ThemeContext: misma paleta histórica con las mismas claves', () => {
  for (const [k, v] of Object.entries(paletaHistorica)) {
    assert.equal(THEME_COLORS[k as keyof typeof THEME_COLORS], v, k)
  }
})

caso('ThemeContext: deriva de theme.ts (todo token de theme.ts está en useTheme)', () => {
  for (const [k, v] of Object.entries(colors)) {
    assert.equal(THEME_COLORS[k as keyof typeof THEME_COLORS], v, k)
  }
  assert.equal(THEME_COLORS.acento, colors.oro)
})

console.log(`\n${casos} casos OK`)
