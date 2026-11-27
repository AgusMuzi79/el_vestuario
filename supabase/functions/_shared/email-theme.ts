// Colors of the transactional email shell (emailTemplate in email.ts) and of
// call-to-action buttons inside email bodies. Inline styles only: email
// clients ignore CSS variables, so these are plain hex values.
// TODO(pizarra): replace provisional neutral palette with the Pizarra design system tokens.
export const EMAIL_COLORS = {
  header: '#18181B',      // header / footer band background
  titulo: '#60A5FA',      // club name in the header (accent)
  pie: '#A1A1AA',         // footer text
  boton: '#60A5FA',       // call-to-action button background (accent)
  textoBoton: '#09090B',  // call-to-action button text
} as const
