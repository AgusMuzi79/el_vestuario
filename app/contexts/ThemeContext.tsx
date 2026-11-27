import React, { createContext, useContext, useMemo } from 'react'
import { DEFAULT_THEME_MODE, palettes, type Palette, type ThemeMode } from '../constants/theme'

// Palettes come from constants/theme.ts (single source). useTheme() keeps the
// historical keys (fondo, texto, acento, card, tinta, papel, oro, oroHondo,
// blanco, grisClaro, rojoUrgente, muted) plus the semantic ones. `acento` is
// the accent color (`oro`).
// TODO(pizarra): theme switching UI and the migration of static `colors`
// imports to useTheme() come with the Pizarra design system.
export type ThemeColors = Palette & { acento: string }

function buildThemeColors(palette: Palette): ThemeColors {
  return { ...palette, acento: palette.oro }
}

export const THEME_PALETTES: Record<ThemeMode, ThemeColors> = {
  light: buildThemeColors(palettes.light),
  dark: buildThemeColors(palettes.dark),
}

// Default (dark) palette, kept for existing imports.
export const THEME_COLORS: ThemeColors = THEME_PALETTES[DEFAULT_THEME_MODE]

interface ThemeContextValue {
  colors: ThemeColors
  isDark: boolean
  mode: ThemeMode
}

const DEFAULT_VALUE: ThemeContextValue = {
  colors: THEME_COLORS,
  isDark: DEFAULT_THEME_MODE === 'dark',
  mode: DEFAULT_THEME_MODE,
}

const ThemeContext = createContext<ThemeContextValue>(DEFAULT_VALUE)

export function ThemeProvider({
  children,
  mode = DEFAULT_THEME_MODE,
}: {
  children: React.ReactNode
  mode?: ThemeMode
}) {
  const value = useMemo<ThemeContextValue>(
    () => ({ colors: THEME_PALETTES[mode], isDark: mode === 'dark', mode }),
    [mode],
  )
  return (
    <ThemeContext.Provider value={value}>
      {children}
    </ThemeContext.Provider>
  )
}

export function useTheme() {
  return useContext(ThemeContext)
}
