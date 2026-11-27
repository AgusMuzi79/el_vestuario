// TODO(pizarra): replace provisional neutral palette with the Pizarra design system tokens.
//
// Provisional neutral theme (zinc grays + one blue accent). This file is the
// single source of color values: ThemeContext derives its palettes from here.
// Token names are kept as-is (including the legacy brand-named ones such as
// `oro`, `tinta`, `papel`) so every file importing `colors` keeps compiling;
// Pizarra will rename them to semantic names.
//
// Legacy name -> meaning:
//   oro / oroHondo   accent / accent pressed (was the club's gold)
//   tinta            light ink: main text in dark mode, light surface in chips
//   papel            screen background (same as `fondo`)
//   sobreOro         text drawn on top of the accent and on colored badges
//   oroSobreClaro    accent drawn on top of a light surface (`tinta`)
//   grisClaro        border / divider (same as `borde`)

export type ThemeMode = 'light' | 'dark'

export interface Palette {
  tinta: string
  oro: string
  oroHondo: string
  papel: string
  blanco: string
  grisClaro: string
  rojoUrgente: string
  sobreOro: string
  oroSobreClaro: string
  rojoTexto: string
  mutedSobreClaro: string
  fondo: string           // screen background
  card: string            // cards, sheets and chips
  texto: string           // main text on fondo / card
  muted: string           // secondary text, labels, placeholders
  textoSecundario: string // supporting text, one step lighter than muted
  borde: string           // card borders, dividers, tracks
  bordeRealce: string     // physical member card border and its pieces
  exito: string           // paid: border, badge and icon
  confirmacion: string    // confirmed action text / button, match won
  estadoActivo: string    // ACTIVE status badge, slot available
  estadoPendiente: string // PENDING badge, missing photo banner
}

// Dark text used on light colored fills (accent, status badges, tenis grid).
const TEXTO_SOBRE_COLOR = '#09090B'

export const palettes: Record<ThemeMode, Palette> = {
  dark: {
    tinta:           '#F4F4F5',
    oro:             '#60A5FA',
    oroHondo:        '#3B82F6',
    papel:           '#18181B',
    blanco:          '#FFFFFF',
    grisClaro:       '#27272A',
    rojoUrgente:     '#CC4127',
    sobreOro:        TEXTO_SOBRE_COLOR,
    oroSobreClaro:   '#1D4ED8',
    rojoTexto:       '#E5634A',
    mutedSobreClaro: '#52525B',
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
  },
  light: {
    tinta:           '#18181B',
    oro:             '#2563EB',
    oroHondo:        '#1D4ED8',
    papel:           '#FAFAFA',
    blanco:          '#FFFFFF',
    grisClaro:       '#E4E4E7',
    rojoUrgente:     '#CC4127',
    sobreOro:        '#FFFFFF',
    oroSobreClaro:   '#1D4ED8',
    rojoTexto:       '#B91C1C',
    mutedSobreClaro: '#52525B',
    fondo:           '#FAFAFA',
    card:            '#FFFFFF',
    texto:           '#18181B',
    muted:           '#52525B',
    textoSecundario: '#3F3F46',
    borde:           '#E4E4E7',
    bordeRealce:     '#D4D4D8',
    exito:           '#1A7A1A',
    confirmacion:    '#15803D',
    estadoActivo:    '#15803D',
    estadoPendiente: '#C2410C',
  },
}

// The app is dark-only today: static `colors` is the dark palette. Files that
// need to follow a runtime theme must read `useTheme().colors` instead.
export const DEFAULT_THEME_MODE: ThemeMode = 'dark'
export const colors: Palette = palettes[DEFAULT_THEME_MODE]

// Tenis court grid (reservas-tenis): one fill per booking type and the text
// drawn on top with AA contrast (white only on the dark blue). Module colors,
// not brand colors. Ratios in lib/tenis.check.ts.
export const tenis = {
  web:           { fondo: '#10577D', texto: '#FFFFFF' }, // web booking (member) and guest
  telefonica:    { fondo: '#4094C4', texto: TEXTO_SOBRE_COLOR }, // phone booking
  torneo:        { fondo: '#F06B3A', texto: TEXTO_SOBRE_COLOR },
  clase:         { fondo: '#499A6B', texto: TEXTO_SOBRE_COLOR }, // class / school
  entrenamiento: { fondo: '#F5D580', texto: TEXTO_SOBRE_COLOR }, // academy
  noDisponible:  { fondo: '#BABFC2', texto: TEXTO_SOBRE_COLOR },
  enSuspenso:    { fondo: '#ACD2E7', texto: TEXTO_SOBRE_COLOR },
} as const

// Weekly tenis availability heatmap: green with many free courts, amber half,
// orange few, maroon full. AA text contrast (lib/tenisGrilla.check.ts).
export const calorTenis = {
  alto:     { fondo: '#1F7A3D', texto: '#FFFFFF' },
  medio:    { fondo: '#E3B341', texto: TEXTO_SOBRE_COLOR },
  bajo:     { fondo: '#E8742F', texto: TEXTO_SOBRE_COLOR },
  completo: { fondo: '#7A1F1F', texto: '#FFFFFF' },
} as const

// Single source of font families (loaded in app/_layout.tsx with useFonts).
// Barlow / Barlow Semi Condensed / JetBrains Mono are open fonts and stay for
// now. TODO(pizarra): font families and a central type scale (the ~984 literal
// `fontSize` values in app/ and components/) come from Pizarra.
export const fonts = {
  titulo: 'Barlow_900Black',
  cuerpo: 'Barlow_400Regular',
  label:  'BarlowSemiCondensed_600SemiBold',
  mono:   'JetBrainsMono_400Regular',
}
