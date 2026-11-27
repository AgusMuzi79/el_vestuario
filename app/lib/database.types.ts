export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.5"
  }
  graphql_public: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      graphql: {
        Args: {
          extensions?: Json
          operationName?: string
          query?: string
          variables?: Json
        }
        Returns: Json
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      accesos: {
        Row: {
          creado_en: string
          es_invitado: boolean
          id: string
          invitado_dni: string | null
          invitado_nombre: string | null
          punto: string
          semaforo: string | null
          sin_reserva: boolean
          sin_servicio: boolean
          socio_id: string | null
        }
        Insert: {
          creado_en?: string
          es_invitado?: boolean
          id?: string
          invitado_dni?: string | null
          invitado_nombre?: string | null
          punto?: string
          semaforo?: string | null
          sin_reserva?: boolean
          sin_servicio?: boolean
          socio_id?: string | null
        }
        Update: {
          creado_en?: string
          es_invitado?: boolean
          id?: string
          invitado_dni?: string | null
          invitado_nombre?: string | null
          punto?: string
          semaforo?: string | null
          sin_reserva?: boolean
          sin_servicio?: boolean
          socio_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "accesos_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      asistencias: {
        Row: {
          created_at: string
          division_id: string
          estado: string
          evento_id: string
          id: string
          jugador_id: string
          registrado_por: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          division_id: string
          estado: string
          evento_id: string
          id?: string
          jugador_id: string
          registrado_por: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          division_id?: string
          estado?: string
          evento_id?: string
          id?: string
          jugador_id?: string
          registrado_por?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "asistencias_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "asistencias_evento_id_fkey"
            columns: ["evento_id"]
            isOneToOne: false
            referencedRelation: "eventos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "asistencias_jugador_id_fkey"
            columns: ["jugador_id"]
            isOneToOne: false
            referencedRelation: "jugadores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "asistencias_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      categorias_socio: {
        Row: {
          activa: boolean
          created_at: string
          descripcion: string | null
          id: string
          monto_mensual: number
          nombre: string
          updated_at: string
        }
        Insert: {
          activa?: boolean
          created_at?: string
          descripcion?: string | null
          id?: string
          monto_mensual: number
          nombre: string
          updated_at?: string
        }
        Update: {
          activa?: boolean
          created_at?: string
          descripcion?: string | null
          id?: string
          monto_mensual?: number
          nombre?: string
          updated_at?: string
        }
        Relationships: []
      }
      categorias_socio_historial: {
        Row: {
          categoria_id: string
          created_at: string
          id: string
          monto_mensual: number
          vigente_desde: string
          vigente_hasta: string
        }
        Insert: {
          categoria_id: string
          created_at?: string
          id?: string
          monto_mensual: number
          vigente_desde: string
          vigente_hasta?: string
        }
        Update: {
          categoria_id?: string
          created_at?: string
          id?: string
          monto_mensual?: number
          vigente_desde?: string
          vigente_hasta?: string
        }
        Relationships: [
          {
            foreignKeyName: "categorias_socio_historial_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "categorias_socio"
            referencedColumns: ["id"]
          },
        ]
      }
      cobranzas: {
        Row: {
          created_at: string
          estado: string
          evento_financiero_id: string
          fecha_pago: string | null
          forma_de_pago: string | null
          id: string
          jugador_id: string
          monto: number | null
          registrado_por: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          estado?: string
          evento_financiero_id: string
          fecha_pago?: string | null
          forma_de_pago?: string | null
          id?: string
          jugador_id: string
          monto?: number | null
          registrado_por: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          estado?: string
          evento_financiero_id?: string
          fecha_pago?: string | null
          forma_de_pago?: string | null
          id?: string
          jugador_id?: string
          monto?: number | null
          registrado_por?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cobranzas_evento_financiero_id_fkey"
            columns: ["evento_financiero_id"]
            isOneToOne: false
            referencedRelation: "eventos_financieros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobranzas_jugador_id_fkey"
            columns: ["jugador_id"]
            isOneToOne: false
            referencedRelation: "jugadores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cobranzas_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      comprobantes_deuda: {
        Row: {
          a_vencer: number
          cod_cliente: string
          concepto: string | null
          descripcion: string | null
          es_saldo_anterior: boolean
          fecha: string | null
          id: string
          importacion_id: string
          mora_dias: number | null
          nombre_origen: string | null
          numero: string | null
          periodo: string | null
          prefijo: string | null
          socio_id: string | null
          tipo: string | null
          vencido: number
          vencimiento: string | null
        }
        Insert: {
          a_vencer?: number
          cod_cliente: string
          concepto?: string | null
          descripcion?: string | null
          es_saldo_anterior?: boolean
          fecha?: string | null
          id?: string
          importacion_id: string
          mora_dias?: number | null
          nombre_origen?: string | null
          numero?: string | null
          periodo?: string | null
          prefijo?: string | null
          socio_id?: string | null
          tipo?: string | null
          vencido?: number
          vencimiento?: string | null
        }
        Update: {
          a_vencer?: number
          cod_cliente?: string
          concepto?: string | null
          descripcion?: string | null
          es_saldo_anterior?: boolean
          fecha?: string | null
          id?: string
          importacion_id?: string
          mora_dias?: number | null
          nombre_origen?: string | null
          numero?: string | null
          periodo?: string | null
          prefijo?: string | null
          socio_id?: string | null
          tipo?: string | null
          vencido?: number
          vencimiento?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "comprobantes_deuda_importacion_id_fkey"
            columns: ["importacion_id"]
            isOneToOne: false
            referencedRelation: "importaciones_deuda"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "comprobantes_deuda_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      cuotas: {
        Row: {
          comprobante_path: string | null
          created_at: string
          estado: string
          id: string
          monto: number
          periodo: string
          socio_id: string
          updated_at: string
        }
        Insert: {
          comprobante_path?: string | null
          created_at?: string
          estado?: string
          id?: string
          monto: number
          periodo: string
          socio_id: string
          updated_at?: string
        }
        Update: {
          comprobante_path?: string | null
          created_at?: string
          estado?: string
          id?: string
          monto?: number
          periodo?: string
          socio_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cuotas_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      divisiones: {
        Row: {
          activa: boolean
          categoria: string
          created_at: string
          deporte: string
          edad_max: number | null
          edad_min: number | null
          id: string
          linea: string | null
          nombre: string
          rama: string | null
          siguiente_division_id: string | null
        }
        Insert: {
          activa?: boolean
          categoria: string
          created_at?: string
          deporte?: string
          edad_max?: number | null
          edad_min?: number | null
          id?: string
          linea?: string | null
          nombre: string
          rama?: string | null
          siguiente_division_id?: string | null
        }
        Update: {
          activa?: boolean
          categoria?: string
          created_at?: string
          deporte?: string
          edad_max?: number | null
          edad_min?: number | null
          id?: string
          linea?: string | null
          nombre?: string
          rama?: string | null
          siguiente_division_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "divisiones_siguiente_division_id_fkey"
            columns: ["siguiente_division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
        ]
      }
      documentos_fichaje: {
        Row: {
          created_at: string
          fichaje_id: string
          id: string
          nombre_archivo: string | null
          storage_path: string
          tipo: string
        }
        Insert: {
          created_at?: string
          fichaje_id: string
          id?: string
          nombre_archivo?: string | null
          storage_path: string
          tipo: string
        }
        Update: {
          created_at?: string
          fichaje_id?: string
          id?: string
          nombre_archivo?: string | null
          storage_path?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "documentos_fichaje_fichaje_id_fkey"
            columns: ["fichaje_id"]
            isOneToOne: false
            referencedRelation: "fichajes"
            referencedColumns: ["id"]
          },
        ]
      }
      egresos_evento: {
        Row: {
          concepto: string
          created_at: string
          evento_financiero_id: string
          fecha: string
          id: string
          monto: number
          registrado_por: string | null
        }
        Insert: {
          concepto: string
          created_at?: string
          evento_financiero_id: string
          fecha?: string
          id?: string
          monto: number
          registrado_por?: string | null
        }
        Update: {
          concepto?: string
          created_at?: string
          evento_financiero_id?: string
          fecha?: string
          id?: string
          monto?: number
          registrado_por?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "egresos_evento_evento_financiero_id_fkey"
            columns: ["evento_financiero_id"]
            isOneToOne: false
            referencedRelation: "eventos_financieros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "egresos_evento_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      equipos: {
        Row: {
          created_at: string
          created_by: string
          division_id: string
          id: string
          nombre: string
        }
        Insert: {
          created_at?: string
          created_by: string
          division_id: string
          id?: string
          nombre: string
        }
        Update: {
          created_at?: string
          created_by?: string
          division_id?: string
          id?: string
          nombre?: string
        }
        Relationships: [
          {
            foreignKeyName: "equipos_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "equipos_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
        ]
      }
      eventos: {
        Row: {
          cancelado: boolean
          creado_por: string
          created_at: string
          division_id: string
          fecha: string
          hora: string | null
          id: string
          lugar: string | null
          modalidad: string | null
          rival: string | null
          tipo: string
          titulo: string | null
          updated_at: string
        }
        Insert: {
          cancelado?: boolean
          creado_por: string
          created_at?: string
          division_id: string
          fecha: string
          hora?: string | null
          id?: string
          lugar?: string | null
          modalidad?: string | null
          rival?: string | null
          tipo: string
          titulo?: string | null
          updated_at?: string
        }
        Update: {
          cancelado?: boolean
          creado_por?: string
          created_at?: string
          division_id?: string
          fecha?: string
          hora?: string | null
          id?: string
          lugar?: string | null
          modalidad?: string | null
          rival?: string | null
          tipo?: string
          titulo?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "eventos_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "eventos_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
        ]
      }
      eventos_financieros: {
        Row: {
          creado_por: string
          created_at: string
          descripcion: string | null
          division_id: string | null
          estado: string
          evento_id: string | null
          fecha: string | null
          id: string
          nombre: string
          tipo: string
          updated_at: string
        }
        Insert: {
          creado_por: string
          created_at?: string
          descripcion?: string | null
          division_id?: string | null
          estado?: string
          evento_id?: string | null
          fecha?: string | null
          id?: string
          nombre: string
          tipo: string
          updated_at?: string
        }
        Update: {
          creado_por?: string
          created_at?: string
          descripcion?: string | null
          division_id?: string | null
          estado?: string
          evento_id?: string | null
          fecha?: string | null
          id?: string
          nombre?: string
          tipo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "eventos_financieros_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "eventos_financieros_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "eventos_financieros_evento_id_fkey"
            columns: ["evento_id"]
            isOneToOne: false
            referencedRelation: "eventos"
            referencedColumns: ["id"]
          },
        ]
      }
      eventos_financieros_divisiones: {
        Row: {
          division_id: string
          evento_financiero_id: string
          id: string
        }
        Insert: {
          division_id: string
          evento_financiero_id: string
          id?: string
        }
        Update: {
          division_id?: string
          evento_financiero_id?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "eventos_financieros_divisiones_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "eventos_financieros_divisiones_evento_financiero_id_fkey"
            columns: ["evento_financiero_id"]
            isOneToOne: false
            referencedRelation: "eventos_financieros"
            referencedColumns: ["id"]
          },
        ]
      }
      fechas_debito_automatico: {
        Row: {
          aviso_enviado: boolean
          aviso_enviado_at: string | null
          creado_por: string | null
          created_at: string
          fecha: string
          id: string
        }
        Insert: {
          aviso_enviado?: boolean
          aviso_enviado_at?: string | null
          creado_por?: string | null
          created_at?: string
          fecha: string
          id?: string
        }
        Update: {
          aviso_enviado?: boolean
          aviso_enviado_at?: string | null
          creado_por?: string | null
          created_at?: string
          fecha?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "fechas_debito_automatico_creado_por_fkey"
            columns: ["creado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      fichajes: {
        Row: {
          created_at: string
          fecha_fichaje: string
          id: string
          jugador_id: string
          registrado_por: string
        }
        Insert: {
          created_at?: string
          fecha_fichaje?: string
          id?: string
          jugador_id: string
          registrado_por: string
        }
        Update: {
          created_at?: string
          fecha_fichaje?: string
          id?: string
          jugador_id?: string
          registrado_por?: string
        }
        Relationships: [
          {
            foreignKeyName: "fichajes_jugador_id_fkey"
            columns: ["jugador_id"]
            isOneToOne: false
            referencedRelation: "jugadores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "fichajes_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      gimnasio_config: {
        Row: {
          anticipacion_dias: number
          faltas_activas: boolean
          faltas_activas_desde: string | null
          faltas_aviso: number
          faltas_baja: number
          id: number
          modo_cupos: string
          pct_cupo_fijos: number
          semanas_fijos: number
          tolerancia_min: number
          updated_at: string
          ventana_reserva: string
        }
        Insert: {
          anticipacion_dias?: number
          faltas_activas?: boolean
          faltas_activas_desde?: string | null
          faltas_aviso?: number
          faltas_baja?: number
          id?: number
          modo_cupos?: string
          pct_cupo_fijos?: number
          semanas_fijos?: number
          tolerancia_min?: number
          updated_at?: string
          ventana_reserva?: string
        }
        Update: {
          anticipacion_dias?: number
          faltas_activas?: boolean
          faltas_activas_desde?: string | null
          faltas_aviso?: number
          faltas_baja?: number
          id?: number
          modo_cupos?: string
          pct_cupo_fijos?: number
          semanas_fijos?: number
          tolerancia_min?: number
          updated_at?: string
          ventana_reserva?: string
        }
        Relationships: []
      }
      gimnasio_faltas_eventos: {
        Row: {
          creado_en: string
          fecha_ref: string
          franja_id: string
          id: string
          socio_id: string
          tipo: string
        }
        Insert: {
          creado_en?: string
          fecha_ref: string
          franja_id: string
          id?: string
          socio_id: string
          tipo: string
        }
        Update: {
          creado_en?: string
          fecha_ref?: string
          franja_id?: string
          id?: string
          socio_id?: string
          tipo?: string
        }
        Relationships: [
          {
            foreignKeyName: "gimnasio_faltas_eventos_franja_id_fkey"
            columns: ["franja_id"]
            isOneToOne: false
            referencedRelation: "gimnasio_franjas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gimnasio_faltas_eventos_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      gimnasio_franjas: {
        Row: {
          activa: boolean
          created_at: string
          cupo: number
          dia_semana: number
          hora_desde: string
          hora_hasta: string
          id: string
          profesor: string | null
          updated_at: string
        }
        Insert: {
          activa?: boolean
          created_at?: string
          cupo: number
          dia_semana: number
          hora_desde: string
          hora_hasta: string
          id?: string
          profesor?: string | null
          updated_at?: string
        }
        Update: {
          activa?: boolean
          created_at?: string
          cupo?: number
          dia_semana?: number
          hora_desde?: string
          hora_hasta?: string
          id?: string
          profesor?: string | null
          updated_at?: string
        }
        Relationships: []
      }
      gimnasio_franjas_excepciones: {
        Row: {
          cerrado: boolean
          created_at: string
          cupo_override: number | null
          fecha: string
          franja_id: string | null
          id: string
          motivo: string | null
          updated_at: string
        }
        Insert: {
          cerrado?: boolean
          created_at?: string
          cupo_override?: number | null
          fecha: string
          franja_id?: string | null
          id?: string
          motivo?: string | null
          updated_at?: string
        }
        Update: {
          cerrado?: boolean
          created_at?: string
          cupo_override?: number | null
          fecha?: string
          franja_id?: string | null
          id?: string
          motivo?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gimnasio_franjas_excepciones_franja_id_fkey"
            columns: ["franja_id"]
            isOneToOne: false
            referencedRelation: "gimnasio_franjas"
            referencedColumns: ["id"]
          },
        ]
      }
      gimnasio_reservas: {
        Row: {
          created_at: string
          estado: string
          fecha: string
          franja_id: string
          id: string
          origen: string
          socio_id: string
          turno_fijo_id: string | null
          updated_at: string
        }
        Insert: {
          created_at?: string
          estado?: string
          fecha: string
          franja_id: string
          id?: string
          origen?: string
          socio_id: string
          turno_fijo_id?: string | null
          updated_at?: string
        }
        Update: {
          created_at?: string
          estado?: string
          fecha?: string
          franja_id?: string
          id?: string
          origen?: string
          socio_id?: string
          turno_fijo_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gimnasio_reservas_franja_id_fkey"
            columns: ["franja_id"]
            isOneToOne: false
            referencedRelation: "gimnasio_franjas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gimnasio_reservas_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gimnasio_reservas_turno_fijo_id_fkey"
            columns: ["turno_fijo_id"]
            isOneToOne: false
            referencedRelation: "gimnasio_turnos_fijos"
            referencedColumns: ["id"]
          },
        ]
      }
      gimnasio_turnos_fijos: {
        Row: {
          activo: boolean
          created_at: string
          faltas_consecutivas: number
          franja_id: string
          id: string
          socio_id: string
          updated_at: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          faltas_consecutivas?: number
          franja_id: string
          id?: string
          socio_id: string
          updated_at?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          faltas_consecutivas?: number
          franja_id?: string
          id?: string
          socio_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gimnasio_turnos_fijos_franja_id_fkey"
            columns: ["franja_id"]
            isOneToOne: false
            referencedRelation: "gimnasio_franjas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gimnasio_turnos_fijos_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      grtp_etapas: {
        Row: {
          descripcion: string
          duracion_minima_horas_adultos: number
          duracion_minima_horas_menores: number
          id: string
          numero: number
          titulo: string
        }
        Insert: {
          descripcion: string
          duracion_minima_horas_adultos: number
          duracion_minima_horas_menores: number
          id?: string
          numero: number
          titulo: string
        }
        Update: {
          descripcion?: string
          duracion_minima_horas_adultos?: number
          duracion_minima_horas_menores?: number
          id?: string
          numero?: number
          titulo?: string
        }
        Relationships: []
      }
      importaciones_deuda: {
        Row: {
          archivo_nombre: string | null
          comprobantes: number | null
          created_at: string
          fecha_corte: string
          id: string
          importado_por: string | null
          periodo_desde: string | null
          periodo_hasta: string | null
          personas: number | null
          reconcilia: boolean
          sin_match: number | null
          socios_matcheados: number | null
          total_a_vencer: number | null
          total_general: number | null
          total_vencido: number | null
        }
        Insert: {
          archivo_nombre?: string | null
          comprobantes?: number | null
          created_at?: string
          fecha_corte: string
          id?: string
          importado_por?: string | null
          periodo_desde?: string | null
          periodo_hasta?: string | null
          personas?: number | null
          reconcilia: boolean
          sin_match?: number | null
          socios_matcheados?: number | null
          total_a_vencer?: number | null
          total_general?: number | null
          total_vencido?: number | null
        }
        Update: {
          archivo_nombre?: string | null
          comprobantes?: number | null
          created_at?: string
          fecha_corte?: string
          id?: string
          importado_por?: string | null
          periodo_desde?: string | null
          periodo_hasta?: string | null
          personas?: number | null
          reconcilia?: boolean
          sin_match?: number | null
          socios_matcheados?: number | null
          total_a_vencer?: number | null
          total_general?: number | null
          total_vencido?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "importaciones_deuda_importado_por_fkey"
            columns: ["importado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      importaciones_servicios: {
        Row: {
          actualizados: number
          agregados: number
          archivo_nombre: string | null
          created_at: string
          eliminados: number
          errores: number
          id: string
          importado_por: string | null
          omitidos: number
          sin_cambio: number
        }
        Insert: {
          actualizados?: number
          agregados?: number
          archivo_nombre?: string | null
          created_at?: string
          eliminados?: number
          errores?: number
          id?: string
          importado_por?: string | null
          omitidos?: number
          sin_cambio?: number
        }
        Update: {
          actualizados?: number
          agregados?: number
          archivo_nombre?: string | null
          created_at?: string
          eliminados?: number
          errores?: number
          id?: string
          importado_por?: string | null
          omitidos?: number
          sin_cambio?: number
        }
        Relationships: [
          {
            foreignKeyName: "importaciones_servicios_importado_por_fkey"
            columns: ["importado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      importaciones_socios: {
        Row: {
          actualizados: number
          altas: number
          archivo_nombre: string | null
          bajas: number
          created_at: string
          errores: number
          id: string
          importado_por: string | null
          sin_cambio: number
        }
        Insert: {
          actualizados?: number
          altas?: number
          archivo_nombre?: string | null
          bajas?: number
          created_at?: string
          errores?: number
          id?: string
          importado_por?: string | null
          sin_cambio?: number
        }
        Update: {
          actualizados?: number
          altas?: number
          archivo_nombre?: string | null
          bajas?: number
          created_at?: string
          errores?: number
          id?: string
          importado_por?: string | null
          sin_cambio?: number
        }
        Relationships: [
          {
            foreignKeyName: "importaciones_socios_importado_por_fkey"
            columns: ["importado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      items_pedido: {
        Row: {
          cantidad: number
          concepto: string
          created_at: string
          id: string
          pedido_id: string
        }
        Insert: {
          cantidad: number
          concepto: string
          created_at?: string
          id?: string
          pedido_id: string
        }
        Update: {
          cantidad?: number
          concepto?: string
          created_at?: string
          id?: string
          pedido_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "items_pedido_pedido_id_fkey"
            columns: ["pedido_id"]
            isOneToOne: false
            referencedRelation: "pedidos"
            referencedColumns: ["id"]
          },
        ]
      }
      jugadores: {
        Row: {
          activo: boolean
          created_at: string
          division_id: string
          dni: string
          fecha_nacimiento: string
          fichado_temporada_actual: boolean
          id: string
          nombre_completo: string
          posicion: string | null
          socio_id: string | null
          updated_at: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          division_id: string
          dni: string
          fecha_nacimiento: string
          fichado_temporada_actual?: boolean
          id?: string
          nombre_completo: string
          posicion?: string | null
          socio_id?: string | null
          updated_at?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          division_id?: string
          dni?: string
          fecha_nacimiento?: string
          fichado_temporada_actual?: boolean
          id?: string
          nombre_completo?: string
          posicion?: string | null
          socio_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "jugadores_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "jugadores_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      lesiones: {
        Row: {
          created_at: string
          descripcion: string
          division_id: string
          fecha: string
          grado: number
          id: string
          jugador_id: string
          registrado_por: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          descripcion: string
          division_id: string
          fecha: string
          grado: number
          id?: string
          jugador_id: string
          registrado_por: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          descripcion?: string
          division_id?: string
          fecha?: string
          grado?: number
          id?: string
          jugador_id?: string
          registrado_por?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesiones_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesiones_jugador_id_fkey"
            columns: ["jugador_id"]
            isOneToOne: false
            referencedRelation: "jugadores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesiones_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      mesa_jugadores: {
        Row: {
          id: string
          jugador_id: string
          mesa_id: string
          rol_en_mesa: string
        }
        Insert: {
          id?: string
          jugador_id: string
          mesa_id: string
          rol_en_mesa: string
        }
        Update: {
          id?: string
          jugador_id?: string
          mesa_id?: string
          rol_en_mesa?: string
        }
        Relationships: [
          {
            foreignKeyName: "mesa_jugadores_jugador_id_fkey"
            columns: ["jugador_id"]
            isOneToOne: false
            referencedRelation: "jugadores"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "mesa_jugadores_mesa_id_fkey"
            columns: ["mesa_id"]
            isOneToOne: false
            referencedRelation: "mesas_de_partido"
            referencedColumns: ["id"]
          },
        ]
      }
      mesas_de_partido: {
        Row: {
          created_at: string
          equipo_id: string | null
          evento_id: string
          id: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          equipo_id?: string | null
          evento_id: string
          id?: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          equipo_id?: string | null
          evento_id?: string
          id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "mesas_de_partido_equipo_id_fkey"
            columns: ["equipo_id"]
            isOneToOne: false
            referencedRelation: "equipos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "mesas_de_partido_evento_id_fkey"
            columns: ["evento_id"]
            isOneToOne: false
            referencedRelation: "eventos"
            referencedColumns: ["id"]
          },
        ]
      }
      noticias: {
        Row: {
          audiencia: string
          autor_id: string
          created_at: string
          cuerpo: string
          division_id: string | null
          etiquetas: string[]
          generada_automaticamente: boolean
          id: string
          imagen_path: string | null
          imagenes: string[]
          publicada: boolean
          titulo: string
          updated_at: string
        }
        Insert: {
          audiencia?: string
          autor_id: string
          created_at?: string
          cuerpo: string
          division_id?: string | null
          etiquetas?: string[]
          generada_automaticamente?: boolean
          id?: string
          imagen_path?: string | null
          imagenes?: string[]
          publicada?: boolean
          titulo: string
          updated_at?: string
        }
        Update: {
          audiencia?: string
          autor_id?: string
          created_at?: string
          cuerpo?: string
          division_id?: string | null
          etiquetas?: string[]
          generada_automaticamente?: boolean
          id?: string
          imagen_path?: string | null
          imagenes?: string[]
          publicada?: boolean
          titulo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "noticias_autor_id_fkey"
            columns: ["autor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "noticias_division_id_fkey"
            columns: ["division_id"]
            isOneToOne: false
            referencedRelation: "divisiones"
            referencedColumns: ["id"]
          },
        ]
      }
      notificaciones: {
        Row: {
          created_at: string
          evento_referencia_id: string | null
          evento_referencia_tipo: string | null
          id: string
          mensaje: string
          origen_usuario_id: string | null
          tipo: string
          titulo: string
        }
        Insert: {
          created_at?: string
          evento_referencia_id?: string | null
          evento_referencia_tipo?: string | null
          id?: string
          mensaje: string
          origen_usuario_id?: string | null
          tipo: string
          titulo: string
        }
        Update: {
          created_at?: string
          evento_referencia_id?: string | null
          evento_referencia_tipo?: string | null
          id?: string
          mensaje?: string
          origen_usuario_id?: string | null
          tipo?: string
          titulo?: string
        }
        Relationships: [
          {
            foreignKeyName: "notificaciones_origen_usuario_id_fkey"
            columns: ["origen_usuario_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      notificaciones_destinatarios: {
        Row: {
          created_at: string
          fecha_lectura: string | null
          id: string
          leida: boolean
          notificacion_id: string
          usuario_id: string
        }
        Insert: {
          created_at?: string
          fecha_lectura?: string | null
          id?: string
          leida?: boolean
          notificacion_id: string
          usuario_id: string
        }
        Update: {
          created_at?: string
          fecha_lectura?: string | null
          id?: string
          leida?: boolean
          notificacion_id?: string
          usuario_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notificaciones_destinatarios_notificacion_id_fkey"
            columns: ["notificacion_id"]
            isOneToOne: false
            referencedRelation: "notificaciones"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "notificaciones_destinatarios_usuario_id_fkey"
            columns: ["usuario_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pagos_socios: {
        Row: {
          comprobante_path: string | null
          created_at: string
          cuota_id: string
          estado: string
          forma_pago: string
          id: string
          monto: number
          mp_payment_id: string | null
          registrado_por: string | null
          socio_id: string
          updated_at: string
        }
        Insert: {
          comprobante_path?: string | null
          created_at?: string
          cuota_id: string
          estado?: string
          forma_pago: string
          id?: string
          monto: number
          mp_payment_id?: string | null
          registrado_por?: string | null
          socio_id: string
          updated_at?: string
        }
        Update: {
          comprobante_path?: string | null
          created_at?: string
          cuota_id?: string
          estado?: string
          forma_pago?: string
          id?: string
          monto?: number
          mp_payment_id?: string | null
          registrado_por?: string | null
          socio_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "pagos_socios_cuota_id_fkey"
            columns: ["cuota_id"]
            isOneToOne: false
            referencedRelation: "cuotas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pagos_socios_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pagos_socios_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      pedidos: {
        Row: {
          created_at: string
          estado: string
          evento_financiero_id: string
          fecha_confirmacion: string | null
          id: string
          manager_id: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          estado?: string
          evento_financiero_id: string
          fecha_confirmacion?: string | null
          id?: string
          manager_id: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          estado?: string
          evento_financiero_id?: string
          fecha_confirmacion?: string | null
          id?: string
          manager_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "pedidos_evento_financiero_id_fkey"
            columns: ["evento_financiero_id"]
            isOneToOne: false
            referencedRelation: "eventos_financieros"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pedidos_manager_id_fkey"
            columns: ["manager_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          activo: boolean
          created_at: string
          deporte: string | null
          divisiones: string[] | null
          dni: string | null
          id: string
          mail_sintetico_omitido: boolean
          nombre: string
          rol: string
          roles: string[]
          updated_at: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          deporte?: string | null
          divisiones?: string[] | null
          dni?: string | null
          id: string
          mail_sintetico_omitido?: boolean
          nombre: string
          rol: string
          roles?: string[]
          updated_at?: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          deporte?: string | null
          divisiones?: string[] | null
          dni?: string | null
          id?: string
          mail_sintetico_omitido?: boolean
          nombre?: string
          rol?: string
          roles?: string[]
          updated_at?: string
        }
        Relationships: []
      }
      protocolo_alertas: {
        Row: {
          descripcion: string
          es_criterio1: boolean
          id: string
          protocolo_id: string
        }
        Insert: {
          descripcion: string
          es_criterio1?: boolean
          id?: string
          protocolo_id: string
        }
        Update: {
          descripcion?: string
          es_criterio1?: boolean
          id?: string
          protocolo_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "protocolo_alertas_protocolo_id_fkey"
            columns: ["protocolo_id"]
            isOneToOne: false
            referencedRelation: "protocolos_lesion"
            referencedColumns: ["id"]
          },
        ]
      }
      protocolo_pasos: {
        Row: {
          descripcion: string
          es_critico: boolean
          id: string
          orden: number
          protocolo_id: string
          titulo: string
        }
        Insert: {
          descripcion: string
          es_critico?: boolean
          id?: string
          orden: number
          protocolo_id: string
          titulo: string
        }
        Update: {
          descripcion?: string
          es_critico?: boolean
          id?: string
          orden?: number
          protocolo_id?: string
          titulo?: string
        }
        Relationships: [
          {
            foreignKeyName: "protocolo_pasos_protocolo_id_fkey"
            columns: ["protocolo_id"]
            isOneToOne: false
            referencedRelation: "protocolos_lesion"
            referencedColumns: ["id"]
          },
        ]
      }
      protocolos: {
        Row: {
          created_at: string
          grado_asociado: number | null
          id: string
          nombre_archivo: string | null
          storage_path: string
          subido_por: string
          titulo: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          grado_asociado?: number | null
          id?: string
          nombre_archivo?: string | null
          storage_path: string
          subido_por: string
          titulo: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          grado_asociado?: number | null
          id?: string
          nombre_archivo?: string | null
          storage_path?: string
          subido_por?: string
          titulo?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "protocolos_subido_por_fkey"
            columns: ["subido_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      protocolos_lesion: {
        Row: {
          created_at: string
          descripcion: string
          disponible_offline: boolean
          grado: number
          id: string
          notas_uar: string | null
          retiro_inmediato: boolean
          tipo: string
          titulo: string
        }
        Insert: {
          created_at?: string
          descripcion: string
          disponible_offline?: boolean
          grado: number
          id?: string
          notas_uar?: string | null
          retiro_inmediato?: boolean
          tipo: string
          titulo: string
        }
        Update: {
          created_at?: string
          descripcion?: string
          disponible_offline?: boolean
          grado?: number
          id?: string
          notas_uar?: string | null
          retiro_inmediato?: boolean
          tipo?: string
          titulo?: string
        }
        Relationships: []
      }
      push_tokens: {
        Row: {
          created_at: string
          id: string
          plataforma: string | null
          token: string
          updated_at: string
          usuario_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          plataforma?: string | null
          token: string
          updated_at?: string
          usuario_id: string
        }
        Update: {
          created_at?: string
          id?: string
          plataforma?: string | null
          token?: string
          updated_at?: string
          usuario_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_tokens_usuario_id_fkey"
            columns: ["usuario_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      reconciliaciones_socios: {
        Row: {
          dry_run: boolean
          ejecutado_en: string
          ejecutado_por: string | null
          id: string
          resumen: Json
        }
        Insert: {
          dry_run: boolean
          ejecutado_en?: string
          ejecutado_por?: string | null
          id?: string
          resumen: Json
        }
        Update: {
          dry_run?: boolean
          ejecutado_en?: string
          ejecutado_por?: string | null
          id?: string
          resumen?: Json
        }
        Relationships: [
          {
            foreignKeyName: "reconciliaciones_socios_ejecutado_por_fkey"
            columns: ["ejecutado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      recordatorios_deuda_envios: {
        Row: {
          destinatarios: number
          ejecutado_at: string
          enviados: number
          estado: string
          fecha_corte: string | null
          id: string
          mes: string
          motivo: string | null
          sin_token: number
        }
        Insert: {
          destinatarios?: number
          ejecutado_at?: string
          enviados?: number
          estado: string
          fecha_corte?: string | null
          id?: string
          mes: string
          motivo?: string | null
          sin_token?: number
        }
        Update: {
          destinatarios?: number
          ejecutado_at?: string
          enviados?: number
          estado?: string
          fecha_corte?: string | null
          id?: string
          mes?: string
          motivo?: string | null
          sin_token?: number
        }
        Relationships: []
      }
      resultados: {
        Row: {
          created_at: string
          equipo_id: string | null
          evento_id: string
          id: string
          puntos_propios: number
          puntos_rival: number
          registrado_por: string
          rival: string | null
          updated_at: string
        }
        Insert: {
          created_at?: string
          equipo_id?: string | null
          evento_id: string
          id?: string
          puntos_propios: number
          puntos_rival: number
          registrado_por: string
          rival?: string | null
          updated_at?: string
        }
        Update: {
          created_at?: string
          equipo_id?: string | null
          evento_id?: string
          id?: string
          puntos_propios?: number
          puntos_rival?: number
          registrado_por?: string
          rival?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "resultados_equipo_id_fkey"
            columns: ["equipo_id"]
            isOneToOne: false
            referencedRelation: "equipos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resultados_evento_id_fkey"
            columns: ["evento_id"]
            isOneToOne: false
            referencedRelation: "eventos"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resultados_registrado_por_fkey"
            columns: ["registrado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      servicios_opcionales: {
        Row: {
          activo: boolean
          created_at: string
          descripcion: string | null
          id: string
          monto_mensual: number
          nombre: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          descripcion?: string | null
          id?: string
          monto_mensual?: number
          nombre: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          descripcion?: string | null
          id?: string
          monto_mensual?: number
          nombre?: string
        }
        Relationships: []
      }
      socio_servicios: {
        Row: {
          created_at: string
          id: string
          importe: number | null
          servicio_id: string
          socio_id: string
          variante_nuvix: string | null
        }
        Insert: {
          created_at?: string
          id?: string
          importe?: number | null
          servicio_id: string
          socio_id: string
          variante_nuvix?: string | null
        }
        Update: {
          created_at?: string
          id?: string
          importe?: number | null
          servicio_id?: string
          socio_id?: string
          variante_nuvix?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "socio_servicios_servicio_id_fkey"
            columns: ["servicio_id"]
            isOneToOne: false
            referencedRelation: "servicios_opcionales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "socio_servicios_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      socios: {
        Row: {
          aviso_inactividad_enviado_at: string | null
          cabecera_id: string | null
          categoria_id: string
          cobro_con_tarjeta: boolean
          created_at: string
          deuda_actualizada_at: string | null
          deuda_vencida: number
          dni: string
          estado: string
          excluir_de_import: boolean
          fecha_nacimiento: string | null
          foto_path: string | null
          foto_validada: boolean
          id: string
          meses_impagos: number
          mora_max_dias: number
          mp_customer_id: string | null
          nombre_padron: string | null
          numero_socio: string
          profile_id: string
          recordatorio_deuda_enviado_at: string | null
          semaforo: string | null
          ultima_importacion_id: string | null
          updated_at: string
        }
        Insert: {
          aviso_inactividad_enviado_at?: string | null
          cabecera_id?: string | null
          categoria_id: string
          cobro_con_tarjeta?: boolean
          created_at?: string
          deuda_actualizada_at?: string | null
          deuda_vencida?: number
          dni: string
          estado?: string
          excluir_de_import?: boolean
          fecha_nacimiento?: string | null
          foto_path?: string | null
          foto_validada?: boolean
          id?: string
          meses_impagos?: number
          mora_max_dias?: number
          mp_customer_id?: string | null
          nombre_padron?: string | null
          numero_socio?: string
          profile_id: string
          recordatorio_deuda_enviado_at?: string | null
          semaforo?: string | null
          ultima_importacion_id?: string | null
          updated_at?: string
        }
        Update: {
          aviso_inactividad_enviado_at?: string | null
          cabecera_id?: string | null
          categoria_id?: string
          cobro_con_tarjeta?: boolean
          created_at?: string
          deuda_actualizada_at?: string | null
          deuda_vencida?: number
          dni?: string
          estado?: string
          excluir_de_import?: boolean
          fecha_nacimiento?: string | null
          foto_path?: string | null
          foto_validada?: boolean
          id?: string
          meses_impagos?: number
          mora_max_dias?: number
          mp_customer_id?: string | null
          nombre_padron?: string | null
          numero_socio?: string
          profile_id?: string
          recordatorio_deuda_enviado_at?: string | null
          semaforo?: string | null
          ultima_importacion_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "socios_cabecera_id_fkey"
            columns: ["cabecera_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "socios_categoria_id_fkey"
            columns: ["categoria_id"]
            isOneToOne: false
            referencedRelation: "categorias_socio"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "socios_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "socios_ultima_importacion_id_fkey"
            columns: ["ultima_importacion_id"]
            isOneToOne: false
            referencedRelation: "importaciones_socios"
            referencedColumns: ["id"]
          },
        ]
      }
      socios_secrets: {
        Row: {
          created_at: string
          socio_id: string
          totp_secret: string
        }
        Insert: {
          created_at?: string
          socio_id: string
          totp_secret: string
        }
        Update: {
          created_at?: string
          socio_id?: string
          totp_secret?: string
        }
        Relationships: [
          {
            foreignKeyName: "socios_secrets_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: true
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      solicitudes_baja: {
        Row: {
          created_at: string
          estado: string
          id: string
          procesada_at: string | null
          procesada_por: string | null
          profile_id: string
          socio_id: string | null
        }
        Insert: {
          created_at?: string
          estado?: string
          id?: string
          procesada_at?: string | null
          procesada_por?: string | null
          profile_id: string
          socio_id?: string | null
        }
        Update: {
          created_at?: string
          estado?: string
          id?: string
          procesada_at?: string | null
          procesada_por?: string | null
          profile_id?: string
          socio_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "solicitudes_baja_procesada_por_fkey"
            columns: ["procesada_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "solicitudes_baja_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "solicitudes_baja_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      terminos_aceptaciones: {
        Row: {
          aceptado_at: string
          id: string
          profile_id: string
          version_id: string
        }
        Insert: {
          aceptado_at?: string
          id?: string
          profile_id: string
          version_id: string
        }
        Update: {
          aceptado_at?: string
          id?: string
          profile_id?: string
          version_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "terminos_aceptaciones_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "terminos_aceptaciones_version_id_fkey"
            columns: ["version_id"]
            isOneToOne: false
            referencedRelation: "terminos_versiones"
            referencedColumns: ["id"]
          },
        ]
      }
      terminos_versiones: {
        Row: {
          activo: boolean
          created_at: string
          id: string
          pdf_path: string
          publicado_por: string | null
          titulo: string
          version: string
        }
        Insert: {
          activo?: boolean
          created_at?: string
          id?: string
          pdf_path: string
          publicado_por?: string | null
          titulo: string
          version: string
        }
        Update: {
          activo?: boolean
          created_at?: string
          id?: string
          pdf_path?: string
          publicado_por?: string | null
          titulo?: string
          version?: string
        }
        Relationships: [
          {
            foreignKeyName: "terminos_versiones_publicado_por_fkey"
            columns: ["publicado_por"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      tutor_verificaciones: {
        Row: {
          codigo_hash: string
          created_at: string
          email: string
          expires_at: string
          fecha_nacimiento_tutor: string
          id: string
          intentos: number
          relacion: string
          socio_id: string
          usado_at: string | null
        }
        Insert: {
          codigo_hash: string
          created_at?: string
          email: string
          expires_at: string
          fecha_nacimiento_tutor: string
          id?: string
          intentos?: number
          relacion: string
          socio_id: string
          usado_at?: string | null
        }
        Update: {
          codigo_hash?: string
          created_at?: string
          email?: string
          expires_at?: string
          fecha_nacimiento_tutor?: string
          id?: string
          intentos?: number
          relacion?: string
          socio_id?: string
          usado_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "tutor_verificaciones_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
        ]
      }
      tutores_menores: {
        Row: {
          created_at: string
          id: string
          relacion: string
          socio_id: string
          tutor_profile_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          relacion: string
          socio_id: string
          tutor_profile_id: string
        }
        Update: {
          created_at?: string
          id?: string
          relacion?: string
          socio_id?: string
          tutor_profile_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "tutores_menores_socio_id_fkey"
            columns: ["socio_id"]
            isOneToOne: false
            referencedRelation: "socios"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tutores_menores_tutor_profile_id_fkey"
            columns: ["tutor_profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      _mover_jugador_division: {
        Args: {
          p_division_destino: string
          p_jugador_id: string
          p_reset_fichado: boolean
        }
        Returns: string
      }
      agenda_socio: {
        Args: { p_desde?: string; p_hasta?: string }
        Returns: Json
      }
      buscar_socios_por_nombre: {
        Args: { q: string }
        Returns: {
          id: string
          nombre: string
        }[]
      }
      cobranza_permitida_subcomision: {
        Args: { p_escritura: boolean; p_evento_id: string; p_jugador_id: string }
        Returns: boolean
      }
      crear_evento_financiero: {
        Args: {
          p_descripcion: string | null
          p_division_ids: string[]
          p_nombre: string
          p_tipo: string
        }
        Returns: string
      }
      dependientes_menores_13_ids: { Args: never; Returns: string[] }
      deportes_del_usuario: { Args: never; Returns: string[] }
      egreso_evento_editable_por_manager: {
        Args: { p_evento_id: string }
        Returns: boolean
      }
      egreso_evento_editable_por_subcomision: {
        Args: { p_evento_id: string }
        Returns: boolean
      }
      es_menor_de_13: { Args: { p_fecha_nacimiento: string }; Returns: boolean }
      evento_financiero_es_global: {
        Args: { p_evento_id: string }
        Returns: boolean
      }
      evento_financiero_toca_mis_divisiones: {
        Args: { p_evento_id: string }
        Returns: boolean
      }
      evento_financiero_visible_subcomision: {
        Args: { p_evento_id: string }
        Returns: boolean
      }
      fichar_jugador: {
        Args: {
          p_division_id: string
          p_dni: string
          p_fecha_nacimiento: string
          p_nombre: string
          p_posicion?: string | null
        }
        Returns: {
          nuevo_fichaje_id: string
          nuevo_jugador_id: string
        }[]
      }
      guardar_mesa: {
        Args: { p_equipo: string; p_evento: string; p_jugadores: Json }
        Returns: string
      }
      get_deporte_subcomision: { Args: never; Returns: string }
      get_rol: { Args: never; Returns: string }
      get_socio_id: { Args: never; Returns: string }
      gimnasio_ahora: { Args: never; Returns: string }
      gimnasio_cancelar_por_cierre: {
        Args: { p_fecha: string; p_franja_id: string }
        Returns: {
          franja_id: string
          hora_desde: string
          hora_hasta: string
          reserva_id: string
          socio_id: string
        }[]
      }
      gimnasio_cierre_afectadas: {
        Args: { p_fecha: string; p_franja_id: string }
        Returns: {
          franja_id: string
          hora_desde: string
          hora_hasta: string
          reserva_id: string
          socio_id: string
        }[]
      }
      gimnasio_disponibilidad: {
        Args: { p_desde: string; p_hasta: string }
        Returns: {
          capacidad: number
          cerrado: boolean
          cupo_base: number
          dia_semana: number
          fecha: string
          franja_id: string
          hora_desde: string
          hora_hasta: string
          motivo_cierre: string
          ocupados: number
          ocupados_fijos: number
          profesor: string
        }[]
      }
      gimnasio_estado_franja: {
        Args: { p_fecha: string; p_franja_id: string }
        Returns: {
          capacidad: number
          cerrado: boolean
          motivo: string
        }[]
      }
      gimnasio_fallo: {
        Args: { p_codigo: string; p_extra?: Json; p_motivo: string }
        Returns: Json
      }
      gimnasio_importar_franjas: {
        Args: {
          p_aplicar: boolean
          p_filas: Json
          p_modo: string
          p_plan_hash?: string
        }
        Returns: Json
      }
      gimnasio_liberar_fijo: {
        Args: { p_turno_fijo_id: string }
        Returns: Json
      }
      gimnasio_materializar_fijos: {
        Args: {
          p_aplicar?: boolean
          p_hasta?: string
          p_turno_fijo_id?: string
        }
        Returns: Json
      }
      gimnasio_procesar_faltas: { Args: { p_aplicar?: boolean }; Returns: Json }
      gimnasio_rachas: {
        Args: never
        Returns: {
          franja_id: string
          largo: number
          primera: string
          ref_aviso: string
          socio_id: string
          ultima: string
        }[]
      }
      gimnasio_reservar: {
        Args: {
          p_fecha: string
          p_franja_id: string
          p_origen: string
          p_socio_id: string
          p_turno_fijo_id?: string
        }
        Returns: Json
      }
      gimnasio_turno_actual: { Args: { p_socio_id: string }; Returns: Json }
      importar_deuda_nuvix: { Args: { p_payload: Json }; Returns: Json }
      jugador_en_evento_financiero: {
        Args: { p_evento_id: string; p_jugador_id: string }
        Returns: boolean
      }
      mover_jugador_division: {
        Args: { p_division_destino: string; p_jugador_id: string }
        Returns: Json
      }
      pase_de_temporada: { Args: { p_temporada?: number }; Returns: Json }
      register_push_token: {
        Args: { p_plataforma: string; p_token: string }
        Returns: undefined
      }
      resumen_cobranzas_eventos: {
        Args: { p_ids: string[] }
        Returns: {
          cobrado: number
          evento_id: string
          jugadores: number
          pagados: number
        }[]
      }
      resumen_egresos_evento: {
        Args: { p_evento_id: string }
        Returns: {
          total_cobrado: number
          total_egresos: number
        }[]
      }
      tiene_acceso_deporte: { Args: { p_deporte: string }; Returns: boolean }
      tiene_acceso_division: {
        Args: { p_division_id: string }
        Returns: boolean
      }
      tutor_menores_ids: { Args: never; Returns: string[] }
      tutor_verificacion_consumir_intento: {
        Args: { p_id: string; p_max: number }
        Returns: number
      }
      unaccent: { Args: { "": string }; Returns: string }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  graphql_public: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const
