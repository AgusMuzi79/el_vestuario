-- =============================================================================
-- El Vestuario - schema baseline
--
-- Generated from the migrations of rugby_app_gestion@c35ef389c25c02aef036a6f55c0b57dfeb9674ab
-- (116 files, 20260506000000..20261203000000) applied on a LOCAL Supabase stack,
-- then dumped with `supabase db dump --local` (schema only, no rows).
--
-- Manual changes over the raw dump:
--   * The five Mercado Pago card columns of socios (card id, last four,
--     brand, retries, retry at) removed (card debit dropped); guard_socio_update()
--     no longer compares them. socios.mp_customer_id stays.
--   * tenis_config.alias_pago default neutralized to 'club.demo.tenis'.
--   * Appended at the end: the 8 storage buckets and the storage.objects
--     policies (the default dump skips the storage schema).
--
-- Not included on purpose: pg_cron jobs, Edge Function secrets and any row
-- data (catalogs, singleton config rows, users). Cron jobs and secrets are
-- registered manually per environment (see docs/SETUP_INFRA.md, Phase 3).
-- Development data lives in supabase/seed.sql.
--
-- Note: unaccent and btree_gist stay in schema public on purpose (RPCs call
-- them unqualified with search_path = public).
-- =============================================================================

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

-- Supabase grants ALL on every new public table/function/sequence to anon,
-- authenticated and service_role through default privileges. pg_dump only
-- emits the grants that exist, not the revokes relative to those defaults, so
-- the defaults are switched off while the schema is created and the explicit
-- GRANT/REVOKE statements below reproduce the exact ACLs. The default
-- privileges are restored by the ALTER DEFAULT PRIVILEGES lines at the end.
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" REVOKE ALL ON TABLES FROM "anon", "authenticated", "service_role";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" REVOKE ALL ON SEQUENCES FROM "anon", "authenticated", "service_role";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" REVOKE ALL ON FUNCTIONS FROM "anon", "authenticated", "service_role";


CREATE EXTENSION IF NOT EXISTS "pg_net" WITH SCHEMA "extensions";






COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "btree_gist" WITH SCHEMA "public";






CREATE EXTENSION IF NOT EXISTS "pg_graphql" WITH SCHEMA "graphql";






CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "unaccent" WITH SCHEMA "public";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE OR REPLACE FUNCTION "public"."_deporte_de_servicio"("p_servicio_id" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case lower(btrim(nombre))
           when 'rugby'  then 'rugby'
           when 'hockey' then 'hockey'
         end
  from servicios_opcionales
  where id = p_servicio_id
$$;


ALTER FUNCTION "public"."_deporte_de_servicio"("p_servicio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_destino_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_temporada" integer DEFAULT (EXTRACT(year FROM ("now"() AT TIME ZONE 'America/Argentina/Buenos_Aires'::"text")))::integer) RETURNS TABLE("accion" "text", "division_id" "uuid", "jugador_id" "uuid", "motivo" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_socio      socios%rowtype;
  v_rama       text;
  v_edad       int;
  v_dni_norm   text;
  v_id         uuid;
  v_jug        uuid;
  v_ramas      int;
  v_max        int;
  v_n          int;
begin
  select * into v_socio from socios where id = p_socio_id;
  if not found then
    return query select 'nada'::text, null::uuid, null::uuid, 'socio_inexistente'::text;
    return;
  end if;

  -- Ya está activo en una división activa del deporte.
  select j.id, j.division_id into v_jug, v_id
  from jugadores j
  join divisiones d on d.id = j.division_id
  where j.socio_id = p_socio_id
    and j.activo
    and d.activa
    and d.deporte = p_deporte
  order by d.nombre
  limit 1;

  if v_jug is not null then
    return query select 'nada'::text, v_id, v_jug, 'ya_asignado'::text;
    return;
  end if;

  -- Tuvo división en el deporte y quedó inactivo (baja del coordinador o del
  -- manager): no se lo vuelve a meter. Dar de baja es decisión de ellos, y un
  -- cambio de sexo/fecha o un re-alta del servicio no la revierte.
  -- También una fila inactiva sin socio con su mismo DNI (si no, el alta la
  -- reactivaría por el upsert on conflict (dni, division_id)).
  v_dni_norm := regexp_replace(coalesce(v_socio.dni, ''), '\D', '', 'g');
  if upper(coalesce(v_socio.dni, '')) like 'SD%' then
    v_dni_norm := '';
  end if;

  select j.id, j.division_id into v_jug, v_id
  from jugadores j
  join divisiones d on d.id = j.division_id
  where not j.activo
    and d.activa
    and d.deporte = p_deporte
    and (j.socio_id = p_socio_id
         or (j.socio_id is null and v_dni_norm <> ''
             and regexp_replace(j.dni, '\D', '', 'g') = v_dni_norm))
  order by j.updated_at desc
  limit 1;

  if v_jug is not null then
    return query select 'nada'::text, v_id, v_jug, 'dado_de_baja'::text;
    return;
  end if;

  -- Jugador cargado antes (fichaje / carga masiva) con su DNI y sin socio.
  -- Los DNIs sintéticos (SD...) no se usan para matchear.
  if v_dni_norm <> '' then
    select j.id, j.division_id into v_jug, v_id
    from jugadores j
    join divisiones d on d.id = j.division_id
    where j.socio_id is null
      and j.activo  -- una fila dada de baja no se reactiva al vincular
      and d.activa
      and d.deporte = p_deporte
      and regexp_replace(j.dni, '\D', '', 'g') = v_dni_norm
    order by j.updated_at desc
    limit 1;

    if v_jug is not null then
      return query select 'vincular'::text, v_id, v_jug, 'vinculado_por_dni'::text;
      return;
    end if;
  end if;

  if v_socio.fecha_nacimiento is null then
    return query select 'nada'::text, null::uuid, null::uuid, 'sin_fecha_nacimiento'::text;
    return;
  end if;

  v_edad := p_temporada - extract(year from v_socio.fecha_nacimiento)::int;
  v_rama := case v_socio.sexo when 'F' then 'damas' when 'M' then 'caballeros' end;

  -- Candidatas por rango.
  if v_rama is not null then
    select d.id into v_id
    from divisiones d
    where d.activa
      and d.deporte = p_deporte
      and d.rama = v_rama
      and d.edad_min is not null
      and v_edad between d.edad_min and d.edad_max
    order by case when d.linea = 'A' then 1 when d.linea is null then 2 else 3 end, d.nombre
    limit 1;
  else
    select count(distinct coalesce(d.rama, '-')) into v_ramas
    from divisiones d
    where d.activa
      and d.deporte = p_deporte
      and d.rama is distinct from 'mixto'
      and d.edad_min is not null
      and v_edad between d.edad_min and d.edad_max;

    if v_ramas > 1 then
      return query select 'nada'::text, null::uuid, null::uuid, 'sexo_desconocido'::text;
      return;
    end if;

    select d.id into v_id
    from divisiones d
    where d.activa
      and d.deporte = p_deporte
      and d.rama is distinct from 'mixto'
      and d.edad_min is not null
      and v_edad between d.edad_min and d.edad_max
    order by case when d.linea = 'A' then 1 when d.linea is null then 2 else 3 end, d.nombre
    limit 1;
  end if;

  if v_id is not null then
    return query select 'alta'::text, v_id, null::uuid, 'por_rango'::text;
    return;
  end if;

  -- Sin rango que lo contenga: ¿supera todos los rangos? -> división de adultos.
  select coalesce(
           (select max(d.edad_max) from divisiones d
             where d.activa and d.deporte = p_deporte and d.edad_min is not null
               and v_rama is not null and d.rama = v_rama),
           (select max(d.edad_max) from divisiones d
             where d.activa and d.deporte = p_deporte and d.edad_min is not null
               and d.rama is distinct from 'mixto')
         )
    into v_max;

  if v_max is null or v_edad <= v_max then
    return query select 'nada'::text, null::uuid, null::uuid, 'sin_destino'::text;
    return;
  end if;

  select count(*), min(d.id::text)::uuid into v_n, v_id
  from divisiones d
  where d.activa
    and d.deporte = p_deporte
    and d.recibe_adultos
    and d.rama is distinct from 'mixto'
    and (v_rama is null or d.rama = v_rama);

  if v_n = 0 then
    return query select 'nada'::text, null::uuid, null::uuid, 'sin_division_adultos'::text;
  elsif v_n > 1 then
    return query select 'nada'::text, null::uuid, null::uuid,
      (case when v_rama is null then 'sexo_desconocido' else 'adultos_ambiguo' end)::text;
  else
    return query select 'alta'::text, v_id, null::uuid, 'adulto'::text;
  end if;
end;
$$;


ALTER FUNCTION "public"."_destino_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_temporada" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_division_automatica_activa"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select activa from division_automatica_config where id), false)
$$;


ALTER FUNCTION "public"."_division_automatica_activa"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid", "p_reset_fichado" boolean) RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_origen  jugadores%rowtype;
  v_destino uuid;
begin
  select * into v_origen from jugadores where id = p_jugador_id for update;

  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  -- Fila de origen ya inactiva: no hay nada que mover.
  if not v_origen.activo then
    return null;
  end if;

  if v_origen.division_id = p_division_destino then
    return v_origen.id;
  end if;

  update jugadores set activo = false where id = v_origen.id;

  -- Upsert sobre unique (dni, division_id): reactiva la fila existente en
  -- destino (completando datos faltantes) o crea una nueva. Si la fila de
  -- destino ya estaba activa se respeta su estado de fichaje.
  insert into jugadores (
    nombre_completo, dni, fecha_nacimiento, division_id, activo,
    socio_id, posicion, fichado_temporada_actual
  )
  values (
    v_origen.nombre_completo, v_origen.dni, v_origen.fecha_nacimiento,
    p_division_destino, true,
    v_origen.socio_id, v_origen.posicion,
    case when p_reset_fichado then false else v_origen.fichado_temporada_actual end
  )
  on conflict (dni, division_id) do update set
    fichado_temporada_actual = case
      when jugadores.activo then jugadores.fichado_temporada_actual
      else excluded.fichado_temporada_actual
    end,
    activo           = true,
    socio_id         = coalesce(jugadores.socio_id, excluded.socio_id),
    -- La fecha de la fila activa de origen manda: si la fila vieja de destino
    -- tuviera otra (dato corregido después), el pase volvería a moverlo.
    fecha_nacimiento = coalesce(excluded.fecha_nacimiento, jugadores.fecha_nacimiento),
    nombre_completo  = coalesce(nullif(jugadores.nombre_completo, ''), excluded.nombre_completo),
    posicion         = coalesce(jugadores.posicion, excluded.posicion)
  returning id into v_destino;

  return v_destino;
end;
$$;


ALTER FUNCTION "public"."_mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid", "p_reset_fichado" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."agenda_socio"("p_desde" "date" DEFAULT CURRENT_DATE, "p_hasta" "date" DEFAULT (CURRENT_DATE + 60)) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_socio_id   uuid := get_socio_id();
  v_desde      date := coalesce(p_desde, current_date);
  v_hasta      date := least(coalesce(p_hasta, current_date + 60), coalesce(p_desde, current_date) + 120);
  v_gimnasio   boolean;
  v_divisiones jsonb;
  v_eventos    jsonb;
BEGIN
  IF v_socio_id IS NULL THEN
    RETURN jsonb_build_object('tiene_gimnasio', false, 'divisiones', '[]'::jsonb, 'eventos', '[]'::jsonb);
  END IF;

  SELECT
    EXISTS (
      SELECT 1 FROM socios s
      JOIN categorias_socio cs ON cs.id = s.categoria_id
      WHERE s.id = v_socio_id AND cs.nombre = 'Cliente Gimnasio'
    )
    OR EXISTS (
      SELECT 1 FROM socio_servicios ss
      JOIN servicios_opcionales so ON so.id = ss.servicio_id
      WHERE ss.socio_id = v_socio_id AND so.activo AND so.nombre ILIKE '%gimnasio%'
    )
  INTO v_gimnasio;

  WITH mis_divisiones AS (
    SELECT DISTINCT d.id, d.nombre, d.deporte
    FROM jugadores j
    JOIN divisiones d ON d.id = j.division_id
    WHERE j.socio_id = v_socio_id AND j.activo AND d.activa
      AND socio_habilitado_deporte(v_socio_id, d.deporte)
  )
  SELECT
    coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre, 'deporte', deporte) ORDER BY nombre)
              FROM mis_divisiones), '[]'::jsonb),
    coalesce((SELECT jsonb_agg(jsonb_build_object(
                'id', e.id, 'tipo', e.tipo, 'titulo', e.titulo, 'fecha', e.fecha, 'hora', e.hora,
                'lugar', e.lugar, 'rival', e.rival, 'modalidad', e.modalidad, 'division_id', e.division_id)
                ORDER BY e.fecha, e.hora NULLS LAST, e.id)
              FROM eventos e
              WHERE e.division_id IN (SELECT id FROM mis_divisiones)
                AND NOT e.cancelado
                AND e.fecha BETWEEN v_desde AND v_hasta), '[]'::jsonb)
  INTO v_divisiones, v_eventos;

  RETURN jsonb_build_object('tiene_gimnasio', v_gimnasio, 'divisiones', v_divisiones, 'eventos', v_eventos);
END;
$$;


ALTER FUNCTION "public"."agenda_socio"("p_desde" "date", "p_hasta" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."asignar_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_aplicar" boolean DEFAULT true, "p_temporada" integer DEFAULT NULL::integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_temporada int := coalesce(
    p_temporada,
    extract(year from (now() at time zone 'America/Argentina/Buenos_Aires'))::int
  );
  v_dest     record;
  v_jugador  uuid;
  v_aplicado boolean := false;
begin
  select * into v_dest
  from _destino_division_por_servicio(p_socio_id, p_deporte, v_temporada);

  v_jugador := v_dest.jugador_id;

  if p_aplicar and v_dest.accion = 'vincular' then
    update jugadores
       set socio_id = p_socio_id,
           activo   = true
     where id = v_dest.jugador_id
       and socio_id is null;
    v_aplicado := found;

  elsif p_aplicar and v_dest.accion = 'alta' then
    insert into jugadores (
      nombre_completo, dni, fecha_nacimiento, division_id, activo,
      socio_id, fichado_temporada_actual
    )
    select
      coalesce(nullif(btrim(p.nombre), ''), s.dni),
      s.dni, s.fecha_nacimiento, v_dest.division_id, true,
      s.id, false
    from socios s
    left join profiles p on p.id = s.profile_id
    where s.id = p_socio_id
    on conflict (dni, division_id) do update set
      activo   = true,
      socio_id = coalesce(jugadores.socio_id, excluded.socio_id)
    returning id into v_jugador;
    v_aplicado := v_jugador is not null;
  end if;

  return jsonb_build_object(
    'socio_id',    p_socio_id,
    'deporte',     p_deporte,
    'accion',      v_dest.accion,
    'motivo',      v_dest.motivo,
    'division',    (select nombre from divisiones where id = v_dest.division_id),
    'division_id', v_dest.division_id,
    'jugador_id',  v_jugador,
    'aplicado',    v_aplicado
  );
end;
$$;


ALTER FUNCTION "public"."asignar_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_aplicar" boolean, "p_temporada" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."asignar_divisiones_pendientes"("p_aplicar" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_temporada int := extract(year from (now() at time zone 'America/Argentina/Buenos_Aires'))::int;
  r           record;
  v_res       jsonb;
  v_totales   jsonb := '{}'::jsonb;
  v_por_div   jsonb := '{}'::jsonb;
  v_detalle   jsonb := '[]'::jsonb;
  v_accion    text;
  v_motivo    text;
begin
  for r in
    select distinct ss.socio_id, _deporte_de_servicio(ss.servicio_id) as deporte
    from socio_servicios ss
    where _deporte_de_servicio(ss.servicio_id) is not null
    order by 2, 1
  loop
    begin
      v_res := asignar_division_por_servicio(r.socio_id, r.deporte, p_aplicar, v_temporada);
    exception when others then
      v_res := jsonb_build_object(
        'socio_id', r.socio_id, 'deporte', r.deporte,
        'accion', 'error', 'motivo', sqlerrm, 'division', null
      );
    end;

    v_accion := v_res->>'accion';
    v_motivo := v_res->>'motivo';

    v_totales := jsonb_set(
      v_totales, array[v_accion],
      coalesce(v_totales->v_accion, '{}'::jsonb)
        || jsonb_build_object(v_motivo, coalesce((v_totales->v_accion->>v_motivo)::int, 0) + 1)
    );

    if v_accion in ('alta', 'vincular') and v_res->>'division' is not null then
      v_por_div := v_por_div || jsonb_build_object(
        v_res->>'division', coalesce((v_por_div->>(v_res->>'division'))::int, 0) + 1
      );
    end if;

    if v_motivo is distinct from 'ya_asignado' and jsonb_array_length(v_detalle) < 500 then
      v_detalle := v_detalle || jsonb_build_object(
        'socio_id', r.socio_id,
        'deporte',  r.deporte,
        'accion',   v_accion,
        'motivo',   v_motivo,
        'division', v_res->>'division'
      );
    end if;
  end loop;

  return jsonb_build_object(
    'temporada',    v_temporada,
    'aplicado',     p_aplicar,
    'totales',      v_totales,
    'por_division', v_por_div,
    'detalle',      v_detalle
  );
end;
$$;


ALTER FUNCTION "public"."asignar_divisiones_pendientes"("p_aplicar" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."buscar_socios_por_nombre"("q" "text") RETURNS TABLE("id" "uuid", "nombre" "text")
    LANGUAGE "sql" STABLE
    AS $$
  select s.id, p.nombre
  from socios s
  join profiles p on p.id = s.profile_id
  where q is not null and trim(q) <> ''
    -- cada palabra de la búsqueda tiene que aparecer en el nombre, en
    -- cualquier orden y posición, sin importar mayúsculas/tildes
    and not exists (
      select 1
      from unnest(string_to_array(trim(regexp_replace(q, '\s+', ' ', 'g')), ' ')) as palabra
      where palabra <> '' and unaccent(p.nombre) not ilike '%' || unaccent(palabra) || '%'
    )
  order by p.nombre
  limit 10
$$;


ALTER FUNCTION "public"."buscar_socios_por_nombre"("q" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cobranza_permitida_subcomision"("p_evento_id" "uuid", "p_jugador_id" "uuid", "p_escritura" boolean) RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT evento_financiero_visible_subcomision(p_evento_id)
     AND (NOT p_escritura OR EXISTS (
           SELECT 1 FROM eventos_financieros ef
           WHERE ef.id = p_evento_id AND ef.estado = 'activo'))
     AND jugador_en_evento_financiero(p_evento_id, p_jugador_id)
     AND coalesce(tiene_acceso_deporte((
           SELECT d.deporte FROM jugadores j JOIN divisiones d ON d.id = j.division_id
           WHERE j.id = p_jugador_id)), false)
$$;


ALTER FUNCTION "public"."cobranza_permitida_subcomision"("p_evento_id" "uuid", "p_jugador_id" "uuid", "p_escritura" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."consumir_paso_totp"("p_socio_id" "uuid", "p_paso" bigint) RETURNS boolean
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  WITH consumido AS (
    UPDATE socios_secrets
       SET ultimo_paso_usado = p_paso
     WHERE socio_id = p_socio_id
       AND (ultimo_paso_usado IS NULL OR ultimo_paso_usado < p_paso)
    RETURNING 1
  )
  SELECT EXISTS (SELECT 1 FROM consumido);
$$;


ALTER FUNCTION "public"."consumir_paso_totp"("p_socio_id" "uuid", "p_paso" bigint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."crear_evento_financiero"("p_nombre" "text", "p_tipo" "text", "p_descripcion" "text", "p_division_ids" "uuid"[]) RETURNS "uuid"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_id  uuid := gen_random_uuid();
  v_ids uuid[];
BEGIN
  IF p_nombre IS NULL OR btrim(p_nombre) = '' THEN
    RAISE EXCEPTION 'El nombre del evento es obligatorio';
  END IF;

  -- sin nulos ni duplicados, respetando el orden elegido
  SELECT coalesce(array_agg(x.id ORDER BY x.ord), '{}')
  INTO v_ids
  FROM (
    SELECT u.id, min(u.ord) AS ord
    FROM unnest(coalesce(p_division_ids, '{}'::uuid[])) WITH ORDINALITY AS u(id, ord)
    WHERE u.id IS NOT NULL
    GROUP BY u.id
  ) x;

  IF p_tipo IN ('viaje', 'tercer_tiempo') AND cardinality(v_ids) = 0 THEN
    RAISE EXCEPTION 'Los viajes y tercer tiempos necesitan al menos una división';
  END IF;

  -- sin RETURNING: la fila se valida con la policy de INSERT del rol; el
  -- trigger sync_eventos_financieros_division agrega la primera división
  INSERT INTO eventos_financieros (id, tipo, nombre, descripcion, division_id, creado_por)
  VALUES (v_id, p_tipo, btrim(p_nombre), nullif(btrim(coalesce(p_descripcion, '')), ''),
          v_ids[1], auth.uid());

  -- resto de las divisiones: cada fila pasa la policy de INSERT de la tabla
  IF cardinality(v_ids) > 1 THEN
    INSERT INTO eventos_financieros_divisiones (evento_financiero_id, division_id)
    SELECT v_id, d FROM unnest(v_ids[2:]) AS d;
  END IF;

  RETURN v_id;
END;
$$;


ALTER FUNCTION "public"."crear_evento_financiero"("p_nombre" "text", "p_tipo" "text", "p_descripcion" "text", "p_division_ids" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."dependientes_menores_13_ids"() RETURNS SETOF "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT id FROM socios
  WHERE cabecera_id = get_socio_id()
    AND es_menor_de_13(fecha_nacimiento)
$$;


ALTER FUNCTION "public"."dependientes_menores_13_ids"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."deportes_del_usuario"() RETURNS "text"[]
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT coalesce(array_agg(DISTINCT d.deporte ORDER BY d.deporte), '{}')
  FROM profiles p
  JOIN divisiones d ON d.id = ANY (p.divisiones)
  WHERE p.id = auth.uid()
$$;


ALTER FUNCTION "public"."deportes_del_usuario"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."egreso_evento_editable_por_manager"("p_evento_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM eventos_financieros ef
    WHERE ef.id = p_evento_id
      AND ef.tipo IN ('viaje', 'tercer_tiempo')
      AND ef.estado = 'activo'
      AND (
        ef.creado_por = auth.uid()
        OR evento_financiero_toca_mis_divisiones(ef.id)
      )
  )
$$;


ALTER FUNCTION "public"."egreso_evento_editable_por_manager"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."egreso_evento_editable_por_subcomision"("p_evento_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT evento_financiero_visible_subcomision(p_evento_id)
     AND EXISTS (
       SELECT 1 FROM eventos_financieros ef
       WHERE ef.id = p_evento_id AND ef.estado = 'activo'
     )
$$;


ALTER FUNCTION "public"."egreso_evento_editable_por_subcomision"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."es_canchero"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select es_gestor_tenis() or exists (
    select 1 from profiles p
    where p.id = auth.uid()
      and p.activo
      and (p.rol = 'canchero' or 'canchero' = any (coalesce(p.roles, '{}')))
  )
$$;


ALTER FUNCTION "public"."es_canchero"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."es_gestor_tenis"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (
    select 1 from profiles p
    where p.id = auth.uid()
      and p.activo
      and (
        p.rol = 'admin' or 'admin' = any (coalesce(p.roles, '{}'))
        or ((p.rol = 'subcomision' or 'subcomision' = any (coalesce(p.roles, '{}')))
            and p.deporte = 'tenis')
      )
  )
$$;


ALTER FUNCTION "public"."es_gestor_tenis"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."es_menor_de_13"("p_fecha_nacimiento" "date") RETURNS boolean
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  SELECT p_fecha_nacimiento IS NOT NULL
     AND p_fecha_nacimiento > (CURRENT_DATE - INTERVAL '13 years')
$$;


ALTER FUNCTION "public"."es_menor_de_13"("p_fecha_nacimiento" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."evento_financiero_es_global"("p_evento_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM eventos_financieros ef
    WHERE ef.id = p_evento_id
      AND ef.division_id IS NULL
      AND NOT EXISTS (
        SELECT 1 FROM eventos_financieros_divisiones efd
        WHERE efd.evento_financiero_id = ef.id
      )
  )
$$;


ALTER FUNCTION "public"."evento_financiero_es_global"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."evento_financiero_toca_mis_divisiones"("p_evento_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM eventos_financieros_divisiones efd
    JOIN profiles p ON p.id = auth.uid()
    WHERE efd.evento_financiero_id = p_evento_id
      AND efd.division_id = ANY (p.divisiones)
  )
$$;


ALTER FUNCTION "public"."evento_financiero_toca_mis_divisiones"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."evento_financiero_visible_subcomision"("p_evento_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM eventos_financieros ef
    WHERE ef.id = p_evento_id
      AND ef.tipo = 'recaudacion'
      AND (
        ef.creado_por = auth.uid()
        OR EXISTS (
          SELECT 1
          FROM eventos_financieros_divisiones efd
          JOIN divisiones d ON d.id = efd.division_id
          WHERE efd.evento_financiero_id = ef.id
            AND coalesce(tiene_acceso_deporte(d.deporte), false)
        )
        OR (
          ef.division_id IS NOT NULL
          AND coalesce(tiene_acceso_deporte((SELECT deporte FROM divisiones WHERE id = ef.division_id)), false)
        )
        OR (
          evento_financiero_es_global(ef.id)
          AND coalesce(tiene_acceso_deporte((SELECT p.deporte FROM profiles p WHERE p.id = ef.creado_por)), false)
        )
      )
  )
$$;


ALTER FUNCTION "public"."evento_financiero_visible_subcomision"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."eventos_rearmar_recordatorio"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
BEGIN
  IF NEW.fecha IS DISTINCT FROM OLD.fecha OR NEW.hora IS DISTINCT FROM OLD.hora THEN
    NEW.recordatorio_enviado_at := NULL;
  END IF;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."eventos_rearmar_recordatorio"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."fichar_jugador"("p_nombre" "text", "p_dni" "text", "p_fecha_nacimiento" "date", "p_division_id" "uuid", "p_posicion" "text" DEFAULT NULL::"text") RETURNS TABLE("nuevo_jugador_id" "uuid", "nuevo_fichaje_id" "uuid")
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_nombre    text := btrim(coalesce(p_nombre, ''));
  v_dni       text := btrim(coalesce(p_dni, ''));
  v_jugador   uuid := gen_random_uuid();
  v_fichaje   uuid := gen_random_uuid();
  v_socios    uuid[];
  v_socio_id  uuid;
BEGIN
  IF v_nombre = '' THEN
    RAISE EXCEPTION 'Ingresá el nombre completo.' USING ERRCODE = '22023';
  END IF;
  IF v_dni = '' THEN
    RAISE EXCEPTION 'Ingresá el DNI.' USING ERRCODE = '22023';
  END IF;
  IF p_fecha_nacimiento IS NULL THEN
    RAISE EXCEPTION 'Seleccioná la fecha de nacimiento.' USING ERRCODE = '22023';
  END IF;
  IF p_division_id IS NULL THEN
    RAISE EXCEPTION 'Elegí la división.' USING ERRCODE = '22023';
  END IF;

  -- Vínculo con socio por DNI (con la RLS de quien llama, como hacía la app).
  SELECT array_agg(s.id) INTO v_socios
  FROM (SELECT id FROM socios WHERE dni = v_dni LIMIT 2) s;
  IF cardinality(v_socios) = 1 THEN
    v_socio_id := v_socios[1];
  END IF;

  -- Sin RETURNING: cada fila se valida con la policy de INSERT del rol.
  INSERT INTO jugadores (id, nombre_completo, dni, fecha_nacimiento, division_id, posicion, socio_id)
  VALUES (v_jugador, v_nombre, v_dni, p_fecha_nacimiento, p_division_id,
          nullif(btrim(coalesce(p_posicion, '')), ''), v_socio_id);

  INSERT INTO fichajes (id, jugador_id, registrado_por)
  VALUES (v_fichaje, v_jugador, auth.uid());

  RETURN QUERY SELECT v_jugador, v_fichaje;
END;
$$;


ALTER FUNCTION "public"."fichar_jugador"("p_nombre" "text", "p_dni" "text", "p_fecha_nacimiento" "date", "p_division_id" "uuid", "p_posicion" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_deporte_subcomision"() RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  SELECT deporte FROM profiles WHERE id = auth.uid()
$$;


ALTER FUNCTION "public"."get_deporte_subcomision"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_rol"() RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  select rol from profiles where id = auth.uid()
$$;


ALTER FUNCTION "public"."get_rol"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_socio_id"() RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  SELECT id FROM socios WHERE profile_id = auth.uid()
$$;


ALTER FUNCTION "public"."get_socio_id"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_ahora"() RETURNS timestamp without time zone
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  select (now() at time zone 'utc') - interval '3 hours'
$$;


ALTER FUNCTION "public"."gimnasio_ahora"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_cancelar_por_cierre"("p_fecha" "date", "p_franja_id" "uuid") RETURNS TABLE("reserva_id" "uuid", "socio_id" "uuid", "franja_id" "uuid", "hora_desde" time without time zone, "hora_hasta" time without time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
#variable_conflict use_column
begin
  perform 1
  from gimnasio_franjas f
  where f.id in (select a.franja_id from gimnasio_cierre_afectadas(p_fecha, p_franja_id) a)
  order by f.id
  for update;

  return query
  with cancelada as (
    update gimnasio_reservas r
       set estado = 'cancelada'
     where r.estado = 'reservada'
       and r.id in (select a.reserva_id from gimnasio_cierre_afectadas(p_fecha, p_franja_id) a)
    returning r.id, r.socio_id, r.franja_id
  )
  select c.id, c.socio_id, c.franja_id, f.hora_desde, f.hora_hasta
  from cancelada c
  join gimnasio_franjas f on f.id = c.franja_id
  order by f.hora_desde, c.id;
end;
$$;


ALTER FUNCTION "public"."gimnasio_cancelar_por_cierre"("p_fecha" "date", "p_franja_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_cierre_afectadas"("p_fecha" "date", "p_franja_id" "uuid") RETURNS TABLE("reserva_id" "uuid", "socio_id" "uuid", "franja_id" "uuid", "hora_desde" time without time zone, "hora_hasta" time without time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select r.id, r.socio_id, r.franja_id, f.hora_desde, f.hora_hasta
  from gimnasio_reservas r
  join gimnasio_franjas f on f.id = r.franja_id
  where r.fecha = p_fecha
    and r.estado = 'reservada'
    and (p_fecha + f.hora_desde) > gimnasio_ahora()
    and case
      when p_franja_id is not null then r.franja_id = p_franja_id
      else not exists (
        select 1 from gimnasio_franjas_excepciones x
        where x.fecha = p_fecha and x.franja_id = r.franja_id
      )
    end
  order by f.hora_desde, r.created_at
$$;


ALTER FUNCTION "public"."gimnasio_cierre_afectadas"("p_fecha" "date", "p_franja_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_config_faltas_desde"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if tg_op = 'INSERT' then
    if new.faltas_activas and new.faltas_activas_desde is null then
      new.faltas_activas_desde := gimnasio_ahora();
    end if;
  elsif new.faltas_activas and not old.faltas_activas then
    new.faltas_activas_desde := gimnasio_ahora();
  else
    new.faltas_activas_desde := old.faltas_activas_desde;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."gimnasio_config_faltas_desde"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_disponibilidad"("p_desde" "date", "p_hasta" "date") RETURNS TABLE("franja_id" "uuid", "fecha" "date", "dia_semana" smallint, "hora_desde" time without time zone, "hora_hasta" time without time zone, "cupo_base" integer, "capacidad" integer, "ocupados" integer, "ocupados_fijos" integer, "cerrado" boolean, "motivo_cierre" "text", "profesor" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    f.id,
    d.fecha,
    f.dia_semana,
    f.hora_desde,
    f.hora_hasta,
    f.cupo,
    e.capacidad,
    coalesce(r.ocupados, 0),
    coalesce(r.fijos, 0),
    e.cerrado,
    e.motivo,
    f.profesor
  from (
    select p_desde + i as fecha
    from generate_series(0, least(p_hasta - p_desde, 30)) as i
  ) d
  join gimnasio_franjas f
    on f.activa and f.dia_semana = extract(isodow from d.fecha)::int
  cross join lateral gimnasio_estado_franja(f.id, d.fecha) e
  left join lateral (
    select
      count(*)::int as ocupados,
      (count(*) filter (where rr.origen = 'fijo'))::int as fijos
    from gimnasio_reservas rr
    where rr.franja_id = f.id and rr.fecha = d.fecha and rr.estado <> 'cancelada'
  ) r on true
  order by d.fecha, f.hora_desde
$$;


ALTER FUNCTION "public"."gimnasio_disponibilidad"("p_desde" "date", "p_hasta" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_estado_franja"("p_franja_id" "uuid", "p_fecha" "date") RETURNS TABLE("cerrado" boolean, "capacidad" integer, "motivo" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    c.cerrado,
    coalesce(case when e.id is not null then e.cupo_override else g.cupo_override end, f.cupo),
    case when c.cerrado then case when e.id is not null then e.motivo else g.motivo end end
  from gimnasio_franjas f
  left join lateral (
    select x.id, x.cerrado, x.cupo_override, x.motivo
    from gimnasio_franjas_excepciones x
    where x.fecha = p_fecha and x.franja_id = f.id
  ) e on true
  left join lateral (
    select x.id, x.cerrado, x.cupo_override, x.motivo
    from gimnasio_franjas_excepciones x
    where x.fecha = p_fecha and x.franja_id is null
  ) g on true
  cross join lateral (
    select case when e.id is not null then e.cerrado else coalesce(g.cerrado, false) end as cerrado
  ) c
  where f.id = p_franja_id
$$;


ALTER FUNCTION "public"."gimnasio_estado_franja"("p_franja_id" "uuid", "p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_fallo"("p_codigo" "text", "p_motivo" "text", "p_extra" "jsonb" DEFAULT '{}'::"jsonb") RETURNS "jsonb"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('ok', false, 'codigo', p_codigo, 'motivo', p_motivo) || coalesce(p_extra, '{}'::jsonb)
$$;


ALTER FUNCTION "public"."gimnasio_fallo"("p_codigo" "text", "p_motivo" "text", "p_extra" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_importar_franjas"("p_filas" "jsonb", "p_modo" "text", "p_aplicar" boolean, "p_plan_hash" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare
  c_max_filas  constant integer := 300;
  c_cupo_max   constant integer := 500;
  c_prof_max   constant integer := 80;
  c_lock_key   constant bigint  := 7261006001;
  c_dias       constant text[]  := array['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

  v_el          jsonb;
  v_fila        integer;
  v_ok          boolean;
  v_num         numeric;
  v_raw         jsonb;
  v_dia         integer;
  v_desde       time;
  v_hasta       time;
  v_cupo        integer;
  v_prof        text;

  v_errores     jsonb := '[]'::jsonb;
  v_nuevos      jsonb;
  v_validas     jsonb := '[]'::jsonb;

  v_crear       jsonb;
  v_actualizar  jsonb;
  v_desactivar  jsonb;
  v_upd         jsonb;
  v_des_ids     uuid[];
  v_total       integer;
  v_n_crear     integer;
  v_n_upd       integer;
  v_n_des       integer;
  v_res_fut     integer;
  v_fijos       integer;
  v_hash        text;
begin
  if p_modo is null or p_modo not in ('agregar', 'reemplazar') then
    return gimnasio_fallo('modo_invalido', 'El modo debe ser "agregar" o "reemplazar".');
  end if;
  if p_aplicar is null then
    return gimnasio_fallo('parametros', 'Indicá si se aplica o es una vista previa.');
  end if;
  if p_filas is null or jsonb_typeof(p_filas) <> 'array' then
    return gimnasio_fallo('parametros', 'El calendario debe ser una lista de filas.');
  end if;
  if jsonb_array_length(p_filas) = 0 then
    return gimnasio_fallo('sin_filas', 'El calendario no tiene filas.');
  end if;
  if jsonb_array_length(p_filas) > c_max_filas then
    return gimnasio_fallo(
      'demasiadas_filas',
      'El calendario no puede tener más de ' || c_max_filas || ' filas.',
      jsonb_build_object('max_filas', c_max_filas)
    );
  end if;

  if p_aplicar then
    perform pg_advisory_xact_lock(c_lock_key);
    perform 1 from gimnasio_franjas order by id for update;
  end if;

  -- 1) Validación fila por fila: se acumulan todos los errores, no sólo el primero.
  for v_el, v_fila in
    select e.value, e.ordinality::integer from jsonb_array_elements(p_filas) with ordinality as e
  loop
    if jsonb_typeof(v_el) <> 'object' then
      v_errores := v_errores || jsonb_build_object('fila', v_fila, 'motivo', 'La fila no es válida.');
      continue;
    end if;
    v_ok := true;

    v_dia := null;
    if jsonb_typeof(v_el -> 'dia_semana') = 'number' then
      v_num := (v_el ->> 'dia_semana')::numeric;
      if v_num = trunc(v_num) and v_num between 1 and 7 then v_dia := v_num::integer; end if;
    end if;
    if v_dia is null then
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'El día debe ser de 1 (lunes) a 7 (domingo).');
    end if;

    v_desde := null;
    if jsonb_typeof(v_el -> 'hora_desde') = 'string'
       and (v_el ->> 'hora_desde') ~ '^([01][0-9]|2[0-3]):[0-5][0-9](:00)?$' then
      v_desde := (v_el ->> 'hora_desde')::time;
    end if;
    if v_desde is null then
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'La hora de inicio debe tener formato HH:MM.');
    end if;

    v_hasta := null;
    if jsonb_typeof(v_el -> 'hora_hasta') = 'string'
       and (v_el ->> 'hora_hasta') ~ '^([01][0-9]|2[0-3]):[0-5][0-9](:00)?$' then
      v_hasta := (v_el ->> 'hora_hasta')::time;
    end if;
    if v_hasta is null then
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'La hora de fin debe tener formato HH:MM.');
    end if;

    if v_desde is not null and v_hasta is not null and v_hasta <= v_desde then
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'La hora de inicio debe ser anterior a la de fin.');
    end if;

    v_cupo := null;
    if jsonb_typeof(v_el -> 'cupo') = 'number' then
      v_num := (v_el ->> 'cupo')::numeric;
      if v_num = trunc(v_num) and v_num between 1 and c_cupo_max then v_cupo := v_num::integer; end if;
    end if;
    if v_cupo is null then
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'El cupo debe ser un número entero entre 1 y ' || c_cupo_max || '.');
    end if;

    v_prof := null;
    v_raw := v_el -> 'profesor';
    if v_raw is null or jsonb_typeof(v_raw) = 'null' then
      v_prof := null;
    elsif jsonb_typeof(v_raw) = 'string' then
      v_prof := nullif(btrim(v_raw #>> '{}', E' \t\r\n'), '');
      if v_prof is not null and char_length(v_prof) > c_prof_max then
        v_ok := false;
        v_errores := v_errores || jsonb_build_object(
          'fila', v_fila, 'motivo', 'El profesor no puede superar ' || c_prof_max || ' caracteres.');
      end if;
    else
      v_ok := false;
      v_errores := v_errores || jsonb_build_object(
        'fila', v_fila, 'motivo', 'El profesor debe ser un texto.');
    end if;

    if v_ok then
      v_validas := v_validas || jsonb_build_object(
        'fila', v_fila, 'dia', v_dia, 'desde', v_desde::text, 'hasta', v_hasta::text,
        'cupo', v_cupo, 'profesor', v_prof);
    end if;
  end loop;

  -- 2) Filas repetidas dentro del archivo (misma franja exacta): se reporta cada repetida
  --    contra la primera aparición.
  select coalesce(jsonb_agg(jsonb_build_object(
           'fila', t.fila,
           'motivo', 'Repite la franja de la fila ' || t.primera || ' (' || c_dias[t.dia] || ' ' ||
                     to_char(t.desde, 'HH24:MI') || '–' || to_char(t.hasta, 'HH24:MI') || ').')
         ), '[]'::jsonb)
    into v_nuevos
  from (
    select x.fila, x.dia, x.desde, x.hasta,
           min(x.fila) over (partition by x.dia, x.desde, x.hasta) as primera
    from jsonb_to_recordset(v_validas)
         as x(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
  ) t
  where t.fila <> t.primera;
  v_errores := v_errores || v_nuevos;

  -- 3) Franjas del archivo que se solapan entre sí (las idénticas ya se reportaron arriba).
  select coalesce(jsonb_agg(jsonb_build_object(
           'fila', b.fila,
           'motivo', 'Se solapa con la fila ' || a.fila || ' (' || c_dias[a.dia] || ' ' ||
                     to_char(a.desde, 'HH24:MI') || '–' || to_char(a.hasta, 'HH24:MI') || ').')
         ), '[]'::jsonb)
    into v_nuevos
  from jsonb_to_recordset(v_validas)
         as a(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
  join jsonb_to_recordset(v_validas)
         as b(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
    on a.dia = b.dia and a.fila < b.fila
   and a.desde < b.hasta and a.hasta > b.desde
   and not (a.desde = b.desde and a.hasta = b.hasta);
  v_errores := v_errores || v_nuevos;

  -- 4) Filas que se solapan con una franja que SIGUE activa. En 'agregar' siguen activas las
  --    existentes que el archivo no menciona (coincidencia exacta); en 'reemplazar' ninguna.
  if p_modo = 'agregar' then
    select coalesce(jsonb_agg(jsonb_build_object(
             'fila', v.fila,
             'motivo', 'Se solapa con la franja existente ' || c_dias[f.dia_semana] || ' ' ||
                       to_char(f.hora_desde, 'HH24:MI') || '–' || to_char(f.hora_hasta, 'HH24:MI') ||
                       ', que no está en el archivo.')
           ), '[]'::jsonb)
      into v_nuevos
    from jsonb_to_recordset(v_validas)
           as v(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
    join gimnasio_franjas f
      on f.activa and f.dia_semana = v.dia
     and f.hora_desde < v.hasta and f.hora_hasta > v.desde
    where not exists (
      select 1
      from jsonb_to_recordset(v_validas)
             as w(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
      where w.dia = f.dia_semana and w.desde = f.hora_desde and w.hasta = f.hora_hasta
    );
    v_errores := v_errores || v_nuevos;
  end if;

  if jsonb_array_length(v_errores) > 0 then
    return gimnasio_fallo(
      'errores', 'El calendario tiene errores; no se importó nada.',
      jsonb_build_object('errores', (
        select jsonb_agg(t.e order by (t.e ->> 'fila')::integer, t.n)
        from jsonb_array_elements(v_errores) with ordinality as t(e, n)
      ))
    );
  end if;

  -- 5) Plan: qué se crea, qué se actualiza (incluye reactivar), qué se desactiva.
  with v as (
    select * from jsonb_to_recordset(v_validas)
      as x(fila integer, dia integer, desde time, hasta time, cupo integer, profesor text)
  ), m as (
    -- Si hubiera dos franjas con el mismo horario (una inactiva), se prefiere la activa y la más nueva.
    select distinct on (v.fila) v.fila, f.id, f.activa, f.cupo as cupo_antes, f.profesor as profesor_antes
    from v
    join gimnasio_franjas f
      on f.dia_semana = v.dia and f.hora_desde = v.desde and f.hora_hasta = v.hasta
    order by v.fila, f.activa desc, f.created_at desc, f.id
  ), nuevas as (
    select v.* from v where not exists (select 1 from m where m.fila = v.fila)
  ), cambian as (
    select v.fila, v.dia, v.desde, v.hasta, v.cupo, v.profesor,
           m.id, m.activa, m.cupo_antes, m.profesor_antes
    from v
    join m on m.fila = v.fila
    where not (m.activa and m.cupo_antes = v.cupo and m.profesor_antes is not distinct from v.profesor)
  ), baja as (
    select f.id, f.dia_semana, f.hora_desde, f.hora_hasta, f.cupo, f.profesor,
           (select count(*)::integer from gimnasio_reservas r
             where r.franja_id = f.id and r.estado = 'reservada'
               and r.fecha >= gimnasio_ahora()::date) as reservas_futuras,
           (select count(*)::integer from gimnasio_turnos_fijos t
             where t.franja_id = f.id and t.activo) as turnos_fijos
    from gimnasio_franjas f
    where p_modo = 'reemplazar' and f.activa
      and not exists (select 1 from m where m.id = f.id)
  )
  select
    (select count(*)::integer from v),
    (select coalesce(jsonb_agg(jsonb_build_object(
        'dia_semana', n.dia, 'hora_desde', to_char(n.desde, 'HH24:MI'),
        'hora_hasta', to_char(n.hasta, 'HH24:MI'), 'cupo', n.cupo, 'profesor', n.profesor
      ) order by n.dia, n.desde, n.hasta), '[]'::jsonb) from nuevas n),
    (select coalesce(jsonb_agg(jsonb_build_object(
        'dia_semana', c.dia, 'hora_desde', to_char(c.desde, 'HH24:MI'),
        'hora_hasta', to_char(c.hasta, 'HH24:MI'),
        'cupo_antes', c.cupo_antes, 'cupo', c.cupo,
        'profesor_antes', c.profesor_antes, 'profesor', c.profesor,
        'reactivada', not c.activa
      ) order by c.dia, c.desde, c.hasta), '[]'::jsonb) from cambian c),
    (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'cupo', c.cupo, 'profesor', c.profesor)), '[]'::jsonb) from cambian c),
    (select coalesce(jsonb_agg(jsonb_build_object(
        'dia_semana', b.dia_semana, 'hora_desde', to_char(b.hora_desde, 'HH24:MI'),
        'hora_hasta', to_char(b.hora_hasta, 'HH24:MI'), 'cupo', b.cupo, 'profesor', b.profesor,
        'reservas_futuras', b.reservas_futuras, 'turnos_fijos', b.turnos_fijos
      ) order by b.dia_semana, b.hora_desde, b.hora_hasta), '[]'::jsonb) from baja b),
    (select coalesce(array_agg(b.id), '{}'::uuid[]) from baja b),
    (select coalesce(sum(b.reservas_futuras), 0)::integer from baja b),
    (select coalesce(sum(b.turnos_fijos), 0)::integer from baja b)
  into v_total, v_crear, v_actualizar, v_upd, v_desactivar, v_des_ids, v_res_fut, v_fijos;

  v_n_crear := jsonb_array_length(v_crear);
  v_n_upd   := jsonb_array_length(v_actualizar);
  v_n_des   := jsonb_array_length(v_desactivar);

  -- Huella del plan: md5 del texto canónico de modo + resumen + detalle. Cada lista del detalle sale
  -- ordenada por (día, desde, hasta) y jsonb serializa sus claves en orden fijo, así que el mismo
  -- plan da siempre la misma huella.
  v_hash := md5(jsonb_build_object(
    'modo', p_modo,
    'resumen', jsonb_build_object(
      'crear', v_n_crear,
      'actualizar', v_n_upd,
      'sin_cambios', v_total - v_n_crear - v_n_upd,
      'desactivar', v_n_des,
      'reservas_futuras_afectadas', v_res_fut,
      'turnos_fijos_afectados', v_fijos
    ),
    'detalle', jsonb_build_object(
      'crear', v_crear,
      'actualizar', v_actualizar,
      'desactivar', v_desactivar
    )
  )::text);

  -- 6) Aplicar (todo o nada: es una sola transacción). Se exige que el plan recalculado bajo el lock
  --    sea el mismo que el usuario vio en la vista previa.
  if p_aplicar then
    if p_plan_hash is null or p_plan_hash <> v_hash then
      return gimnasio_fallo(
        'plan_cambio',
        'El calendario cambió mientras revisabas la vista previa. Volvé a hacer la vista previa.'
      );
    end if;

    begin
      update gimnasio_franjas set activa = false where id = any(v_des_ids);

      update gimnasio_franjas f
         set cupo = x.cupo, profesor = x.profesor, activa = true
        from jsonb_to_recordset(v_upd) as x(id uuid, cupo integer, profesor text)
       where f.id = x.id;

      insert into gimnasio_franjas (dia_semana, hora_desde, hora_hasta, cupo, profesor, activa)
      select x.dia_semana, x.hora_desde, x.hora_hasta, x.cupo, x.profesor, true
      from jsonb_to_recordset(v_crear)
        as x(dia_semana smallint, hora_desde time, hora_hasta time, cupo integer, profesor text);
    exception when exclusion_violation then
      -- Otra escritura (alta desde el panel) metió una franja activa que se solapa. El bloque
      -- begin/exception es una subtransacción: sus escrituras se deshacen y no queda nada a medias.
      return gimnasio_fallo(
        'solape',
        'No se importó nada: una franja activa se superpone con otra del mismo día. Volvé a hacer la vista previa.'
      );
    end;
  end if;

  return jsonb_build_object(
    'ok', true,
    'aplicado', p_aplicar,
    'modo', p_modo,
    'plan_hash', v_hash,
    'resumen', jsonb_build_object(
      'crear', v_n_crear,
      'actualizar', v_n_upd,
      'sin_cambios', v_total - v_n_crear - v_n_upd,
      'desactivar', v_n_des,
      'reservas_futuras_afectadas', v_res_fut,
      'turnos_fijos_afectados', v_fijos
    ),
    'detalle', jsonb_build_object(
      'crear', v_crear,
      'actualizar', v_actualizar,
      'desactivar', v_desactivar
    )
  );
end;
$_$;


ALTER FUNCTION "public"."gimnasio_importar_franjas"("p_filas" "jsonb", "p_modo" "text", "p_aplicar" boolean, "p_plan_hash" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_liberar_fijo"("p_turno_fijo_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ahora   timestamp := gimnasio_ahora();
  v_off     integer;
  v_borradas integer;
begin
  update gimnasio_turnos_fijos set activo = false where id = p_turno_fijo_id and activo;
  get diagnostics v_off = row_count;

  delete from gimnasio_reservas r
  using gimnasio_franjas f
  where f.id = r.franja_id
    and r.turno_fijo_id = p_turno_fijo_id
    and r.estado in ('reservada', 'cancelada')
    and r.fecha >= v_ahora::date
    and (r.fecha + f.hora_desde) > v_ahora;
  get diagnostics v_borradas = row_count;

  return jsonb_build_object('ok', true, 'fijo_desactivado', v_off > 0, 'reservas_eliminadas', v_borradas);
end;
$$;


ALTER FUNCTION "public"."gimnasio_liberar_fijo"("p_turno_fijo_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_materializar_fijos"("p_turno_fijo_id" "uuid" DEFAULT NULL::"uuid", "p_hasta" "date" DEFAULT NULL::"date", "p_aplicar" boolean DEFAULT true) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg        gimnasio_config%rowtype;
  v_hoy        date := gimnasio_ahora()::date;
  v_hasta      date;
  v_fijo       record;
  v_fecha      date;
  v_res        jsonb;
  v_cod        text;
  v_proc       integer := 0;
  v_creadas    integer := 0;
  v_ya         integer := 0;
  v_codigos    jsonb := '{}'::jsonb;
  v_errores    jsonb := '[]'::jsonb;
  f_creadas    integer;
  f_ya         integer;
  f_codigos    jsonb;
  v_par        record;
  v_aplicar    boolean := coalesce(p_aplicar, true);
begin
  select * into v_cfg from gimnasio_config where id = 1;
  if not found then
    raise exception 'gimnasio_config no tiene fila (id = 1)';
  end if;

  v_hasta := coalesce(p_hasta, v_hoy + v_cfg.semanas_fijos * 7);

  perform pg_advisory_xact_lock(hashtext('gimnasio_materializar_fijos'));

  begin
    for v_fijo in
      select tf.id, tf.socio_id, tf.franja_id, f.dia_semana
      from gimnasio_turnos_fijos tf
      join gimnasio_franjas f on f.id = tf.franja_id
      where tf.activo
        and f.activa
        and (p_turno_fijo_id is null or tf.id = p_turno_fijo_id)
      order by tf.franja_id, tf.id
    loop
      v_proc := v_proc + 1;

      begin
        f_creadas := 0;
        f_ya := 0;
        f_codigos := '{}'::jsonb;

        for v_fecha in
          select d::date
          from generate_series(v_hoy::timestamp, v_hasta::timestamp, interval '1 day') d
          where extract(isodow from d)::int = v_fijo.dia_semana
          order by d
        loop
          if exists (
            select 1 from gimnasio_reservas r
            where r.socio_id = v_fijo.socio_id and r.franja_id = v_fijo.franja_id and r.fecha = v_fecha
          ) then
            f_ya := f_ya + 1;
            continue;
          end if;

          v_res := gimnasio_reservar(v_fijo.socio_id, v_fijo.franja_id, v_fecha, 'fijo', v_fijo.id);
          if coalesce((v_res->>'ok')::boolean, false) then
            f_creadas := f_creadas + 1;
          else
            v_cod := coalesce(v_res->>'codigo', 'desconocido');
            f_codigos := jsonb_set(
              f_codigos, array[v_cod], to_jsonb(coalesce((f_codigos->>v_cod)::integer, 0) + 1)
            );
          end if;
        end loop;

        -- Éxito del subbloque: recién acá se suman sus números al total.
        v_creadas := v_creadas + f_creadas;
        v_ya := v_ya + f_ya;
        for v_par in select k, v from jsonb_each_text(f_codigos) as t(k, v) loop
          v_codigos := jsonb_set(
            v_codigos, array[v_par.k],
            to_jsonb(coalesce((v_codigos->>v_par.k)::integer, 0) + v_par.v::integer)
          );
        end loop;
      exception when others then
        v_errores := v_errores || jsonb_build_object(
          'turno_fijo_id', v_fijo.id, 'sqlstate', sqlstate, 'mensaje', sqlerrm
        );
      end;
    end loop;

    if not v_aplicar then
      raise exception 'dry_run' using errcode = 'GD001';
    end if;
  exception when sqlstate 'GD001' then
    null; -- dry-run: se deshizo todo lo escrito; v_* conserva lo que se habría creado.
  end;

  return jsonb_build_object(
    'ok', true,
    'aplicado', v_aplicar,
    'fijos_procesados', v_proc,
    'creadas', v_creadas,
    'omitidas', jsonb_build_object('por_codigo', v_codigos, 'ya_existia', v_ya),
    'errores', v_errores
  );
end;
$$;


ALTER FUNCTION "public"."gimnasio_materializar_fijos"("p_turno_fijo_id" "uuid", "p_hasta" "date", "p_aplicar" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_procesar_faltas"("p_aplicar" boolean DEFAULT true) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_aplicar    boolean := coalesce(p_aplicar, true);
  v_cfg        gimnasio_config%rowtype;
  v_ahora      timestamp := gimnasio_ahora();
  v_hoy        date := gimnasio_ahora()::date;
  v_tol        interval;
  v_desde      timestamp;
  v_evaluadas  integer := 0;
  v_asistio    integer := 0;
  v_falto      integer := 0;
  v_avisos     jsonb := '[]'::jsonb;
  v_bajas      jsonb := '[]'::jsonb;
  v_r          record;
  v_f          gimnasio_franjas%rowtype;
  v_profile    uuid;
  v_ev         uuid;
  v_canceladas integer;
  v_fijos_off  integer := 0;
  v_elim       integer := 0;
  v_fid        uuid;
  v_lib        jsonb;
begin
  select * into v_cfg from gimnasio_config where id = 1;
  if not found then
    raise exception 'gimnasio_config no tiene fila (id = 1)';
  end if;

  if v_aplicar and not v_cfg.faltas_activas then
    return jsonb_build_object('ok', true, 'activo', false);
  end if;

  v_desde := v_cfg.faltas_activas_desde;
  if v_desde is null then
    -- Sólo se llega acá en dry-run (aplicando con el interruptor apagado ya se devolvió arriba).
    return jsonb_build_object(
      'ok', true, 'activo', v_cfg.faltas_activas, 'aplicado', v_aplicar, 'desde', null,
      'nota', 'Todavía no se activó el proceso de faltas: no hay desde cuándo evaluar.',
      'evaluadas', 0, 'asistio', 0, 'falto', 0, 'avisos', '[]'::jsonb, 'bajas', '[]'::jsonb
    );
  end if;

  v_tol := make_interval(mins => v_cfg.tolerancia_min);

  perform pg_advisory_xact_lock(hashtext('gimnasio_procesar_faltas'));

  begin
    -- 1. Evaluación de reservas vencidas. La ventana de ingreso se arma en hora local y se pasa a
    --    UTC sumando 3 horas (sin depender de la interpretación de offsets como texto).
    with debidas as (
      select r.id,
        exists (
          select 1 from accesos a
          where a.socio_id = r.socio_id
            and a.punto = 'gimnasio'
            -- Un rechazo en la puerta no es asistencia (sin_servicio sólo se escribe al rechazar).
            and not a.denegado
            and not a.sin_servicio
            and a.creado_en >= (((r.fecha + f.hora_desde) - v_tol + interval '3 hours') at time zone 'UTC')
            and a.creado_en <= (((r.fecha + f.hora_hasta) + v_tol + interval '3 hours') at time zone 'UTC')
        ) as asistio
      from gimnasio_reservas r
      join gimnasio_franjas f on f.id = r.franja_id
      where r.estado = 'reservada'
        and (r.fecha + f.hora_hasta) >= v_desde
        and (r.fecha + f.hora_hasta) + v_tol <= v_ahora
    ),
    upd as (
      update gimnasio_reservas r
         set estado = case when d.asistio then 'asistio' else 'falto' end
        from debidas d
       where r.id = d.id and r.estado = 'reservada'
      returning r.estado
    )
    select count(*)::integer,
           (count(*) filter (where estado = 'asistio'))::integer,
           (count(*) filter (where estado = 'falto'))::integer
      into v_evaluadas, v_asistio, v_falto
    from upd;

    -- 2. Contador de faltas de los turnos fijos activos.
    with r as (select * from gimnasio_rachas())
    update gimnasio_turnos_fijos tf
       set faltas_consecutivas = coalesce(
         (select x.largo from r x where x.socio_id = tf.socio_id and x.franja_id = tf.franja_id), 0)
     where tf.activo
       and tf.faltas_consecutivas is distinct from coalesce(
         (select x.largo from r x where x.socio_id = tf.socio_id and x.franja_id = tf.franja_id), 0);

    -- 3 y 4. Avisos y bajas.
    for v_r in
      select * from gimnasio_rachas() x
      where x.largo >= v_cfg.faltas_aviso
      order by x.franja_id, x.socio_id
    loop
      select * into v_f from gimnasio_franjas where id = v_r.franja_id;
      select s.profile_id into v_profile from socios s where s.id = v_r.socio_id;

      if v_r.largo >= v_cfg.faltas_baja then
        v_ev := null;
        insert into gimnasio_faltas_eventos (socio_id, franja_id, tipo, fecha_ref)
        values (v_r.socio_id, v_r.franja_id, 'baja', v_r.ultima)
        on conflict (socio_id, franja_id, tipo, fecha_ref) do nothing
        returning id into v_ev;

        if v_ev is not null then
          -- Turno fijo activo de esa franja: se desactiva y se borran sus ocurrencias futuras.
          v_fijos_off := 0;
          v_elim := 0;
          for v_fid in
            select tf.id from gimnasio_turnos_fijos tf
            where tf.socio_id = v_r.socio_id and tf.franja_id = v_r.franja_id and tf.activo
          loop
            v_lib := gimnasio_liberar_fijo(v_fid);
            v_fijos_off := v_fijos_off + 1;
            v_elim := v_elim + (v_lib->>'reservas_eliminadas')::integer;
          end loop;

          -- Reservas sueltas que le queden en la franja: se cancelan (no se borran), sólo las que no
          -- empezaron.
          update gimnasio_reservas
             set estado = 'cancelada'
           where socio_id = v_r.socio_id
             and franja_id = v_r.franja_id
             and estado = 'reservada'
             and fecha >= v_hoy
             and (fecha + v_f.hora_desde) > v_ahora;
          get diagnostics v_canceladas = row_count;

          v_bajas := v_bajas || jsonb_build_object(
            'socio_id', v_r.socio_id,
            'profile_id', v_profile,
            'franja_id', v_r.franja_id,
            'dia_semana', v_f.dia_semana,
            'hora_desde', v_f.hora_desde,
            'hora_hasta', v_f.hora_hasta,
            'profesor', v_f.profesor,
            'fecha', v_r.ultima,
            'racha', v_r.largo,
            'faltas_baja', v_cfg.faltas_baja,
            'reservas_canceladas', v_canceladas,
            'reservas_eliminadas', v_elim,
            'fijo_desactivado', v_fijos_off > 0
          );
        end if;
      else
        v_ev := null;
        insert into gimnasio_faltas_eventos (socio_id, franja_id, tipo, fecha_ref)
        values (v_r.socio_id, v_r.franja_id, 'aviso', v_r.ref_aviso)
        on conflict (socio_id, franja_id, tipo, fecha_ref) do nothing
        returning id into v_ev;

        if v_ev is not null then
          v_avisos := v_avisos || jsonb_build_object(
            'socio_id', v_r.socio_id,
            'profile_id', v_profile,
            'franja_id', v_r.franja_id,
            'dia_semana', v_f.dia_semana,
            'hora_desde', v_f.hora_desde,
            'hora_hasta', v_f.hora_hasta,
            'profesor', v_f.profesor,
            'fecha', v_r.ref_aviso,
            'racha', v_r.largo,
            'faltas_baja', v_cfg.faltas_baja
          );
        end if;
      end if;
    end loop;

    if not v_aplicar then
      raise exception 'dry_run' using errcode = 'GD001';
    end if;
  exception when sqlstate 'GD001' then
    null; -- dry-run: se deshizo todo lo escrito; v_* conserva lo que se habría aplicado.
  end;

  return jsonb_build_object(
    'ok', true,
    'activo', v_cfg.faltas_activas,
    'aplicado', v_aplicar,
    'desde', v_desde,
    'evaluadas', v_evaluadas,
    'asistio', v_asistio,
    'falto', v_falto,
    'avisos', v_avisos,
    'bajas', v_bajas
  );
end;
$$;


ALTER FUNCTION "public"."gimnasio_procesar_faltas"("p_aplicar" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_rachas"() RETURNS TABLE("socio_id" "uuid", "franja_id" "uuid", "largo" integer, "primera" "date", "ultima" "date", "ref_aviso" "date")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  with cfg as (
    select faltas_aviso from gimnasio_config where id = 1
  ),
  cortes as (
    select e.socio_id as c_socio, e.franja_id as c_franja, max(e.fecha_ref) as corte
    from gimnasio_faltas_eventos e
    where e.tipo = 'baja'
    group by e.socio_id, e.franja_id
  ),
  ev as (
    select r.socio_id as e_socio, r.franja_id as e_franja, r.fecha as e_fecha, r.estado as e_estado
    from gimnasio_reservas r
    join gimnasio_franjas fr on fr.id = r.franja_id
    left join cortes c on c.c_socio = r.socio_id and c.c_franja = r.franja_id
    where r.estado in ('asistio', 'falto')
      and (r.fecha + fr.hora_hasta) >= (select cf.faltas_activas_desde from gimnasio_config cf where cf.id = 1)
      and (c.corte is null or r.fecha > c.corte)
  ),
  ult as (
    select x.e_socio as u_socio, x.e_franja as u_franja,
           max(x.e_fecha) filter (where x.e_estado = 'asistio') as ult_asistio
    from ev x
    group by x.e_socio, x.e_franja
  ),
  racha as (
    select x.e_socio as r_socio, x.e_franja as r_franja, x.e_fecha as r_fecha,
           row_number() over (partition by x.e_socio, x.e_franja order by x.e_fecha) as n
    from ev x
    join ult u on u.u_socio = x.e_socio and u.u_franja = x.e_franja
    where x.e_estado = 'falto'
      and (u.ult_asistio is null or x.e_fecha > u.ult_asistio)
  )
  select
    q.r_socio,
    q.r_franja,
    count(*)::integer,
    min(q.r_fecha),
    max(q.r_fecha),
    max(q.r_fecha) filter (where q.n = (select faltas_aviso from cfg))
  from racha q
  group by q.r_socio, q.r_franja
$$;


ALTER FUNCTION "public"."gimnasio_rachas"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_reservar"("p_socio_id" "uuid", "p_franja_id" "uuid", "p_fecha" "date", "p_origen" "text", "p_turno_fijo_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg        gimnasio_config%rowtype;
  v_franja     gimnasio_franjas%rowtype;
  v_ahora      timestamp := gimnasio_ahora();
  v_fin_mes    date;
  v_cerrado    boolean;
  v_cap        integer;
  v_ocupados   integer;
  v_fijos      integer;
  v_max_fijos  integer;
  v_reserva_id uuid;
begin
  if p_socio_id is null or p_franja_id is null or p_fecha is null then
    return gimnasio_fallo('parametros', 'Faltan datos para reservar');
  end if;
  if p_origen is null or p_origen not in ('socio', 'fijo') then
    return gimnasio_fallo('origen_invalido', 'Origen de reserva inválido');
  end if;

  select * into v_cfg from gimnasio_config where id = 1;
  if not found then
    raise exception 'gimnasio_config no tiene fila (id = 1)';
  end if;

  if not exists (select 1 from socios where id = p_socio_id) then
    return gimnasio_fallo('socio_inexistente', 'El socio no existe');
  end if;

  select * into v_franja from gimnasio_franjas where id = p_franja_id for update;
  if not found then
    return gimnasio_fallo('franja_inexistente', 'La franja no existe');
  end if;
  if not v_franja.activa then
    return gimnasio_fallo('franja_inactiva', 'La franja no está disponible');
  end if;
  if extract(isodow from p_fecha)::int <> v_franja.dia_semana then
    return gimnasio_fallo('dia_invalido', 'La fecha no corresponde al día de la franja');
  end if;

  select e.cerrado, e.capacidad into v_cerrado, v_cap
  from gimnasio_estado_franja(p_franja_id, p_fecha) e;
  if v_cerrado then
    return gimnasio_fallo('cerrado', 'El gimnasio está cerrado en esa fecha');
  end if;

  if (p_fecha + v_franja.hora_desde) <= v_ahora then
    return gimnasio_fallo('pasado', 'La franja ya comenzó o ya pasó');
  end if;
  if p_origen = 'socio' then
    if v_cfg.ventana_reserva = 'mes' then
      -- Último día del mes en curso: primer día del mes + 1 mes - 1 día (sirve para 28/29/30/31).
      v_fin_mes := (date_trunc('month', v_ahora) + interval '1 month' - interval '1 day')::date;
      if p_fecha > v_fin_mes then
        return gimnasio_fallo(
          'fuera_de_mes',
          'Todavía no se pueden reservar turnos del mes que viene.',
          jsonb_build_object('fin_de_mes', v_fin_mes)
        );
      end if;
    elsif p_fecha > v_ahora::date + v_cfg.anticipacion_dias then
      return gimnasio_fallo(
        'anticipacion',
        'Sólo se puede reservar con hasta ' || v_cfg.anticipacion_dias || ' días de anticipación',
        jsonb_build_object('anticipacion_dias', v_cfg.anticipacion_dias)
      );
    end if;
  end if;

  if exists (
    select 1 from gimnasio_reservas
    where socio_id = p_socio_id and franja_id = p_franja_id and fecha = p_fecha
      and estado <> 'cancelada'
  ) then
    return gimnasio_fallo('duplicada', 'Ya tenés una reserva en esa franja');
  end if;

  -- Cupo: total y, para los turnos fijos, el tope del porcentaje reservado a fijos.
  select count(*)::int, (count(*) filter (where origen = 'fijo'))::int
    into v_ocupados, v_fijos
  from gimnasio_reservas
  where franja_id = p_franja_id and fecha = p_fecha and estado <> 'cancelada';

  if v_ocupados >= v_cap then
    return gimnasio_fallo(
      'cupo_lleno', 'No quedan lugares en esa franja',
      jsonb_build_object('capacidad', v_cap, 'ocupados', v_ocupados)
    );
  end if;
  if p_origen = 'fijo' then
    v_max_fijos := floor(v_cap * v_cfg.pct_cupo_fijos / 100.0)::int;
    if v_fijos >= v_max_fijos then
      return gimnasio_fallo(
        'cupo_fijos_lleno', 'No quedan lugares para turnos fijos en esa franja',
        jsonb_build_object('max_fijos', v_max_fijos, 'fijos', v_fijos)
      );
    end if;
  end if;

  begin
    insert into gimnasio_reservas (socio_id, franja_id, fecha, origen, turno_fijo_id)
    values (p_socio_id, p_franja_id, p_fecha, p_origen, p_turno_fijo_id)
    returning id into v_reserva_id;
  exception when unique_violation then
    return gimnasio_fallo('duplicada', 'Ya tenés una reserva en esa franja');
  end;

  return jsonb_build_object(
    'ok', true,
    'reserva_id', v_reserva_id,
    'franja_id', p_franja_id,
    'fecha', p_fecha,
    'capacidad', v_cap,
    'ocupados', v_ocupados + 1
  );
end;
$$;


ALTER FUNCTION "public"."gimnasio_reservar"("p_socio_id" "uuid", "p_franja_id" "uuid", "p_fecha" "date", "p_origen" "text", "p_turno_fijo_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gimnasio_turno_actual"("p_socio_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ahora     timestamp := gimnasio_ahora();
  v_fecha     date      := v_ahora::date;
  v_modo      text;
  v_tol       integer;
  v_franja    gimnasio_franjas%rowtype;
  v_franja_id uuid;
  v_cerrado   boolean;
  v_capacidad integer;
  v_motivo    text;
  v_ocupados  integer;
  v_reserva   uuid;
  v_estado    text;
  v_prof      text;
  v_horario   text;
  v_mensaje   text;
begin
  select c.modo_cupos, c.tolerancia_min into v_modo, v_tol from gimnasio_config c limit 1;
  v_modo := coalesce(v_modo, 'informativo');
  v_tol  := coalesce(v_tol, 15);

  -- 1. Reserva del socio en alguna candidata no cerrada.
  select f.id, r.id, e.capacidad
    into v_franja_id, v_reserva, v_capacidad
  from gimnasio_franjas f
  cross join lateral gimnasio_estado_franja(f.id, v_fecha) e
  join gimnasio_reservas r
    on r.franja_id = f.id and r.fecha = v_fecha and r.socio_id = p_socio_id
   and r.estado in ('reservada', 'asistio')
  where f.activa
    and f.dia_semana = extract(isodow from v_ahora)::int
    and v_ahora >= (v_fecha + f.hora_desde) - make_interval(mins => v_tol)
    and v_ahora <  (v_fecha + f.hora_hasta)
    and not coalesce(e.cerrado, false)
  order by ((v_fecha + f.hora_desde) > v_ahora), f.hora_desde
  limit 1;

  if found then
    select * into v_franja from gimnasio_franjas where id = v_franja_id;
    v_estado  := 'con_reserva';
    v_cerrado := false;
  else
    v_reserva := null;
    -- 2. Sin reserva utilizable: se reporta la que ya empezó (la más tardía) o, si ninguna
    --    empezó, la más próxima.
    select f.* into v_franja
    from gimnasio_franjas f
    where f.activa
      and f.dia_semana = extract(isodow from v_ahora)::int
      and v_ahora >= (v_fecha + f.hora_desde) - make_interval(mins => v_tol)
      and v_ahora <  (v_fecha + f.hora_hasta)
    order by case when (v_fecha + f.hora_desde) <= v_ahora then f.hora_desde end desc nulls last,
             f.hora_desde
    limit 1;

    if not found then
      return jsonb_build_object(
        'ok', true, 'modo', v_modo, 'estado', 'sin_franja', 'franja', null, 'reserva_id', null,
        'ocupados', null, 'capacidad', null, 'bloquear', false, 'mensaje', '');
    end if;

    select e.cerrado, e.capacidad, e.motivo into v_cerrado, v_capacidad, v_motivo
    from gimnasio_estado_franja(v_franja.id, v_fecha) e;
    v_estado := case when coalesce(v_cerrado, false) then 'cerrada' else 'sin_reserva' end;
  end if;

  v_capacidad := coalesce(v_capacidad, v_franja.cupo);

  select count(*) into v_ocupados
  from gimnasio_reservas r
  where r.franja_id = v_franja.id and r.fecha = v_fecha and r.estado in ('reservada', 'asistio');

  v_horario := to_char(v_franja.hora_desde, 'HH24:MI') || '–' || to_char(v_franja.hora_hasta, 'HH24:MI');
  v_prof    := nullif(btrim(coalesce(v_franja.profesor, '')), '');

  v_mensaje := case v_estado
    when 'cerrada'     then 'Franja cerrada: ' || coalesce(v_motivo, '')
    when 'con_reserva' then 'Reserva: ' || v_horario || coalesce(' · Prof. ' || v_prof, '')
    else case v_modo
      when 'bloqueante' then 'No tenés una reserva para este horario. Reservá desde la app.'
      else 'Sin reserva en este horario (' || v_horario || ').'
    end
  end;

  return jsonb_build_object(
    'ok', true, 'modo', v_modo, 'estado', v_estado,
    'franja', jsonb_build_object(
      'id', v_franja.id,
      'hora_desde', to_char(v_franja.hora_desde, 'HH24:MI'),
      'hora_hasta', to_char(v_franja.hora_hasta, 'HH24:MI'),
      'profesor', v_prof),
    'reserva_id', v_reserva,
    'ocupados', v_ocupados,
    'capacidad', v_capacidad,
    'bloquear', (v_modo = 'bloqueante' and v_estado = 'sin_reserva'),
    'mensaje', v_mensaje);
end;
$$;


ALTER FUNCTION "public"."gimnasio_turno_actual"("p_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_cuota_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  -- secretaria/admin: acceso total (cuotas_update_staff)
  IF get_rol() IN ('secretaria', 'admin') THEN
    RETURN NEW;
  END IF;

  -- el propio socio: nunca puede tocar monto/periodo/socio_id
  IF NEW.monto    IS DISTINCT FROM OLD.monto
     OR NEW.periodo  IS DISTINCT FROM OLD.periodo
     OR NEW.socio_id IS DISTINCT FROM OLD.socio_id
  THEN
    RAISE EXCEPTION 'No autorizado para modificar ese campo de la cuota';
  END IF;

  -- único cambio de estado permitido: declarar comprobante sobre una cuota pendiente
  IF NEW.estado IS DISTINCT FROM OLD.estado
     AND NOT (OLD.estado = 'pendiente' AND NEW.estado = 'en_revision')
  THEN
    RAISE EXCEPTION 'No autorizado para cambiar el estado de la cuota a %', NEW.estado;
  END IF;

  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."guard_cuota_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_evento_financiero_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  IF get_rol() IS DISTINCT FROM 'manager' THEN
    RETURN NEW;
  END IF;

  -- el Manager nunca puede tocar ninguna columna salvo estado
  IF (NEW.id, NEW.tipo, NEW.nombre, NEW.descripcion, NEW.fecha, NEW.division_id,
      NEW.evento_id, NEW.creado_por, NEW.created_at)
     IS DISTINCT FROM
     (OLD.id, OLD.tipo, OLD.nombre, OLD.descripcion, OLD.fecha, OLD.division_id,
      OLD.evento_id, OLD.creado_por, OLD.created_at)
  THEN
    RAISE EXCEPTION 'No autorizado: el Manager sólo puede cerrar el evento, no modificarlo';
  END IF;

  -- único cambio de estado permitido: cerrar un evento activo
  IF NEW.estado IS DISTINCT FROM OLD.estado
     AND NOT (OLD.estado = 'activo' AND NEW.estado = 'cerrado')
  THEN
    RAISE EXCEPTION 'No autorizado: el Manager no puede cambiar el estado del evento a %', NEW.estado;
  END IF;

  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."guard_evento_financiero_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_profile_role_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_caller_rol TEXT;
  -- Roles que subcomisión puede poner o quitar (ROLES_POR_CALLER.subcomision)
  v_gestionables CONSTANT TEXT[] := ARRAY['coordinador', 'entrenador', 'colaborador', 'manager', 'subcomision'];
  v_antes   TEXT[];
  v_despues TEXT[];
BEGIN
  -- service_role (Edge Functions) — sin JWT de usuario, exento del guard
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  v_caller_rol := get_rol();

  -- admin: CRUD total, sin restricciones
  IF v_caller_rol = 'admin' THEN
    RETURN NEW;
  END IF;

  IF v_caller_rol = 'subcomision' THEN
    -- `deporte` sólo lo asigna admin (20260914000000)
    IF NEW.deporte IS DISTINCT FROM OLD.deporte THEN
      RAISE EXCEPTION 'No autorizado para modificar deporte';
    END IF;

    -- Roles de la cuenta antes y después: roles[] más el rol activo, sin nulls
    v_antes   := array_remove(COALESCE(OLD.roles, '{}') || OLD.rol, NULL);
    v_despues := array_remove(COALESCE(NEW.roles, '{}') || NEW.rol, NULL);

    -- Cuenta de admin: subco no le cambia roles, rol ni activo
    IF 'admin' = ANY (v_antes) AND (
      NEW.roles IS DISTINCT FROM OLD.roles
      OR NEW.rol IS DISTINCT FROM OLD.rol
      OR NEW.activo IS DISTINCT FROM OLD.activo
    ) THEN
      RAISE EXCEPTION 'No autorizado para modificar una cuenta de administrador';
    END IF;

    -- Lo que entra o sale (A Δ B) tiene que ser un rol que subco gestiona
    IF EXISTS (
      SELECT 1
      FROM (
        (SELECT unnest(v_antes) EXCEPT SELECT unnest(v_despues))
        UNION
        (SELECT unnest(v_despues) EXCEPT SELECT unnest(v_antes))
      ) AS cambiados (r)
      WHERE r <> ALL (v_gestionables)
    ) THEN
      RAISE EXCEPTION 'No autorizado para asignar o quitar ese rol';
    END IF;

    RETURN NEW;
  END IF;

  IF NEW.roles IS DISTINCT FROM OLD.roles THEN
    RAISE EXCEPTION 'No autorizado para modificar roles';
  END IF;

  IF NEW.divisiones IS DISTINCT FROM OLD.divisiones THEN
    RAISE EXCEPTION 'No autorizado para modificar divisiones';
  END IF;

  IF NEW.activo IS DISTINCT FROM OLD.activo THEN
    RAISE EXCEPTION 'No autorizado para modificar activo';
  END IF;

  IF NEW.deporte IS DISTINCT FROM OLD.deporte THEN
    RAISE EXCEPTION 'No autorizado para modificar deporte';
  END IF;

  IF NEW.rol IS DISTINCT FROM OLD.rol AND NOT (NEW.rol = ANY (OLD.roles)) THEN
    RAISE EXCEPTION 'No autorizado para cambiar a ese rol';
  END IF;

  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."guard_profile_role_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_socio_nombre_padron_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  IF NEW.nombre_padron IS DISTINCT FROM OLD.nombre_padron
     AND auth.uid() IS NOT NULL
     AND coalesce(get_rol(), '') NOT IN ('secretaria', 'subcomision', 'admin')
  THEN
    RAISE EXCEPTION 'No autorizado para modificar ese campo del socio';
  END IF;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."guard_socio_nombre_padron_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_socio_sexo_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.sexo is distinct from old.sexo
     and auth.uid() is not null
     and coalesce(get_rol(), '') not in ('secretaria', 'subcomision', 'admin')
  then
    raise exception 'No autorizado para modificar ese campo del socio';
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."guard_socio_sexo_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guard_socio_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  -- secretaria/subcomision/admin: acceso total (socios_update_staff)
  IF get_rol() IN ('secretaria', 'subcomision', 'admin') THEN
    RETURN NEW;
  END IF;

  -- el propio socio: nunca puede autovalidarse la foto
  IF NEW.foto_validada IS DISTINCT FROM OLD.foto_validada AND NEW.foto_validada THEN
    RAISE EXCEPTION 'No autorizado para autovalidar la foto';
  END IF;

  -- ni tocar ningún otro campo salvo foto_path/foto_validada
  IF (NEW.estado, NEW.categoria_id, NEW.dni, NEW.numero_socio, NEW.profile_id,
      NEW.cabecera_id, NEW.fecha_nacimiento, NEW.mp_customer_id)
     IS DISTINCT FROM
     (OLD.estado, OLD.categoria_id, OLD.dni, OLD.numero_socio, OLD.profile_id,
      OLD.cabecera_id, OLD.fecha_nacimiento, OLD.mp_customer_id)
  THEN
    RAISE EXCEPTION 'No autorizado para modificar ese campo del socio';
  END IF;

  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."guard_socio_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guardar_mesa"("p_evento" "uuid", "p_equipo" "uuid", "p_jugadores" "jsonb") RETURNS "uuid"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_mesa uuid;
BEGIN
  IF p_evento IS NULL OR p_equipo IS NULL THEN
    RAISE EXCEPTION 'Faltan el partido o el equipo.' USING ERRCODE = '22023';
  END IF;
  IF p_jugadores IS NULL OR jsonb_typeof(p_jugadores) <> 'array' THEN
    RAISE EXCEPTION 'La lista de jugadores no es válida.' USING ERRCODE = '22023';
  END IF;

  -- Upsert de la mesa: la policy de INSERT (o la de UPDATE si ya existe)
  -- rechaza con 42501 a quien no tiene la división del evento.
  INSERT INTO mesas_de_partido (evento_id, equipo_id)
  VALUES (p_evento, p_equipo)
  ON CONFLICT (evento_id, equipo_id) DO UPDATE SET updated_at = now()
  RETURNING id INTO v_mesa;

  -- El equipo tiene que ser de la división del partido.
  IF NOT EXISTS (
    SELECT 1
    FROM equipos q
    JOIN eventos e ON e.division_id = q.division_id
    WHERE q.id = p_equipo AND e.id = p_evento
  ) THEN
    RAISE EXCEPTION 'El equipo no es de la división del partido.' USING ERRCODE = '22023';
  END IF;

  DELETE FROM mesa_jugadores WHERE mesa_id = v_mesa;

  INSERT INTO mesa_jugadores (mesa_id, jugador_id, rol_en_mesa)
  SELECT v_mesa, (j->>'jugador_id')::uuid, j->>'rol_en_mesa'
  FROM jsonb_array_elements(p_jugadores) AS j;

  RETURN v_mesa;
END;
$$;


ALTER FUNCTION "public"."guardar_mesa"("p_evento" "uuid", "p_equipo" "uuid", "p_jugadores" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."impedir_borrar_profile_de_socio"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM socios WHERE profile_id = OLD.id) THEN
    RAISE EXCEPTION 'La cuenta % es de un socio y no se puede borrar. Para darlo de baja, sacalo del padrón (el import banea la cuenta).', OLD.id
      USING ERRCODE = 'restrict_violation';
  END IF;
  RETURN OLD;
END;
$$;


ALTER FUNCTION "public"."impedir_borrar_profile_de_socio"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."importar_deuda_nuvix"("p_payload" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_importacion_id uuid;
  v_fecha_corte    date := (p_payload->>'fecha_corte')::date;
  -- Días después de la fecha de débito hasta que NUVIX refleja el cobro.
  c_margen_debito_dias CONSTANT int := 3;
  -- Día de respaldo si Secretaría no cargó la fecha de débito del mes.
  c_dia_debito_respaldo CONSTANT int := 20;
  v_fecha_debito   date;
  v_corte_debito   date;
BEGIN
  IF NOT COALESCE((p_payload->>'reconcilia')::boolean, false) THEN
    RAISE EXCEPTION 'importar_deuda_nuvix: el payload no reconcilia, no se debería haber llamado a esta función';
  END IF;

  DELETE FROM importaciones_deuda WHERE fecha_corte = v_fecha_corte;

  INSERT INTO importaciones_deuda (
    fecha_corte, periodo_desde, periodo_hasta, archivo_nombre,
    total_vencido, total_a_vencer, total_general,
    comprobantes, personas, socios_matcheados, sin_match,
    reconcilia, importado_por
  )
  VALUES (
    v_fecha_corte,
    NULLIF(p_payload->>'periodo_desde', '')::date,
    NULLIF(p_payload->>'periodo_hasta', '')::date,
    p_payload->>'archivo_nombre',
    (p_payload->>'total_vencido')::numeric,
    (p_payload->>'total_a_vencer')::numeric,
    (p_payload->>'total_general')::numeric,
    (p_payload->>'comprobantes_count')::int,
    (p_payload->>'personas')::int,
    (p_payload->>'socios_matcheados')::int,
    (p_payload->>'sin_match')::int,
    true,
    NULLIF(p_payload->>'importado_por', '')::uuid
  )
  RETURNING id INTO v_importacion_id;

  INSERT INTO comprobantes_deuda (
    importacion_id, socio_id, cod_cliente, nombre_origen, tipo, prefijo, numero,
    fecha, vencimiento, descripcion, periodo, concepto, mora_dias, vencido, a_vencer, es_saldo_anterior
  )
  SELECT
    v_importacion_id,
    NULLIF(c->>'socio_id', '')::uuid,
    c->>'cod_cliente',
    c->>'nombre_origen',
    c->>'tipo',
    c->>'prefijo',
    c->>'numero',
    NULLIF(c->>'fecha', '')::date,
    NULLIF(c->>'vencimiento', '')::date,
    c->>'descripcion',
    NULLIF(c->>'periodo', ''),
    c->>'concepto',
    NULLIF(c->>'mora_dias', '')::int,
    COALESCE((c->>'vencido')::numeric, 0),
    COALESCE((c->>'a_vencer')::numeric, 0),
    COALESCE((c->>'es_saldo_anterior')::boolean, false)
  FROM jsonb_array_elements(p_payload->'comprobantes') AS c;

  -- Débito automático todavía sin cobrar: la cuota del mes es "a vencer".
  SELECT min(f.fecha) INTO v_fecha_debito
    FROM fechas_debito_automatico f
   WHERE to_char(f.fecha, 'YYYY-MM') = to_char(v_fecha_corte, 'YYYY-MM');
  v_corte_debito := COALESCE(
    v_fecha_debito + c_margen_debito_dias,
    make_date(
      extract(year FROM v_fecha_corte)::int,
      extract(month FROM v_fecha_corte)::int,
      c_dia_debito_respaldo
    )
  );

  IF v_fecha_corte < v_corte_debito THEN
    UPDATE comprobantes_deuda cd
    SET
      a_vencer    = cd.a_vencer + cd.vencido,
      vencido     = 0,
      mora_dias   = 0,
      -- CASE y no COALESCE(GREATEST(...)): GREATEST ignora los NULL, así que
      -- sin fecha de débito devolvería la fecha de corte en vez del día de respaldo.
      vencimiento = CASE
        WHEN v_fecha_debito IS NULL THEN make_date(
          extract(year FROM v_fecha_corte)::int,
          extract(month FROM v_fecha_corte)::int,
          c_dia_debito_respaldo
        )
        ELSE GREATEST(v_fecha_debito, v_fecha_corte)
      END
    FROM socios s
    WHERE cd.importacion_id = v_importacion_id
      AND cd.socio_id = s.id
      AND s.cobro_con_tarjeta
      AND cd.concepto = 'cuota'
      AND NOT cd.es_saldo_anterior
      AND cd.periodo = to_char(v_fecha_corte, 'YYYY-MM')
      AND cd.vencido > 0;
  END IF;

  WITH periodos_por_socio AS (
    SELECT
      socio_id,
      COUNT(DISTINCT periodo)     AS meses_impagos,
      COALESCE(SUM(vencido), 0)   AS deuda_vencida,
      COALESCE(MAX(mora_dias), 0) AS mora_max_dias
    FROM comprobantes_deuda
    WHERE importacion_id = v_importacion_id
      AND socio_id IS NOT NULL
      AND vencido > 0
      AND concepto IS DISTINCT FROM 'reg_cesantes'
    GROUP BY socio_id
  ),
  vigentes AS (
    SELECT id FROM socios WHERE estado IN ('activo', 'pendiente')
  )
  UPDATE socios s
  SET
    semaforo = CASE
      WHEN (SELECT cs.nombre FROM categorias_socio cs WHERE cs.id = s.categoria_id)
           IN ('Vitalicio', 'Becado Rugby', 'Becado Hockey', 'Becado Tenis') THEN 'exento'
      WHEN COALESCE(p.meses_impagos, 0) = 0 THEN 'verde'
      WHEN p.meses_impagos = 1 THEN 'amarillo'
      ELSE 'rojo'
    END,
    deuda_vencida        = COALESCE(p.deuda_vencida, 0),
    meses_impagos        = COALESCE(p.meses_impagos, 0),
    mora_max_dias         = COALESCE(p.mora_max_dias, 0),
    deuda_actualizada_at  = now()
  FROM vigentes
  LEFT JOIN periodos_por_socio p ON p.socio_id = vigentes.id
  WHERE s.id = vigentes.id;

  RETURN jsonb_build_object(
    'importacion_id', v_importacion_id,
    'verde',    (SELECT count(*) FROM socios WHERE estado IN ('activo', 'pendiente') AND semaforo = 'verde'),
    'amarillo', (SELECT count(*) FROM socios WHERE estado IN ('activo', 'pendiente') AND semaforo = 'amarillo'),
    'rojo',     (SELECT count(*) FROM socios WHERE estado IN ('activo', 'pendiente') AND semaforo = 'rojo'),
    'exento',   (SELECT count(*) FROM socios WHERE estado IN ('activo', 'pendiente') AND semaforo = 'exento')
  );
END;
$$;


ALTER FUNCTION "public"."importar_deuda_nuvix"("p_payload" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."jugador_en_evento_financiero"("p_evento_id" "uuid", "p_jugador_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT evento_financiero_es_global(p_evento_id)
      OR EXISTS (
        SELECT 1
        FROM eventos_financieros_divisiones efd
        JOIN jugadores j ON j.division_id = efd.division_id
        WHERE efd.evento_financiero_id = p_evento_id
          AND j.id = p_jugador_id
      )
$$;


ALTER FUNCTION "public"."jugador_en_evento_financiero"("p_evento_id" "uuid", "p_jugador_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."liberar_aviso_noticia"("p_noticia_id" "uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  update noticias set notificada_at = null where id = p_noticia_id;
$$;


ALTER FUNCTION "public"."liberar_aviso_noticia"("p_noticia_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."log_categoria_precio_anterior"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
BEGIN
  IF NEW.monto_mensual IS DISTINCT FROM OLD.monto_mensual THEN
    INSERT INTO categorias_socio_historial (categoria_id, monto_mensual, vigente_desde, vigente_hasta)
    VALUES (OLD.id, OLD.monto_mensual, OLD.updated_at, now());
  END IF;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."log_categoria_precio_anterior"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_rol      text;
  v_jugador  jugadores%rowtype;
  v_origen   divisiones%rowtype;
  v_destino  divisiones%rowtype;
  v_nueva_id uuid;
begin
  if auth.uid() is null then
    raise exception 'No autenticado';
  end if;

  v_rol := get_rol();

  select * into v_jugador from jugadores where id = p_jugador_id;
  if not found then
    raise exception 'Jugador no encontrado';
  end if;
  if not v_jugador.activo then
    raise exception 'El jugador no está activo en esta división';
  end if;

  select * into v_origen from divisiones where id = v_jugador.division_id;

  select * into v_destino from divisiones where id = p_division_destino;
  if not found then
    raise exception 'División destino no encontrada';
  end if;

  if not (
    v_rol = 'admin'
    or (v_rol = 'subcomision' and tiene_acceso_deporte(v_destino.deporte)
                              and tiene_acceso_deporte(v_origen.deporte))
    or (v_rol = 'coordinador' and coalesce(tiene_acceso_division(v_origen.id), false)
                              and coalesce(tiene_acceso_division(v_destino.id), false))
  ) then
    raise exception 'No tenés permiso para mover jugadores entre estas divisiones';
  end if;

  if not v_destino.activa then
    raise exception 'La división destino no está activa';
  end if;
  if v_destino.deporte <> v_origen.deporte then
    raise exception 'La división destino es de otro deporte';
  end if;
  if v_destino.id = v_origen.id then
    raise exception 'El jugador ya está en esa división';
  end if;

  v_nueva_id := _mover_jugador_division(p_jugador_id, p_division_destino, false);
  -- null = la fila se desactivó entre la validación y el lock (otro movimiento
  -- o el pase de temporada en paralelo): no se movió nada.
  if v_nueva_id is null then
    raise exception 'El jugador ya no está activo en esta división; actualizá la lista';
  end if;

  return jsonb_build_object('ok', true, 'jugador_id', v_nueva_id);
end;
$$;


ALTER FUNCTION "public"."mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."noticias_proteger_notificada_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.notificada_at := null;
    else
      new.notificada_at := old.notificada_at;
    end if;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."noticias_proteger_notificada_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pase_de_temporada"("p_temporada" integer DEFAULT (EXTRACT(year FROM ("now"() AT TIME ZONE 'America/Argentina/Buenos_Aires'::"text")))::integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  r             record;
  v_movidos     int := 0;
  v_se_quedan   int := 0;
  v_sin_destino int := 0;
  v_detalle     jsonb := '[]'::jsonb;
begin
  for r in
    select
      j.id            as jugador_id,
      j.nombre_completo,
      d.nombre        as division,
      p_temporada - extract(year from j.fecha_nacimiento)::int as edad,
      d.edad_max,
      coalesce(
        (
          select t.id
          from divisiones t
          where t.activa
            and t.id <> d.id
            and t.deporte = d.deporte
            and t.rama is not distinct from d.rama
            and t.edad_min is not null
            and (p_temporada - extract(year from j.fecha_nacimiento)::int)
                between t.edad_min and t.edad_max
          order by
            case
              when t.linea is not distinct from d.linea then 1
              when t.linea is null then 2
              when t.linea = 'A' then 3
              else 4
            end,
            t.nombre
          limit 1
        ),
        (
          select s.id
          from divisiones s
          where s.id = d.siguiente_division_id
            and s.activa
            and s.deporte = d.deporte
            and (s.edad_max is null
                 or (p_temporada - extract(year from j.fecha_nacimiento)::int) <= s.edad_max)
        )
      ) as destino
    from jugadores j
    join divisiones d on d.id = j.division_id
    where j.activo
      and d.activa
      and d.edad_min is not null
      and j.fecha_nacimiento is not null
    order by d.nombre, j.nombre_completo
  loop
    if r.edad <= r.edad_max then
      v_se_quedan := v_se_quedan + 1;
    elsif r.destino is null then
      v_sin_destino := v_sin_destino + 1;
      if jsonb_array_length(v_detalle) < 200 then
        v_detalle := v_detalle || jsonb_build_object(
          'jugador_id', r.jugador_id,
          'nombre',     r.nombre_completo,
          'division',   r.division
        );
      end if;
    else
      -- null = la fila ya había quedado inactiva (p. ej. otra corrida en paralelo).
      if _mover_jugador_division(r.jugador_id, r.destino, true) is not null then
        v_movidos := v_movidos + 1;
      end if;
    end if;
  end loop;

  return jsonb_build_object(
    'temporada',           p_temporada,
    'movidos',             v_movidos,
    'se_quedan',           v_se_quedan,
    'sin_destino',         v_sin_destino,
    'detalle_sin_destino', v_detalle
  );
end;
$$;


ALTER FUNCTION "public"."pase_de_temporada"("p_temporada" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reclamar_aviso_noticia"("p_noticia_id" "uuid") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_publicada boolean;
  v_notificada timestamptz;
begin
  update noticias
     set notificada_at = now()
   where id = p_noticia_id
     and publicada
     and notificada_at is null;
  if found then
    return 'reclamada';
  end if;

  select publicada, notificada_at into v_publicada, v_notificada
    from noticias
   where id = p_noticia_id;
  if not found then
    return 'no_existe';
  end if;
  if v_notificada is not null then
    return 'ya_notificada';
  end if;
  return 'no_publicada';
end;
$$;


ALTER FUNCTION "public"."reclamar_aviso_noticia"("p_noticia_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reclamar_recordatorios_eventos"("p_ahora" timestamp with time zone DEFAULT "now"(), "p_minutos" integer DEFAULT 30) RETURNS "jsonb"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  WITH reclamados AS (
    UPDATE eventos e
       SET recordatorio_enviado_at = p_ahora
      FROM divisiones d
     WHERE d.id = e.division_id
       AND d.activa
       AND e.tipo IN ('entrenamiento', 'actividad')
       AND NOT e.cancelado
       AND e.hora IS NOT NULL
       AND e.recordatorio_enviado_at IS NULL
       AND (e.fecha + e.hora) AT TIME ZONE 'America/Argentina/Buenos_Aires' > p_ahora
       AND (e.fecha + e.hora) AT TIME ZONE 'America/Argentina/Buenos_Aires'
             <= p_ahora + make_interval(mins => coalesce(p_minutos, 30))
    RETURNING e.id, e.tipo, e.titulo, e.fecha, e.hora, e.lugar, e.division_id,
              d.nombre AS division_nombre, d.deporte
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'evento_id',       r.id,
           'tipo',            r.tipo,
           'titulo',          r.titulo,
           'fecha',           r.fecha,
           'hora',            r.hora,
           'lugar',           r.lugar,
           'division_id',     r.division_id,
           'division_nombre', r.division_nombre,
           'socio_ids', coalesce((
             SELECT jsonb_agg(DISTINCT j.socio_id ORDER BY j.socio_id)
             FROM jugadores j
             WHERE j.division_id = r.division_id
               AND j.activo
               AND j.socio_id IS NOT NULL
               AND socio_habilitado_deporte(j.socio_id, r.deporte)
           ), '[]'::jsonb),
           -- Entrenadores y colaboradores activos con la división asignada
           -- (la clave conserva el nombre histórico).
           'entrenador_profile_ids', coalesce((
             SELECT jsonb_agg(p.id ORDER BY p.id)
             FROM profiles p
             WHERE p.activo
               AND p.roles && ARRAY['entrenador', 'colaborador']::text[]
               AND r.division_id = ANY (p.divisiones)
           ), '[]'::jsonb)
         ) ORDER BY r.fecha, r.hora, r.division_nombre, r.id), '[]'::jsonb)
  FROM reclamados r
$$;


ALTER FUNCTION "public"."reclamar_recordatorios_eventos"("p_ahora" timestamp with time zone, "p_minutos" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."register_push_token"("p_token" "text", "p_plataforma" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  DELETE FROM push_tokens WHERE token = p_token;
  INSERT INTO push_tokens (usuario_id, token, plataforma)
  VALUES (auth.uid(), p_token, p_plataforma);
END;
$$;


ALTER FUNCTION "public"."register_push_token"("p_token" "text", "p_plataforma" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registrar_intento_recupero"("p_claves" "text"[], "p_ventanas" interval[], "p_maximos" integer[]) RETURNS integer
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_n      int := coalesce(cardinality(p_claves), 0);
  v_cuenta int;
BEGIN
  IF v_n < 1 OR v_n > 10
     OR coalesce(cardinality(p_ventanas), -1) <> v_n
     OR coalesce(cardinality(p_maximos), -1) <> v_n THEN
    RAISE EXCEPTION 'registrar_intento_recupero: parámetros inválidos';
  END IF;
  -- Se valida todo antes de contar nada.
  FOR i IN 1..v_n LOOP
    IF p_claves[i] IS NULL OR p_claves[i] = '' OR p_ventanas[i] IS NULL OR p_maximos[i] IS NULL
       OR p_ventanas[i] <= interval '0' OR p_ventanas[i] > interval '1 day' OR p_maximos[i] < 1 THEN
      RAISE EXCEPTION 'registrar_intento_recupero: parámetros inválidos';
    END IF;
  END LOOP;

  FOR i IN 1..v_n LOOP
    INSERT INTO public.recupero_intentos AS r (clave, inicio_at, cuenta)
    VALUES (p_claves[i], now(), 1)
    ON CONFLICT (clave) DO UPDATE SET
      inicio_at = CASE WHEN r.inicio_at <= now() - p_ventanas[i] THEN now() ELSE r.inicio_at END,
      cuenta    = CASE WHEN r.inicio_at <= now() - p_ventanas[i] THEN 1
                       ELSE least(r.cuenta + 1, p_maximos[i] + 1) END
    RETURNING cuenta INTO v_cuenta;

    IF v_cuenta > p_maximos[i] THEN
      RETURN i;
    END IF;
  END LOOP;

  RETURN 0;
END;
$$;


ALTER FUNCTION "public"."registrar_intento_recupero"("p_claves" "text"[], "p_ventanas" interval[], "p_maximos" integer[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resumen_cobranzas_eventos"("p_ids" "uuid"[]) RETURNS TABLE("evento_id" "uuid", "jugadores" integer, "pagados" integer, "cobrado" numeric)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
#variable_conflict use_column
DECLARE
  v_rol  text := get_rol();
  v_uid  uuid := auth.uid();
  v_divs uuid[] := '{}';
BEGIN
  IF v_rol IS NULL OR v_rol NOT IN ('admin', 'subcomision', 'manager') THEN
    RETURN;
  END IF;

  IF v_rol = 'manager' THEN
    SELECT coalesce(p.divisiones, '{}') INTO v_divs FROM profiles p WHERE p.id = v_uid;
    v_divs := coalesce(v_divs, '{}');
  END IF;

  RETURN QUERY
  WITH ev AS (
    SELECT ef.id AS ev_id, evento_financiero_es_global(ef.id) AS es_global
    FROM eventos_financieros ef
    WHERE ef.id = ANY (coalesce(p_ids, '{}'::uuid[]))
      AND (
        v_rol = 'admin'
        OR (v_rol = 'subcomision' AND evento_financiero_visible_subcomision(ef.id))
        OR (
          v_rol = 'manager'
          AND (
            ef.creado_por = v_uid
            OR evento_financiero_es_global(ef.id)
            OR evento_financiero_toca_mis_divisiones(ef.id)
          )
        )
      )
  ),
  jug AS (
    SELECT ev.ev_id, j.id AS jug_id
    FROM ev
    JOIN jugadores j ON j.activo
    JOIN divisiones d ON d.id = j.division_id
    WHERE (
        ev.es_global
        OR EXISTS (
          SELECT 1 FROM eventos_financieros_divisiones efd
          WHERE efd.evento_financiero_id = ev.ev_id
            AND efd.division_id = j.division_id
        )
      )
      AND (
        v_rol = 'admin'
        OR (v_rol = 'manager' AND j.division_id = ANY (v_divs))
        OR (v_rol = 'subcomision' AND coalesce(tiene_acceso_deporte(d.deporte), false))
      )
  )
  SELECT
    ev.ev_id,
    count(jug.jug_id)::integer,
    count(c.id)::integer,
    coalesce(sum(c.monto), 0)::numeric
  FROM ev
  LEFT JOIN jug ON jug.ev_id = ev.ev_id
  LEFT JOIN cobranzas c
    ON c.evento_financiero_id = ev.ev_id
   AND c.jugador_id = jug.jug_id
   AND c.estado = 'pagado'
  GROUP BY ev.ev_id;
END;
$$;


ALTER FUNCTION "public"."resumen_cobranzas_eventos"("p_ids" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resumen_egresos_evento"("p_evento_id" "uuid") RETURNS TABLE("total_cobrado" numeric, "total_egresos" numeric)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_rol text := get_rol();
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM eventos_financieros ef
    WHERE ef.id = p_evento_id
      AND (
        v_rol = 'admin'
        OR (v_rol = 'subcomision' AND evento_financiero_visible_subcomision(ef.id))
        OR (
          v_rol = 'manager'
          AND (
            ef.creado_por = auth.uid()
            OR evento_financiero_es_global(ef.id)
            OR evento_financiero_toca_mis_divisiones(ef.id)
          )
        )
      )
  ) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    coalesce((SELECT sum(c.monto) FROM cobranzas c
              WHERE c.evento_financiero_id = p_evento_id
                AND c.estado = 'pagado'
                AND (v_rol IS DISTINCT FROM 'subcomision'
                     OR cobranza_permitida_subcomision(c.evento_financiero_id, c.jugador_id, false))), 0)::numeric,
    coalesce((SELECT sum(e.monto) FROM egresos_evento e
              WHERE e.evento_financiero_id = p_evento_id), 0)::numeric;
END;
$$;


ALTER FUNCTION "public"."resumen_egresos_evento"("p_evento_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
begin
  new.updated_at = now();
  return new;
end;
$$;


ALTER FUNCTION "public"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."socio_habilitado_deporte"("p_socio_id" "uuid", "p_deporte" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM socio_servicios ss
    JOIN servicios_opcionales so ON so.id = ss.servicio_id
    WHERE ss.socio_id = p_socio_id
      AND so.activo
      AND so.nombre ILIKE '%' || p_deporte || '%'
  ) OR EXISTS (
    SELECT 1 FROM socios s
    JOIN categorias_socio cs ON cs.id = s.categoria_id
    WHERE s.id = p_socio_id
      AND cs.nombre ILIKE 'becado%'
      AND cs.nombre ILIKE '%' || p_deporte || '%'
  )
$$;


ALTER FUNCTION "public"."socio_habilitado_deporte"("p_socio_id" "uuid", "p_deporte" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sync_evento_financiero_division"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  IF NEW.division_id IS NOT NULL THEN
    INSERT INTO eventos_financieros_divisiones (evento_financiero_id, division_id)
    VALUES (NEW.id, NEW.division_id)
    ON CONFLICT DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."sync_evento_financiero_division"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sync_profile_dni"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  UPDATE profiles SET dni = NEW.dni WHERE id = NEW.profile_id AND dni IS DISTINCT FROM NEW.dni;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."sync_profile_dni"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_ahora"() RETURNS timestamp with time zone
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  select now()
$$;


ALTER FUNCTION "public"."tenis_ahora"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_audiencia_novedades"() RETURNS SETOF "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select s.id
  from socios s
  where tenis_es_socio_activo(s.id)
    and (socio_habilitado_deporte(s.id, 'tenis')
      or exists (
        select 1 from tenis_reserva_jugadores j
        join tenis_reservas r on r.id = j.reserva_id
        where j.socio_id = s.id
          and r.estado not in ('vencida', 'pendiente_confirmacion')
          and r.inicio >= tenis_ahora() - interval '120 days'))
$$;


ALTER FUNCTION "public"."tenis_audiencia_novedades"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_aviso"("p_reserva_id" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object(
    'reserva_id',    r.id,
    'cancha_nombre', c.nombre,
    'inicio',        r.inicio,
    'fin',           r.fin,
    'modalidad',     r.modalidad,
    'origen',        r.origen,
    'estado',        r.estado,
    'motivo',        r.cancelacion_motivo,
    'titular', jsonb_build_object(
      'socio_id',    r.titular_socio_id,
      'profile_id',  (select s.profile_id from socios s where s.id = r.titular_socio_id),
      'invitado_id', r.titular_invitado_id,
      'nombre',      tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id),
      'email',       (select i.email from tenis_invitados i where i.id = r.titular_invitado_id)
    )
  )
  from tenis_reservas r
  join tenis_canchas c on c.id = r.cancha_id
  where r.id = p_reserva_id
$$;


ALTER FUNCTION "public"."tenis_aviso"("p_reserva_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_gestores_marcar"("p_resultados" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare
  v_ahora timestamptz := tenis_ahora();
  v_e     jsonb;
  v_id    uuid;
  v_res   text;
  v_int   int;
  v_out   jsonb := jsonb_build_object('actualizados', 0, 'entregados', 0, 'sin_dispositivo', 0,
                                      'con_error', 0, 'agotados', 0);
  v_clave text;
begin
  if p_resultados is null or jsonb_typeof(p_resultados) <> 'array' then
    perform tenis_error('parametros');
  end if;

  for v_e in select e from jsonb_array_elements(p_resultados) e loop
    v_id  := case when v_e->>'id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                  then (v_e->>'id')::uuid end;
    v_res := v_e->>'resultado';
    continue when v_id is null or v_res is null or v_res not in ('entregado', 'sin_dispositivo', 'error');

    if v_res = 'entregado' then
      update tenis_avisos_gestores
         set enviado_at = v_ahora, error = null, reclamado_at = null
       where id = v_id and enviado_at is null and descartado_at is null;
      v_clave := 'entregados';
    elsif v_res = 'sin_dispositivo' then
      update tenis_avisos_gestores
         set descartado_at = v_ahora, descarte = 'sin_dispositivo', reclamado_at = null
       where id = v_id and enviado_at is null and descartado_at is null;
      v_clave := 'sin_dispositivo';
    else
      update tenis_avisos_gestores
         set error = left(coalesce(nullif(v_e->>'error', ''), 'error'), 500),
             reclamado_at = null,
             descartado_at = case when intentos >= 3 then v_ahora end,
             descarte = case when intentos >= 3 then 'reintentos_agotados' end
       where id = v_id and enviado_at is null and descartado_at is null
      returning intentos into v_int;
      v_clave := case when v_int >= 3 then 'agotados' else 'con_error' end;
    end if;

    if found then
      v_out := v_out
        || jsonb_build_object('actualizados', (v_out->>'actualizados')::int + 1)
        || jsonb_build_object(v_clave, (v_out->>v_clave)::int + 1);
    end if;
  end loop;

  return v_out;
end;
$_$;


ALTER FUNCTION "public"."tenis_avisos_gestores_marcar"("p_resultados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_gestores_reclamar"("p_limite" integer DEFAULT 200) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ahora       timestamptz := tenis_ahora();
  v_descartados int := 0;
  v_n           int;
  v_avisos      jsonb;
begin
  update tenis_avisos_gestores a
     set descartado_at = v_ahora, descarte = 'turno_pasado'
    from tenis_reservas r
   where r.id = a.reserva_id
     and a.enviado_at is null and a.descartado_at is null
     and r.fin <= v_ahora;
  get diagnostics v_n = row_count;
  v_descartados := v_descartados + v_n;

  update tenis_avisos_gestores a
     set descartado_at = v_ahora, descarte = 'sin_permiso'
   where a.enviado_at is null and a.descartado_at is null
     and not tenis_perfil_gestor(a.profile_id);
  get diagnostics v_n = row_count;
  v_descartados := v_descartados + v_n;

  with libres as (
    select a.id
    from tenis_avisos_gestores a
    where a.enviado_at is null and a.descartado_at is null
      and (a.reclamado_at is null or a.reclamado_at <= v_ahora - interval '10 minutes')
    order by a.created_at
    limit greatest(coalesce(p_limite, 200), 1)
    for update skip locked
  ), reclamados as (
    update tenis_avisos_gestores a
       set reclamado_at = v_ahora, intentos = a.intentos + 1
      from libres l
     where a.id = l.id
    returning a.id, a.reserva_id, a.profile_id, a.motivo
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id',               c.id,
           'reserva_id',       c.reserva_id,
           'profile_id',       c.profile_id,
           'motivo',           c.motivo,
           'titular_nombre',   tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id),
           'cancha',           k.nombre,
           'inicio',           r.inicio,
           'anticipacion_min', r.cancelacion_anticipacion_min
         ) order by r.inicio, c.id), '[]'::jsonb)
    into v_avisos
  from reclamados c
  join tenis_reservas r on r.id = c.reserva_id
  left join tenis_canchas k on k.id = r.cancha_id;

  return jsonb_build_object('descartados', v_descartados, 'avisos', v_avisos);
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_gestores_reclamar"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_gestores_tg_cancelada"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_horas int := (select c.aviso_cancelacion_horas from tenis_config c where c.id);
begin
  if coalesce(v_horas, 0) = 0
     or new.cancelada_por is null
     or tenis_cancelado_por_tipo(new.cancelada_por, new.titular_socio_id) <> 'titular'
     or tenis_perfil_staff(new.cancelada_por)
     or new.inicio - coalesce(new.cancelada_at, tenis_ahora()) >= make_interval(hours => v_horas) then
    return null;
  end if;

  insert into tenis_avisos_gestores (reserva_id, profile_id)
  select new.id, p.id
  from profiles p
  where tenis_perfil_gestor(p.id)
    and p.id is distinct from new.cancelada_por
  on conflict (reserva_id, profile_id, motivo) do nothing;
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_gestores_tg_cancelada"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_encolar"("p_reserva_id" "uuid", "p_socio_id" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  insert into tenis_avisos_jugadores (reserva_id, socio_id, motivo)
  select j.reserva_id, j.socio_id, 'agregado'
  from tenis_reserva_jugadores j
  join tenis_reservas r on r.id = j.reserva_id
  where j.reserva_id = p_reserva_id
    and (p_socio_id is null or j.socio_id = p_socio_id)
    and j.socio_id is not null
    and not j.es_titular
    and j.socio_id is distinct from r.titular_socio_id
    and r.origen <> 'extension'
    and r.estado in ('pendiente_comprobante', 'confirmada')
  on conflict (reserva_id, socio_id) where motivo = 'agregado' do nothing
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_encolar"("p_reserva_id" "uuid", "p_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_marcar"("p_resultados" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare
  v_ahora timestamptz := tenis_ahora();
  v_e     jsonb;
  v_id    uuid;
  v_res   text;
  v_int   int;
  v_out   jsonb := jsonb_build_object('actualizados', 0, 'entregados', 0, 'sin_dispositivo', 0,
                                      'con_error', 0, 'agotados', 0);
  v_clave text;
begin
  if p_resultados is null or jsonb_typeof(p_resultados) <> 'array' then
    perform tenis_error('parametros');
  end if;

  for v_e in select e from jsonb_array_elements(p_resultados) e loop
    v_id  := case when v_e->>'id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                  then (v_e->>'id')::uuid end;
    v_res := v_e->>'resultado';
    continue when v_id is null or v_res is null or v_res not in ('entregado', 'sin_dispositivo', 'error');

    if v_res = 'entregado' then
      update tenis_avisos_jugadores
         set enviado_at = v_ahora, error = null, reclamado_at = null
       where id = v_id and enviado_at is null and descartado_at is null;
      v_clave := 'entregados';
    elsif v_res = 'sin_dispositivo' then
      update tenis_avisos_jugadores
         set descartado_at = v_ahora, descarte = 'sin_dispositivo', reclamado_at = null
       where id = v_id and enviado_at is null and descartado_at is null;
      v_clave := 'sin_dispositivo';
    else
      update tenis_avisos_jugadores
         set error = left(coalesce(nullif(v_e->>'error', ''), 'error'), 500),
             reclamado_at = null,
             descartado_at = case when intentos >= 3 then v_ahora end,
             descarte = case when intentos >= 3 then 'reintentos_agotados' end
       where id = v_id and enviado_at is null and descartado_at is null
      returning intentos into v_int;
      v_clave := case when v_int >= 3 then 'agotados' else 'con_error' end;
    end if;

    if found then
      v_out := v_out
        || jsonb_build_object('actualizados', (v_out->>'actualizados')::int + 1)
        || jsonb_build_object(v_clave, (v_out->>v_clave)::int + 1);
    end if;
  end loop;

  return v_out;
end;
$_$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_marcar"("p_resultados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_reclamar"("p_limite" integer DEFAULT 200) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ahora       timestamptz := tenis_ahora();
  v_descartados int := 0;
  v_n           int;
  v_avisos      jsonb;
begin
  update tenis_avisos_jugadores a
     set descartado_at = v_ahora,
         descarte = case when r.estado not in ('pendiente_comprobante', 'confirmada') then 'reserva_inactiva'
                         else 'turno_pasado' end
    from tenis_reservas r
   where r.id = a.reserva_id
     and a.enviado_at is null and a.descartado_at is null
     and (r.estado not in ('pendiente_comprobante', 'confirmada') or r.fin <= v_ahora);
  get diagnostics v_n = row_count;
  v_descartados := v_descartados + v_n;

  update tenis_avisos_jugadores a
     set descartado_at = v_ahora, descarte = 'jugador_quitado'
   where a.enviado_at is null and a.descartado_at is null
     and not exists (
       select 1 from tenis_reserva_jugadores j
       where j.reserva_id = a.reserva_id and j.socio_id = a.socio_id and not j.es_titular
     );
  get diagnostics v_n = row_count;
  v_descartados := v_descartados + v_n;

  with libres as (
    select a.id
    from tenis_avisos_jugadores a
    where a.enviado_at is null and a.descartado_at is null
      and (a.reclamado_at is null or a.reclamado_at <= v_ahora - interval '10 minutes')
    order by a.created_at
    limit greatest(coalesce(p_limite, 200), 1)
    for update skip locked
  ), reclamados as (
    update tenis_avisos_jugadores a
       set reclamado_at = v_ahora, intentos = a.intentos + 1
      from libres l
     where a.id = l.id
    returning a.id, a.reserva_id, a.socio_id, a.motivo
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id',             c.id,
           'reserva_id',     c.reserva_id,
           'socio_id',       c.socio_id,
           'motivo',         c.motivo,
           'titular_nombre', tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id),
           'cancha',         k.nombre,
           'inicio',         r.inicio,
           'modalidad',      r.modalidad
         ) order by r.inicio, c.id), '[]'::jsonb)
    into v_avisos
  from reclamados c
  join tenis_reservas r on r.id = c.reserva_id
  left join tenis_canchas k on k.id = r.cancha_id;

  return jsonb_build_object('descartados', v_descartados, 'avisos', v_avisos);
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_reclamar"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_tg_cambio"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.origen = 'extension' or new.estado not in ('pendiente_comprobante', 'confirmada') then
    return null;
  end if;

  update tenis_avisos_jugadores a
     set descartado_at = tenis_ahora(), descarte = 'reemplazado', reclamado_at = null
   where a.reserva_id = new.id and a.motivo = 'cambio'
     and a.enviado_at is null and a.descartado_at is null;

  insert into tenis_avisos_jugadores (reserva_id, socio_id, motivo)
  select j.reserva_id, j.socio_id, 'cambio'
  from tenis_reserva_jugadores j
  where j.reserva_id = new.id
    and j.socio_id is not null
    and not j.es_titular
    and j.socio_id is distinct from new.titular_socio_id
    -- Un "te sumaron" sin mandar ni reclamar (o con el reclamo vencido, la misma regla de
    -- 10 minutos de tenis_avisos_jugadores_reclamar) se arma al reclamar: ya va a mostrar el
    -- turno nuevo. Si tenis-cron ya lo reclamó, el texto tiene el turno viejo: va el cambio.
    and not exists (
      select 1 from tenis_avisos_jugadores a
      where a.reserva_id = j.reserva_id and a.socio_id = j.socio_id and a.motivo = 'agregado'
        and a.enviado_at is null and a.descartado_at is null
        and (a.reclamado_at is null or a.reclamado_at <= tenis_ahora() - interval '10 minutes')
    );
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_tg_cambio"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_tg_confirmada"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  perform tenis_avisos_jugadores_encolar(new.id);
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_tg_confirmada"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_tg_delete"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if old.socio_id is not null then
    delete from tenis_avisos_jugadores a
     where a.reserva_id = old.reserva_id
       and a.socio_id = old.socio_id
       and a.enviado_at is null
       and a.descartado_at is null;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_tg_delete"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_avisos_jugadores_tg_insert"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.socio_id is not null and not new.es_titular then
    perform tenis_avisos_jugadores_encolar(new.reserva_id, new.socio_id);
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_avisos_jugadores_tg_insert"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_bloque_borrar"("p_id" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  delete from tenis_bloques where id = p_id;
  if not found then
    perform tenis_error('bloque_inexistente');
  end if;
  return true;
end;
$$;


ALTER FUNCTION "public"."tenis_bloque_borrar"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_bloque_guardar"("p" "jsonb") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_id        uuid;
  v_cancha    uuid;
  v_dia       int;
  v_fecha     date;
  v_vig_desde date;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    perform tenis_error('parametros');
  end if;

  begin
    v_id        := nullif(p->>'id', '')::uuid;
    v_cancha    := nullif(p->>'cancha_id', '')::uuid;
    v_dia       := nullif(p->>'dia_semana', '')::int;
    v_fecha     := nullif(p->>'fecha', '')::date;
    v_vig_desde := nullif(p->>'vigente_desde', '')::date;
    if v_dia is not null and v_vig_desde is null then
      v_vig_desde := tenis_hoy();
    end if;

    if v_cancha is not null and not exists (select 1 from tenis_canchas c where c.id = v_cancha) then
      perform tenis_error('cancha_inexistente');
    end if;

    if v_id is null then
      insert into tenis_bloques (cancha_id, tipo, titulo, dia_semana, fecha, hora_desde, hora_hasta,
                                 vigente_desde, vigente_hasta, activo, creado_por)
      values (v_cancha, p->>'tipo', btrim(p->>'titulo'), v_dia, v_fecha,
              (p->>'hora_desde')::time, (p->>'hora_hasta')::time,
              v_vig_desde, nullif(p->>'vigente_hasta', '')::date,
              coalesce((p->>'activo')::boolean, true), auth.uid())
      returning id into v_id;
    else
      update tenis_bloques set
        cancha_id     = v_cancha,
        tipo          = p->>'tipo',
        titulo        = btrim(p->>'titulo'),
        dia_semana    = v_dia,
        fecha         = v_fecha,
        hora_desde    = (p->>'hora_desde')::time,
        hora_hasta    = (p->>'hora_hasta')::time,
        vigente_desde = v_vig_desde,
        vigente_hasta = nullif(p->>'vigente_hasta', '')::date,
        activo        = coalesce((p->>'activo')::boolean, activo)
      where id = v_id;
      if not found then
        perform tenis_error('bloque_inexistente');
      end if;
    end if;
  exception
    when check_violation or not_null_violation or invalid_text_representation
         or invalid_datetime_format or datetime_field_overflow then
      perform tenis_error('bloque_invalido');
  end;

  return v_id;
end;
$$;


ALTER FUNCTION "public"."tenis_bloque_guardar"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_bloqueo_puntual"("p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text" DEFAULT 'no_disponible'::"text", "p_titulo" "text" DEFAULT 'No disponible'::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_fecha  date;
  v_hasta  time;
  v_bloque uuid;
  v_ids    uuid[];
  v_c      uuid;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p_desde is null or p_hasta is null or p_hasta <= p_desde
     or tenis_local(p_hasta - interval '1 microsecond')::date <> tenis_local(p_desde)::date then
    perform tenis_error('bloque_invalido');
  end if;
  if p_cancha_id is not null and not exists (select 1 from tenis_canchas c where c.id = p_cancha_id) then
    perform tenis_error('cancha_inexistente');
  end if;

  -- Mismo lock que toma una reserva en curso: ninguna se cuela entre el bloque y la cancelación.
  for v_c in select c.id from tenis_canchas c
              where p_cancha_id is null or c.id = p_cancha_id order by c.id loop
    perform tenis_lock('cancha:' || v_c::text);
  end loop;

  v_fecha := tenis_local(p_desde)::date;
  v_hasta := case when tenis_local(p_hasta)::date > v_fecha then '24:00'::time
                  else tenis_local(p_hasta)::time end;

  begin
    insert into tenis_bloques (cancha_id, tipo, titulo, fecha, hora_desde, hora_hasta, creado_por)
    values (p_cancha_id, coalesce(p_tipo, 'no_disponible'),
            coalesce(nullif(btrim(p_titulo), ''), 'No disponible'),
            v_fecha, tenis_local(p_desde)::time, v_hasta, auth.uid())
    returning id into v_bloque;
  exception when check_violation then
    perform tenis_error('bloque_invalido');
  end;

  with canceladas as (
    update tenis_reservas r
       set estado = 'cancelada',
           cancelada_por = auth.uid(),
           cancelada_at = tenis_ahora(),
           cancelacion_motivo = coalesce(nullif(btrim(p_titulo), ''), 'No disponible'),
           hold_vence_at = null
     where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada')
       and r.fin > tenis_ahora()
       and (p_cancha_id is null or r.cancha_id = p_cancha_id)
       and r.rango && tstzrange(p_desde, p_hasta, '[)')
    returning r.id
  )
  select coalesce(array_agg(id), '{}') into v_ids from canceladas;

  return jsonb_build_object(
    'bloque_id',           v_bloque,
    'reservas_canceladas', to_jsonb(v_ids),
    'reservas', coalesce((select jsonb_agg(tenis_aviso(x)) from unnest(v_ids) x), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_bloqueo_puntual"("p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_bloqueo_puntual_editar"("p_id" "uuid", "p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_fecha  date;
  v_hasta  time;
  v_titulo text := coalesce(nullif(btrim(p_titulo), ''), 'No disponible');
  v_ids    uuid[];
  v_c      uuid;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p_id is null or not exists (select 1 from tenis_bloques b where b.id = p_id) then
    perform tenis_error('bloque_inexistente');
  end if;
  -- Un bloque fijo (dia_semana) se edita con tenis_bloque_guardar.
  if not exists (select 1 from tenis_bloques b where b.id = p_id and b.fecha is not null) then
    perform tenis_error('bloque_invalido');
  end if;
  if p_desde is null or p_hasta is null or p_hasta <= p_desde
     or tenis_local(p_hasta - interval '1 microsecond')::date <> tenis_local(p_desde)::date then
    perform tenis_error('bloque_invalido');
  end if;
  if p_cancha_id is not null and not exists (select 1 from tenis_canchas c where c.id = p_cancha_id) then
    perform tenis_error('cancha_inexistente');
  end if;

  -- Mismo lock que toma una reserva en curso: ninguna se cuela entre el bloque y la cancelación.
  for v_c in select c.id from tenis_canchas c
              where p_cancha_id is null or c.id = p_cancha_id order by c.id loop
    perform tenis_lock('cancha:' || v_c::text);
  end loop;

  v_fecha := tenis_local(p_desde)::date;
  v_hasta := case when tenis_local(p_hasta)::date > v_fecha then '24:00'::time
                  else tenis_local(p_hasta)::time end;

  begin
    update tenis_bloques set
      cancha_id  = p_cancha_id,
      tipo       = coalesce(p_tipo, 'no_disponible'),
      titulo     = v_titulo,
      fecha      = v_fecha,
      hora_desde = tenis_local(p_desde)::time,
      hora_hasta = v_hasta
    where id = p_id and fecha is not null;
    if not found then
      -- Borrado entre la validación y el lock.
      perform tenis_error('bloque_inexistente');
    end if;
  exception when check_violation then
    perform tenis_error('bloque_invalido');
  end;

  with canceladas as (
    update tenis_reservas r
       set estado = 'cancelada',
           cancelada_por = auth.uid(),
           cancelada_at = tenis_ahora(),
           cancelacion_motivo = v_titulo,
           hold_vence_at = null
     where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada')
       and r.fin > tenis_ahora()
       and (p_cancha_id is null or r.cancha_id = p_cancha_id)
       and r.rango && tstzrange(p_desde, p_hasta, '[)')
    returning r.id
  )
  select coalesce(array_agg(id), '{}') into v_ids from canceladas;

  return jsonb_build_object(
    'bloque_id',           p_id,
    'reservas_canceladas', to_jsonb(v_ids),
    'reservas', coalesce((select jsonb_agg(tenis_aviso(x)) from unnest(v_ids) x), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_bloqueo_puntual_editar"("p_id" "uuid", "p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_bloques_dia"("p_fecha" "date") RETURNS TABLE("bloque_id" "uuid", "cancha_id" "uuid", "tipo" "text", "titulo" "text", "recurrente" boolean, "inicio" timestamp with time zone, "fin" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select b.id, c.id, b.tipo, b.titulo, b.dia_semana is not null,
         tenis_ts(p_fecha, b.hora_desde),
         case when b.hora_hasta = '24:00'::time then tenis_ts(p_fecha + 1, '00:00')
              else tenis_ts(p_fecha, b.hora_hasta) end
  from tenis_bloques b
  join tenis_canchas c on c.activa and (b.cancha_id is null or b.cancha_id = c.id)
  where b.activo
    and (b.fecha = p_fecha
      or (b.dia_semana = extract(isodow from p_fecha)::int
          and (b.vigente_desde is null or p_fecha >= b.vigente_desde)
          and (b.vigente_hasta is null or p_fecha <= b.vigente_hasta)))
$$;


ALTER FUNCTION "public"."tenis_bloques_dia"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_buscar_jugadores"("p_q" "text") RETURNS TABLE("socio_id" "uuid", "nombre" "text", "numero_socio" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
#variable_conflict use_column
declare
  v_q     text := btrim(regexp_replace(coalesce(p_q, ''), '\s+', ' ', 'g'));
  v_dni   text := tenis_norm_dni(p_q);
  v_yo    uuid := get_socio_id();
  v_hoy   date := tenis_hoy();
  v_moros boolean := (select c.bloquear_morosos from tenis_config c where c.id);
begin
  if v_yo is null and not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if length(v_q) < 2 then
    return;
  end if;

  return query
  select s.id, tenis_nombre_socio(s.id), s.numero_socio
  from socios s
  left join profiles p on p.id = s.profile_id
  left join categorias_socio cs on cs.id = s.categoria_id
  where s.estado <> 'inactivo'
    and coalesce(cs.nombre, '') <> 'Cliente Gimnasio'
    and (v_yo is null or s.id <> v_yo)
    and not (v_moros and coalesce(s.semaforo, '') = 'rojo')
    and not tenis_suspendido(s.id, null, v_hoy)
    and (
      s.numero_socio = v_q
      or (v_dni is not null and length(v_dni) >= 6 and tenis_norm_dni(s.dni) = v_dni)
      or not exists (
        select 1 from unnest(string_to_array(v_q, ' ')) w
        where w <> ''
          and position(lower(unaccent(w)) in
                       lower(unaccent(coalesce(nullif(btrim(s.nombre_padron), ''), p.nombre, '')))) = 0
      )
    )
  order by 2
  limit 20;
end;
$$;


ALTER FUNCTION "public"."tenis_buscar_jugadores"("p_q" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cancelacion_tg"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  new.cancelacion_anticipacion_min :=
    floor(extract(epoch from (new.inicio - coalesce(new.cancelada_at, tenis_ahora()))) / 60)::int;
  return new;
end;
$$;


ALTER FUNCTION "public"."tenis_cancelacion_tg"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_canceladas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text" DEFAULT NULL::"text", "p_motivo" "text" DEFAULT NULL::"text", "p_cancelado_por" "text" DEFAULT NULL::"text", "p_limit" integer DEFAULT 50, "p_offset" integer DEFAULT 0) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare
  v_q     text := nullif(btrim(coalesce(p_q, '')), '');
  v_mot   text := nullif(btrim(coalesce(p_motivo, '')), '');
  v_total int;
  v_items jsonb;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if p_cancelado_por is not null and p_cancelado_por not in ('titular', 'staff', 'sistema') then
    perform tenis_error('parametros');
  end if;

  with base as (
    select r.id, r.cancelada_at, r.inicio
    from tenis_reservas r
    where r.estado = 'cancelada'
      and (p_desde is null or r.inicio >= tenis_ts(p_desde, '00:00'))
      and (p_hasta is null or r.inicio <  tenis_ts(p_hasta + 1, '00:00'))
      and (v_mot is null or lower(unaccent(coalesce(r.cancelacion_motivo, ''))) like '%' || lower(unaccent(v_mot)) || '%')
      and (p_cancelado_por is null or tenis_cancelado_por_tipo(r.cancelada_por, r.titular_socio_id) = p_cancelado_por)
      and (v_q is null or tenis_reserva_coincide(r.id, v_q))
  )
  select (select count(*) from base),
         coalesce((
           select jsonb_agg(tenis_reserva_item_staff(p.id) || jsonb_build_object(
                    'cancelado_por_nombre',         tenis_nombre_perfil(r.cancelada_por),
                    'cancelado_por_tipo',           tenis_cancelado_por_tipo(r.cancelada_por, r.titular_socio_id),
                    'cancelacion_anticipacion_min', r.cancelacion_anticipacion_min)
                  order by p.cancelada_at desc nulls last, p.inicio desc, p.id)
           from (select * from base
                 order by cancelada_at desc nulls last, inicio desc, id
                 limit least(greatest(coalesce(p_limit, 50), 1), 500)
                 offset greatest(coalesce(p_offset, 0), 0)) p
           join tenis_reservas r on r.id = p.id), '[]'::jsonb)
    into v_total, v_items;

  return jsonb_build_object('total', v_total, 'items', v_items);
end;
$$;


ALTER FUNCTION "public"."tenis_canceladas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_motivo" "text", "p_cancelado_por" "text", "p_limit" integer, "p_offset" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cancelado_por_tipo"("p_cancelada_por" "uuid", "p_titular_socio_id" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case
    when p_cancelada_por is null then 'sistema'
    when exists (select 1 from socios s where s.id = p_titular_socio_id and s.profile_id = p_cancelada_por) then 'titular'
    else 'staff' end
$$;


ALTER FUNCTION "public"."tenis_cancelado_por_tipo"("p_cancelada_por" "uuid", "p_titular_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cancelar"("p_reserva_id" "uuid", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_r      tenis_reservas%rowtype;
  v_staff  boolean := es_canchero();
  v_socio  uuid := get_socio_id();
  v_horas  int := (select c.cancelacion_horas from tenis_config c where c.id);
  v_ahora  timestamptz := tenis_ahora();
begin
  select * into v_r from tenis_reservas where id = p_reserva_id for update;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;

  if not v_staff then
    if v_socio is null or v_r.titular_socio_id is distinct from v_socio then
      perform tenis_error('no_autorizado');
    end if;
    if v_r.estado <> 'confirmada' then
      perform tenis_error('estado_invalido');
    end if;
    if v_r.inicio - make_interval(hours => v_horas) < v_ahora then
      perform tenis_error('fuera_de_plazo');
    end if;
  else
    if v_r.estado not in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada') then
      perform tenis_error('estado_invalido');
    end if;
    if v_r.fin <= v_ahora then
      perform tenis_error('reserva_finalizada');
    end if;
  end if;

  update tenis_reservas
     set estado = 'cancelada',
         cancelada_por = auth.uid(),
         cancelada_at = v_ahora,
         cancelacion_motivo = nullif(btrim(p_motivo), ''),
         hold_vence_at = null
   where id = p_reserva_id;

  return tenis_aviso(p_reserva_id);
end;
$$;


ALTER FUNCTION "public"."tenis_cancelar"("p_reserva_id" "uuid", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cancelar_varias"("p_ids" "uuid"[], "p_motivo" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_id   uuid;
  v_canc jsonb := '[]'::jsonb;
  v_omit jsonb := '[]'::jsonb;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p_ids is null or coalesce(array_length(p_ids, 1), 0) = 0 or array_length(p_ids, 1) > 200 then
    perform tenis_error('parametros');
  end if;

  for v_id in select distinct x from unnest(p_ids) x where x is not null order by x loop
    begin
      v_canc := v_canc || jsonb_build_array(tenis_cancelar(v_id, p_motivo));
    exception when sqlstate 'P0001' then
      v_omit := v_omit || jsonb_build_array(jsonb_build_object('reserva_id', v_id, 'codigo', sqlerrm));
    end;
  end loop;

  return jsonb_build_object('canceladas', v_canc, 'omitidas', v_omit);
end;
$$;


ALTER FUNCTION "public"."tenis_cancelar_varias"("p_ids" "uuid"[], "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cargo_jugador"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_excluir_reserva" "uuid" DEFAULT NULL::"uuid") RETURNS TABLE("cargo" integer, "motivo" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
#variable_conflict use_column
declare
  v_fecha date := tenis_local(p_inicio)::date;
begin
  if p_modalidad is null or p_modalidad not in ('singles', 'dobles') then
    perform tenis_error('modalidad_invalida');
  end if;
  if (p_socio_id is not null and p_invitado_id is not null) or p_inicio is null then
    perform tenis_error('parametros');
  end if;

  if p_socio_id is null and p_invitado_id is null then
    return query select tenis_precio(true, p_modalidad), 'a_designar'::text;
    return;
  end if;

  if p_invitado_id is not null then
    return query select tenis_precio(false, p_modalidad), 'no_socio'::text;
    return;
  end if;

  if socio_habilitado_deporte(p_socio_id, 'tenis') then
    if exists (
      select 1
      from tenis_reserva_jugadores j
      join tenis_reservas r on r.id = j.reserva_id
      where j.socio_id = p_socio_id
        and r.estado not in ('cancelada', 'vencida')
        and (p_excluir_reserva is null or r.id <> p_excluir_reserva)
        and r.inicio >= tenis_ts(v_fecha, '00:00')
        and r.inicio <  tenis_ts(v_fecha + 1, '00:00')
    ) then
      return query select tenis_precio(true, p_modalidad), 'turno_extra'::text;
    else
      return query select 0, 'carnet_gratis'::text;
    end if;
    return;
  end if;

  return query select tenis_precio(true, p_modalidad), 'socio'::text;
end;
$$;


ALTER FUNCTION "public"."tenis_cargo_jugador"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_excluir_reserva" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_checkin"("p_dni" "text" DEFAULT NULL::"text", "p_numero_socio" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_dni     text := tenis_norm_dni(p_dni);
  v_numero  text := nullif(btrim(coalesce(p_numero_socio, '')), '');
  v_ahora   timestamptz := tenis_ahora();
  v_socio   socios%rowtype;
  v_inv     uuid;
  v_persona jsonb;
  v_susp    boolean;
  v_j       tenis_reserva_jugadores%rowtype;
  v_estado  text;
  v_res     text;
  v_propio  int;
  v_ad      jsonb := '[]'::jsonb;
  v_ad_pend int := 0;
  v_r       tenis_reservas%rowtype;
  v_fecha   date;
  v_carnet  boolean := false;
  v_turnos  int;
  v_turno_n int;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if (p_dni is null) = (v_numero is null) then
    perform tenis_error('parametros');
  end if;

  if v_numero is not null then
    select s.* into v_socio from socios s
    where s.numero_socio = v_numero
    order by (s.estado <> 'inactivo') desc
    limit 1;
  else
    if v_dni is null then
      perform tenis_error('dni_invalido');
    end if;
    select s.* into v_socio from socios s
    where tenis_norm_dni(s.dni) = v_dni
    order by (s.estado <> 'inactivo') desc
    limit 1;
    select i.id into v_inv from tenis_invitados i where i.dni = v_dni;
  end if;

  if v_socio.id is null and v_inv is null then
    return jsonb_build_object('persona', null, 'reserva', null, 'jugador', null,
                              'suspendido', false, 'resultado', 'sin_reserva');
  end if;

  if v_socio.id is not null then
    v_persona := jsonb_build_object(
      'tipo', 'socio', 'socio_id', v_socio.id, 'invitado_id', null,
      'nombre', tenis_nombre_socio(v_socio.id), 'numero_socio', v_socio.numero_socio,
      'dni', v_socio.dni, 'semaforo', v_socio.semaforo,
      'es_socio_activo', tenis_es_socio_activo(v_socio.id));
  else
    v_persona := jsonb_build_object(
      'tipo', 'invitado', 'socio_id', null, 'invitado_id', v_inv,
      'nombre', tenis_nombre_persona(null, v_inv), 'numero_socio', null,
      'dni', v_dni, 'semaforo', null, 'es_socio_activo', false);
  end if;

  v_susp := tenis_suspendido(v_socio.id, null, tenis_hoy()) or tenis_suspendido(null, v_inv, tenis_hoy());

  select j.* into v_j
  from tenis_reserva_jugadores j
  join tenis_reservas r on r.id = j.reserva_id
  where ((v_socio.id is not null and j.socio_id = v_socio.id) or (v_inv is not null and j.invitado_id = v_inv))
    and r.estado in ('confirmada', 'pendiente_comprobante')
    and v_ahora >= r.inicio - interval '15 minutes'
    and v_ahora <= r.fin
  order by r.inicio
  limit 1
  for update of j;

  if v_j.id is not null then
    select r.estado into v_estado from tenis_reservas r where r.id = v_j.reserva_id;
  end if;

  v_res := case
    when v_susp then 'suspendido'
    when v_j.id is null then 'sin_reserva'
    when v_estado = 'pendiente_comprobante' then 'comprobante_pendiente'
    else 'ok'
  end;

  if v_res = 'ok' and v_j.check_in_at is null then
    update tenis_reserva_jugadores
       set check_in_at = v_ahora, check_in_por = auth.uid()
     where id = v_j.id
    returning * into v_j;
    if v_j.socio_id is not null then
      insert into accesos (socio_id, punto, semaforo) values (v_j.socio_id, 'tenis', v_socio.semaforo);
    end if;
  end if;

  if v_j.id is not null then
    v_propio := case when v_j.cobrado then v_j.cargo - coalesce(v_j.monto_cobrado, v_j.cargo) else v_j.cargo end
                + case when v_j.cargo_no_show_cobrado then 0 else v_j.cargo_no_show end;
    if v_j.es_titular then
      select coalesce(jsonb_agg(jsonb_build_object(
               'jugador_id', a.id, 'cargo', a.cargo, 'cobrado', a.cobrado,
               'pendiente', case when a.cobrado then a.cargo - coalesce(a.monto_cobrado, a.cargo) else a.cargo end)
             order by a.id), '[]'::jsonb),
             coalesce(sum(case when a.cobrado then a.cargo - coalesce(a.monto_cobrado, a.cargo) else a.cargo end), 0)
        into v_ad, v_ad_pend
      from tenis_reserva_jugadores a
      where a.reserva_id = v_j.reserva_id and a.a_designar;
    end if;

    -- Turnos del día como los cuenta tenis_cargo_jugador (no cancelados ni vencidos,
    -- extensiones incluidas), ordenados por cuándo se reservaron.
    select r.* into v_r from tenis_reservas r where r.id = v_j.reserva_id;
    v_fecha  := tenis_local(v_r.inicio)::date;
    v_carnet := v_j.socio_id is not null and socio_habilitado_deporte(v_j.socio_id, 'tenis');
    select count(*)::int,
           count(*) filter (where (r.created_at, r.id) <= (v_r.created_at, v_r.id))::int
      into v_turnos, v_turno_n
    from tenis_reserva_jugadores j
    join tenis_reservas r on r.id = j.reserva_id
    where ((v_j.socio_id is not null and j.socio_id = v_j.socio_id)
        or (v_j.invitado_id is not null and j.invitado_id = v_j.invitado_id))
      and r.estado not in ('cancelada', 'vencida')
      and r.inicio >= tenis_ts(v_fecha, '00:00')
      and r.inicio <  tenis_ts(v_fecha + 1, '00:00');
  end if;

  return jsonb_build_object(
    'persona',    v_persona,
    'reserva',    case when v_j.id is not null then tenis_reserva_resumen(v_j.reserva_id, true) end,
    'jugador',    case when v_j.id is not null then jsonb_build_object(
                    'jugador_id', v_j.id, 'cargo', v_j.cargo, 'motivo', v_j.motivo_cargo,
                    'cobrado', v_j.cobrado, 'check_in_at', v_j.check_in_at,
                    'es_titular', v_j.es_titular,
                    'monto_cobrado', v_j.monto_cobrado,
                    'diferencia', case when v_j.cobrado then v_j.cargo - coalesce(v_j.monto_cobrado, v_j.cargo) else 0 end,
                    'cargo_no_show', v_j.cargo_no_show,
                    'cargo_no_show_cobrado', v_j.cargo_no_show_cobrado,
                    'pendiente_propio', v_propio,
                    'pendiente', v_propio + v_ad_pend,
                    'a_designar', v_ad,
                    'carnet',     v_carnet,
                    'turnos_dia', v_turnos,
                    'turno_n',    v_turno_n) end,
    'suspendido', v_susp,
    'resultado',  v_res
  );
end;
$$;


ALTER FUNCTION "public"."tenis_checkin"("p_dni" "text", "p_numero_socio" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cobro_ajuste_resolver"("p_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if p_id is null then
    perform tenis_error('parametros');
  end if;
  update tenis_cobros_ajustes
     set resuelto_at = tenis_ahora(), resuelto_por = auth.uid()
   where id = p_id and resuelto_at is null;
  return jsonb_build_object('id', p_id, 'resuelto', found);
end;
$$;


ALTER FUNCTION "public"."tenis_cobro_ajuste_resolver"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cobro_ajuste_sincronizar"("p_jugador_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_j   tenis_reserva_jugadores%rowtype;
  v_dif int;
begin
  select * into v_j from tenis_reserva_jugadores where id = p_jugador_id;
  if not found or not v_j.cobrado or v_j.a_designar then
    return;
  end if;
  v_dif := v_j.monto_cobrado - v_j.cargo;

  if v_dif = 0 then
    update tenis_cobros_ajustes a
       set resuelto_at = tenis_ahora(), resuelto_por = null
     where a.reserva_id = v_j.reserva_id and a.motivo = 'cambio_turno' and a.resuelto_at is null
       and coalesce(a.socio_id, a.invitado_id) = coalesce(v_j.socio_id, v_j.invitado_id);
    return;
  end if;

  update tenis_cobros_ajustes a
     set monto = v_dif, created_by = auth.uid(), created_at = tenis_ahora(),
         nombre = tenis_nombre_persona(v_j.socio_id, v_j.invitado_id)
   where a.reserva_id = v_j.reserva_id and a.motivo = 'cambio_turno' and a.resuelto_at is null
     and coalesce(a.socio_id, a.invitado_id) = coalesce(v_j.socio_id, v_j.invitado_id);
  if not found then
    insert into tenis_cobros_ajustes (reserva_id, socio_id, invitado_id, nombre, monto, motivo, created_by, created_at)
    values (v_j.reserva_id, v_j.socio_id, v_j.invitado_id, tenis_nombre_persona(v_j.socio_id, v_j.invitado_id),
            v_dif, 'cambio_turno', auth.uid(), tenis_ahora());
  end if;
end;
$$;


ALTER FUNCTION "public"."tenis_cobro_ajuste_sincronizar"("p_jugador_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cobro_marcar"("p_jugador_id" "uuid", "p_cobrado" boolean, "p_concepto" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_j     tenis_reserva_jugadores%rowtype;
  v_turno boolean := p_concepto is null or p_concepto = 'turno';
  v_ns    boolean := p_concepto is null or p_concepto = 'no_show';
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if p_cobrado is null or (p_concepto is not null and p_concepto not in ('turno', 'no_show')) then
    perform tenis_error('parametros');
  end if;
  update tenis_reserva_jugadores
     set cobrado       = case when v_turno then p_cobrado else cobrado end,
         cobrado_por   = case when not v_turno then cobrado_por when p_cobrado then auth.uid() end,
         cobrado_at    = case when not v_turno then cobrado_at when p_cobrado then tenis_ahora() end,
         monto_cobrado = case when not v_turno then monto_cobrado when p_cobrado then cargo end,
         cargo_no_show_cobrado     = case when v_ns and cargo_no_show > 0 then p_cobrado
                                          else cargo_no_show_cobrado end,
         cargo_no_show_cobrado_por = case when not (v_ns and cargo_no_show > 0) then cargo_no_show_cobrado_por
                                          when p_cobrado then auth.uid() end,
         cargo_no_show_cobrado_at  = case when not (v_ns and cargo_no_show > 0) then cargo_no_show_cobrado_at
                                          when p_cobrado then tenis_ahora() end
   where id = p_jugador_id
  returning * into v_j;
  if not found then
    perform tenis_error('jugador_inexistente');
  end if;
  if v_turno then
    perform tenis_cobro_ajuste_sincronizar(v_j.id);
  end if;
  return jsonb_build_object('jugador_id', v_j.id, 'reserva_id', v_j.reserva_id,
                            'cargo', v_j.cargo, 'cobrado', v_j.cobrado, 'cobrado_at', v_j.cobrado_at,
                            'monto_cobrado', v_j.monto_cobrado,
                            'diferencia', case when v_j.cobrado then v_j.cargo - v_j.monto_cobrado else 0 end,
                            'cargo_no_show', v_j.cargo_no_show,
                            'cargo_no_show_cobrado', v_j.cargo_no_show_cobrado);
end;
$$;


ALTER FUNCTION "public"."tenis_cobro_marcar"("p_jugador_id" "uuid", "p_cobrado" boolean, "p_concepto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cobros_ajustes_pendientes"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',            a.id,
      'reserva_id',    a.reserva_id,
      'socio_id',      a.socio_id,
      'invitado_id',   a.invitado_id,
      'nombre',        a.nombre,
      'numero_socio',  s.numero_socio,
      'dni',           i.dni,
      'monto',         a.monto,
      'motivo',        a.motivo,
      'created_at',    a.created_at,
      'cancha_nombre', c.nombre,
      'inicio',        r.inicio,
      'estado',        r.estado
    ) order by a.created_at, a.id)
    from tenis_cobros_ajustes a
    join tenis_reservas r on r.id = a.reserva_id
    left join tenis_canchas c on c.id = r.cancha_id
    left join socios s on s.id = a.socio_id
    left join tenis_invitados i on i.id = a.invitado_id
    where a.resuelto_at is null
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."tenis_cobros_ajustes_pendientes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cobros_ajustes_tg_jugador_quitado"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not old.cobrado or coalesce(old.monto_cobrado, 0) <= 0
     or not exists (select 1 from tenis_reservas r where r.id = old.reserva_id)
     or (old.socio_id is not null and not exists (select 1 from socios s where s.id = old.socio_id))
     or (old.invitado_id is not null and not exists (select 1 from tenis_invitados i where i.id = old.invitado_id)) then
    return null;
  end if;

  update tenis_cobros_ajustes a
     set resuelto_at = tenis_ahora(), resuelto_por = null
   where a.reserva_id = old.reserva_id and a.motivo = 'cambio_turno' and a.resuelto_at is null
     and coalesce(a.socio_id, a.invitado_id) = coalesce(old.socio_id, old.invitado_id);

  insert into tenis_cobros_ajustes (reserva_id, socio_id, invitado_id, nombre, monto, motivo, created_by, created_at)
  values (old.reserva_id, old.socio_id, old.invitado_id, tenis_nombre_persona(old.socio_id, old.invitado_id),
          old.monto_cobrado, 'jugador_quitado', auth.uid(), tenis_ahora());
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_cobros_ajustes_tg_jugador_quitado"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_comprobante_resolver"("p_reserva_id" "uuid", "p_aprobado" boolean, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_r         tenis_reservas%rowtype;
  v_terminado boolean;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  select * into v_r from tenis_reservas where id = p_reserva_id for update;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  if v_r.comprobante_estado is distinct from 'pendiente'
     or not (v_r.estado = 'pendiente_comprobante'
             or (v_r.estado in ('jugada', 'no_show') and v_r.origen = 'invitado')) then
    perform tenis_error('estado_invalido');
  end if;
  if p_aprobado is null then
    perform tenis_error('parametros');
  end if;
  v_terminado := v_r.fin <= tenis_ahora();

  if p_aprobado then
    begin
      update tenis_reservas
         set estado = case when v_terminado then 'jugada' else 'confirmada' end,
             comprobante_estado = 'aprobado', comprobante_motivo = null
       where id = p_reserva_id;
    exception when exclusion_violation then
      -- no_show → jugada vuelve a ocupar la cancha: si en el medio se cargó otra cosa
      -- (p. ej. una extensión), queda aprobado sin cambiar el estado.
      update tenis_reservas
         set comprobante_estado = 'aprobado', comprobante_motivo = null
       where id = p_reserva_id;
    end;
    update tenis_reserva_jugadores
       set cobrado = true, cobrado_por = auth.uid(), cobrado_at = tenis_ahora()
     where reserva_id = p_reserva_id and not cobrado;
  else
    if nullif(btrim(p_motivo), '') is null then
      perform tenis_error('motivo_requerido');
    end if;
    update tenis_reservas
       set comprobante_estado = 'rechazado', comprobante_motivo = btrim(p_motivo)
     where id = p_reserva_id;
  end if;

  return tenis_aviso(p_reserva_id) || jsonb_build_object(
    'aprobado',             p_aprobado,
    'comprobante_estado',   case when p_aprobado then 'aprobado' else 'rechazado' end,
    'comprobante_motivo',   case when p_aprobado then null else btrim(p_motivo) end,
    'comprobante_vence_at', v_r.comprobante_vence_at
  );
end;
$$;


ALTER FUNCTION "public"."tenis_comprobante_resolver"("p_reserva_id" "uuid", "p_aprobado" boolean, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_comprobantes_pendientes"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;

  return coalesce((
    select jsonb_agg(
      tenis_reserva_resumen(r.id, true) || jsonb_build_object(
        'comprobante_path', r.comprobante_path,
        'titular', jsonb_build_object(
          'invitado_id', i.id,
          'nombre',      btrim(coalesce(i.nombre, '') || ' ' || coalesce(i.apellido, '')),
          'dni',         i.dni,
          'email',       i.email
        )
      ) order by r.inicio)
    from tenis_reservas r
    left join tenis_invitados i on i.id = r.titular_invitado_id
    where r.estado in ('pendiente_comprobante', 'jugada', 'no_show')
      and r.comprobante_estado = 'pendiente'
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."tenis_comprobantes_pendientes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_config_guardar"("p" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg tenis_config%rowtype;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    perform tenis_error('parametros');
  end if;

  begin
    update tenis_config c set
      hora_desde              = coalesce((p->>'hora_desde')::time, c.hora_desde),
      hora_hasta              = coalesce((p->>'hora_hasta')::time, c.hora_hasta),
      modulo_min              = coalesce((p->>'modulo_min')::int, c.modulo_min),
      margen_inicio_min       = coalesce((p->>'margen_inicio_min')::int, c.margen_inicio_min),
      singles_min             = coalesce((p->>'singles_min')::int, c.singles_min),
      dobles_min              = coalesce((p->>'dobles_min')::int, c.dobles_min),
      max_reservas_dia        = coalesce((p->>'max_reservas_dia')::int, c.max_reservas_dia),
      max_activas             = coalesce((p->>'max_activas')::int, c.max_activas),
      anticipacion_dias       = coalesce((p->>'anticipacion_dias')::int, c.anticipacion_dias),
      dias_vista              = coalesce((p->>'dias_vista')::int, c.dias_vista),
      cancelacion_horas       = coalesce((p->>'cancelacion_horas')::int, c.cancelacion_horas),
      aviso_cancelacion_horas = coalesce((p->>'aviso_cancelacion_horas')::int, c.aviso_cancelacion_horas),
      comprobante_horas_antes = coalesce((p->>'comprobante_horas_antes')::int, c.comprobante_horas_antes),
      hold_min                = coalesce((p->>'hold_min')::int, c.hold_min),
      alias_pago              = coalesce(nullif(btrim(p->>'alias_pago'), ''), c.alias_pago),
      precio_socio_single     = coalesce((p->>'precio_socio_single')::int, c.precio_socio_single),
      precio_socio_dobles     = coalesce((p->>'precio_socio_dobles')::int, c.precio_socio_dobles),
      precio_nosocio_single   = coalesce((p->>'precio_nosocio_single')::int, c.precio_nosocio_single),
      precio_nosocio_dobles   = coalesce((p->>'precio_nosocio_dobles')::int, c.precio_nosocio_dobles),
      bloquear_morosos        = coalesce((p->>'bloquear_morosos')::boolean, c.bloquear_morosos),
      updated_by              = auth.uid()
    where c.id
    returning * into v_cfg;
  exception
    when check_violation or invalid_text_representation or invalid_datetime_format
         or datetime_field_overflow or numeric_value_out_of_range then
      perform tenis_error('config_invalida');
  end;

  return (to_jsonb(v_cfg) - 'id') || jsonb_build_object('horarios', tenis_horarios_json());
end;
$$;


ALTER FUNCTION "public"."tenis_config_guardar"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_config_json"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select (to_jsonb(c) - 'id' - 'updated_by' - 'updated_at') || jsonb_build_object('horarios', tenis_horarios_json())
  from tenis_config c where c.id
$$;


ALTER FUNCTION "public"."tenis_config_json"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_cotizar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_reserva_id" "uuid" DEFAULT NULL::"uuid", "p_titular_socio_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v jsonb;
begin
  if p_titular_socio_id is not null and (not es_gestor_tenis() or p_reserva_id is not null) then
    perform tenis_error('no_autorizado');
  end if;

  begin
    if p_titular_socio_id is not null then
      v := tenis_reservar_staff(p_cancha_id, p_inicio, p_modalidad, p_jugadores,
                                jsonb_build_object('socio_id', p_titular_socio_id));
    elsif p_reserva_id is null then
      v := tenis_reservar(p_cancha_id, p_inicio, p_modalidad, p_jugadores);
    else
      v := tenis_editar_reserva(p_reserva_id, p_cancha_id, p_inicio, p_modalidad, p_jugadores);
    end if;
    raise exception using errcode = 'TQ001', message = 'cotizacion';
  exception when sqlstate 'TQ001' then
    null;
  end;

  return jsonb_build_object(
    'jugadores', coalesce((
      select jsonb_agg(jsonb_build_object('nombre', e->>'nombre', 'cargo', (e->>'cargo')::int, 'motivo', e->>'motivo',
                                          'es_titular', (e->>'es_titular')::boolean,
                                          'a_designar', (e->>'a_designar')::boolean)
                       order by ord)
      from jsonb_array_elements(v->'jugadores') with ordinality as x(e, ord)), '[]'::jsonb),
    'total', (v->>'total')::int);
end;
$$;


ALTER FUNCTION "public"."tenis_cotizar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_reserva_id" "uuid", "p_titular_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_crear_reserva"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular_socio_id" "uuid", "p_titular_invitado_id" "uuid", "p_jugadores" "jsonb", "p_origen" "text", "p_estado" "text", "p_aplicar_limites" boolean, "p_creado_por" "uuid", "p_hold_vence_at" timestamp with time zone DEFAULT NULL::timestamp with time zone, "p_token_hash" "text" DEFAULT NULL::"text", "p_comentario" "text" DEFAULT NULL::"text", "p_flexible" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg     tenis_config%rowtype;
  v_ahora   timestamptz := tenis_ahora();
  v_fin     timestamptz;
  v_fecha   date;
  v_coment  text := tenis_norm_comentario(p_comentario);
  v_socios  uuid[] := array[p_titular_socio_id];
  v_invs    uuid[] := array[p_titular_invitado_id];
  v_item    jsonb;
  v_p       record;
  v_c       record;
  v_clave   text;
  v_id      uuid;
  i         int;
begin
  select * into v_cfg from tenis_config where id;

  if p_modalidad is null or p_modalidad not in ('singles', 'dobles') then
    perform tenis_error('modalidad_invalida');
  end if;
  if p_cancha_id is null or p_inicio is null
     or (p_titular_socio_id is null) = (p_titular_invitado_id is null) then
    perform tenis_error('parametros');
  end if;

  v_fin   := p_inicio + make_interval(mins => case when p_modalidad = 'singles'
                                                   then v_cfg.singles_min else v_cfg.dobles_min end);
  v_fecha := tenis_local(p_inicio)::date;

  if p_inicio <= v_ahora then
    perform tenis_error('pasado');
  end if;
  if v_fecha > tenis_hoy() + v_cfg.anticipacion_dias then
    perform tenis_error('anticipacion');
  end if;

  perform tenis_lock('cancha:' || p_cancha_id::text);
  perform tenis_validar_turno(p_cancha_id, p_inicio, v_fin);
  if p_aplicar_limites then
    perform tenis_validar_hueco(p_cancha_id, p_inicio, v_fin);
  end if;

  if p_jugadores is null or jsonb_typeof(p_jugadores) <> 'array' then
    perform tenis_error('parametros');
  end if;
  if jsonb_array_length(p_jugadores) <> (case when p_modalidad = 'singles' then 1 else 3 end) then
    perform tenis_error('cantidad_jugadores');
  end if;

  for v_item in select e from jsonb_array_elements(p_jugadores) e loop
    select * into v_p from tenis_resolver_jugador(v_item, null, p_flexible);
    for i in 1 .. array_length(v_socios, 1) loop
      if (v_p.socio_id is not null and v_socios[i] = v_p.socio_id)
         or (v_p.invitado_id is not null and v_invs[i] = v_p.invitado_id) then
        perform tenis_error('jugadores_duplicados', tenis_nombre_persona(v_p.socio_id, v_p.invitado_id));
      end if;
    end loop;
    v_socios := array_append(v_socios, v_p.socio_id);
    v_invs   := array_append(v_invs, v_p.invitado_id);
  end loop;

  for v_clave in
    select k from unnest(v_socios, v_invs) as u(s, iv)
    cross join lateral (select coalesce('s:' || u.s::text, 'i:' || u.iv::text) as k) kk
    where k is not null
    order by k
  loop
    perform tenis_lock(v_clave);
  end loop;

  for i in 1 .. array_length(v_socios, 1) loop
    perform tenis_validar_persona(v_socios[i], v_invs[i], v_fecha, i = 1);

    if exists (
      select 1
      from tenis_reserva_jugadores j
      join tenis_reservas r on r.id = j.reserva_id
      where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
        and r.rango && tstzrange(p_inicio, v_fin, '[)')
        and ((v_socios[i] is not null and j.socio_id = v_socios[i])
          or (v_invs[i] is not null and j.invitado_id = v_invs[i]))
    ) then
      perform tenis_error('jugador_ocupado', tenis_nombre_persona(v_socios[i], v_invs[i]));
    end if;

    if p_aplicar_limites and tenis_jugador_turno_seguido(v_socios[i], v_invs[i], p_inicio, v_fin) then
      perform tenis_error('turno_seguido', tenis_nombre_persona(v_socios[i], v_invs[i]));
    end if;
  end loop;

  if p_aplicar_limites then
    if (
      select count(*) from tenis_reservas r
      where (r.titular_socio_id = p_titular_socio_id or r.titular_invitado_id = p_titular_invitado_id)
        and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada', 'no_show')
        and r.inicio >= tenis_ts(v_fecha, '00:00')
        and r.inicio <  tenis_ts(v_fecha + 1, '00:00')
    ) >= v_cfg.max_reservas_dia then
      perform tenis_error('limite_dia');
    end if;

    if (
      select count(*) from tenis_reservas r
      where (r.titular_socio_id = p_titular_socio_id or r.titular_invitado_id = p_titular_invitado_id)
        and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada')
        and r.fin > v_ahora
    ) >= v_cfg.max_activas then
      perform tenis_error('limite_activas');
    end if;
  end if;

  begin
    insert into tenis_reservas (
      cancha_id, inicio, fin, modalidad, origen, titular_socio_id, titular_invitado_id,
      estado, hold_vence_at, confirmacion_token_hash, creado_por, comentario
    ) values (
      p_cancha_id, p_inicio, v_fin, p_modalidad, p_origen, p_titular_socio_id, p_titular_invitado_id,
      p_estado, p_hold_vence_at, p_token_hash, p_creado_por, v_coment
    )
    returning id into v_id;
  exception when exclusion_violation then
    perform tenis_error('turno_ocupado');
  end;

  for i in 1 .. array_length(v_socios, 1) loop
    select * into v_c from tenis_cargo_jugador(v_socios[i], v_invs[i], p_inicio, p_modalidad, v_id);
    insert into tenis_reserva_jugadores (reserva_id, socio_id, invitado_id, es_titular, cargo, motivo_cargo, a_designar)
    values (v_id, v_socios[i], v_invs[i], i = 1, v_c.cargo, v_c.motivo, v_socios[i] is null and v_invs[i] is null);
  end loop;

  return tenis_reserva_resumen(v_id);
end;
$$;


ALTER FUNCTION "public"."tenis_crear_reserva"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular_socio_id" "uuid", "p_titular_invitado_id" "uuid", "p_jugadores" "jsonb", "p_origen" "text", "p_estado" "text", "p_aplicar_limites" boolean, "p_creado_por" "uuid", "p_hold_vence_at" timestamp with time zone, "p_token_hash" "text", "p_comentario" "text", "p_flexible" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_dias_vista"() RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select greatest(c.dias_vista, c.anticipacion_dias + 1) from tenis_config c where c.id
$$;


ALTER FUNCTION "public"."tenis_dias_vista"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_disponibilidad"("p_fecha" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_socio uuid := get_socio_id();
  v_staff boolean := es_canchero();
begin
  if v_socio is null and not v_staff then
    perform tenis_error('no_autorizado');
  end if;
  if p_fecha is null then
    perform tenis_error('parametros');
  end if;
  if not v_staff and (p_fecha < tenis_hoy() or p_fecha > tenis_hoy() + tenis_dias_vista() - 1) then
    perform tenis_error('fuera_de_vista');
  end if;

  return jsonb_build_object(
    'fecha',      p_fecha,
    'ahora',      tenis_ahora(),
    'reservable', tenis_reservable(p_fecha),
    'horario',    tenis_horario_json(p_fecha),
    'config',     tenis_config_json(),
    'canchas', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'superficie', c.superficie,
                                          'luz', c.luz, 'orden', c.orden) order by c.orden, c.nombre)
      from tenis_canchas c where c.activa
    ), '[]'::jsonb),
    'items', coalesce((
      select jsonb_agg(x.item order by x.orden, x.inicio)
      from (
        select c.orden, r.inicio,
               jsonb_build_object(
                 'cancha_id',  r.cancha_id,
                 'inicio',     r.inicio,
                 'fin',        r.fin,
                 'tipo',       tenis_tipo_reserva(r.origen),
                 'titulo',     case when m.mio then 'Mi reserva' else 'Reservado' end,
                 'recurrente', false,
                 'mio',        m.mio,
                 'jugadores',  coalesce((
                   select jsonb_agg(jsonb_build_object('nombre', tenis_nombre_persona(j.socio_id, j.invitado_id))
                                    order by j.es_titular desc, j.a_designar,
                                             tenis_nombre_persona(j.socio_id, j.invitado_id), j.id)
                   from tenis_reserva_jugadores j where j.reserva_id = r.id), '[]'::jsonb)
               ) || case when m.mio then jsonb_build_object('reserva_id', r.id, 'estado', r.estado,
                                                            'comentario', r.comentario)
                         else '{}'::jsonb end as item
        from tenis_reservas r
        join tenis_canchas c on c.id = r.cancha_id and c.activa
        cross join lateral (
          select exists (select 1 from tenis_reserva_jugadores j
                          where j.reserva_id = r.id and j.socio_id = v_socio) as mio
        ) m
        where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
          and r.inicio >= tenis_ts(p_fecha, '00:00')
          and r.inicio <  tenis_ts(p_fecha + 1, '00:00')
        union all
        select c.orden, b.inicio,
               jsonb_build_object(
                 'cancha_id',  b.cancha_id,
                 'inicio',     b.inicio,
                 'fin',        b.fin,
                 'tipo',       b.tipo,
                 'titulo',     b.titulo,
                 'recurrente', b.recurrente,
                 'mio',        false,
                 'bloque_id',  b.bloque_id
               )
        from tenis_bloques_dia(p_fecha) b
        join tenis_canchas c on c.id = b.cancha_id
      ) x
    ), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_disponibilidad"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_disponibilidad_semana"("p_desde" "date", "p_dias" integer DEFAULT 7, "p_modalidad" "text" DEFAULT 'singles'::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg    tenis_config%rowtype;
  v_staff  boolean := es_canchero();
  v_gestor boolean := es_gestor_tenis();
  v_hoy    date := tenis_hoy();
  v_ahora  timestamptz := tenis_ahora();
  v_hasta  date;
  v_dur    interval;
  v_mod    interval;
begin
  if get_socio_id() is null and not v_staff then
    perform tenis_error('no_autorizado');
  end if;
  if p_desde is null or p_dias is null or p_dias not between 1 and 31 then
    perform tenis_error('parametros');
  end if;
  if p_modalidad is null or p_modalidad not in ('singles', 'dobles') then
    perform tenis_error('modalidad_invalida');
  end if;
  select * into v_cfg from tenis_config where id;
  v_hasta := p_desde + p_dias - 1;
  if not v_staff then
    if p_desde < v_hoy or p_desde > v_hoy + tenis_dias_vista() - 1 then
      perform tenis_error('fuera_de_vista');
    end if;
    v_hasta := least(v_hasta, v_hoy + tenis_dias_vista() - 1);
  end if;
  v_dur := make_interval(mins => case when p_modalidad = 'singles' then v_cfg.singles_min else v_cfg.dobles_min end);
  v_mod := make_interval(mins => v_cfg.modulo_min);

  return coalesce((
    with dias as (
      select d::date as fecha from generate_series(p_desde::timestamp, v_hasta::timestamp, interval '1 day') d
    ),
    h as (
      select d.fecha, x.hora_desde, x.hora_hasta, x.activo,
             tenis_ts(d.fecha, x.hora_desde) as abre, tenis_ts(d.fecha, x.hora_hasta) as cierra
      from dias d cross join lateral tenis_horario_dia(d.fecha) x
    ),
    canchas as (select c.id from tenis_canchas c where c.activa),
    ocup as (
      select r.cancha_id, r.inicio, r.fin from tenis_reservas r
       where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
         and r.inicio < tenis_ts(v_hasta + 1, '00:00') and r.fin > tenis_ts(p_desde, '00:00')
      union all
      select b.cancha_id, b.inicio, b.fin from dias d cross join lateral tenis_bloques_dia(d.fecha) b
    ),
    slots as (
      select h.fecha, s as inicio, s + v_dur as fin, h.abre, h.cierra
      from h cross join lateral generate_series(h.abre, h.cierra - v_dur, v_mod) s
      where h.activo
    ),
    cel as (
      select sl.fecha, sl.inicio, c.id as cancha_id,
             sl.inicio > v_ahora
             and not exists (select 1 from ocup o where o.cancha_id = c.id and o.inicio < sl.fin and o.fin > sl.inicio)
             and (v_gestor or sl.fecha = v_hoy or (
               (extract(epoch from (sl.inicio - greatest(sl.abre,
                  (select max(o.fin) from ocup o where o.cancha_id = c.id and o.fin <= sl.inicio
                     and o.fin > tenis_ts(sl.fecha, '00:00'))))) / 60 not between 1 and v_cfg.singles_min - 1)
               and (extract(epoch from (least(sl.cierra,
                  (select min(o.inicio) from ocup o where o.cancha_id = c.id and o.inicio >= sl.fin
                     and o.inicio < tenis_ts(sl.fecha + 1, '00:00'))) - sl.fin)) / 60 not between 1 and v_cfg.singles_min - 1)
             )) as libre
      from slots sl cross join canchas c
    )
    select jsonb_agg(jsonb_build_object(
             'fecha',      h.fecha,
             'reservable', tenis_reservable(h.fecha),
             'horario',    jsonb_build_object('desde', to_char(h.hora_desde, 'HH24:MI'),
                                              'hasta', to_char(h.hora_hasta, 'HH24:MI'), 'abierto', h.activo),
             'slots', coalesce((
               select jsonb_agg(jsonb_build_object('hora', to_char(tenis_local(x.inicio), 'HH24:MI'),
                                                   'libres', x.libres, 'total', x.total) order by x.inicio)
               from (select cel.inicio, count(*) filter (where cel.libre) as libres, count(*) as total
                     from cel where cel.fecha = h.fecha group by cel.inicio) x), '[]'::jsonb)
           ) order by h.fecha)
    from h
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."tenis_disponibilidad_semana"("p_desde" "date", "p_dias" integer, "p_modalidad" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_editar_reserva"("p_reserva_id" "uuid", "p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_socio    uuid := get_socio_id();
  v_cfg      tenis_config%rowtype;
  v_ahora    timestamptz := tenis_ahora();
  v_r        tenis_reservas%rowtype;
  v_cancha0  uuid;
  v_fin      timestamptz;
  v_fecha    date;
  v_cambia   boolean;
  v_coment   text := tenis_norm_comentario(p_comentario);
  v_socios   uuid[];
  v_invs     uuid[];
  v_item     jsonb;
  v_p        record;
  v_j        record;
  v_c        record;
  v_clave    text;
  v_nuevo    boolean;
  i          int;
begin
  if v_socio is null then
    perform tenis_error('sin_socio');
  end if;
  if p_reserva_id is null then
    perform tenis_error('parametros');
  end if;
  select * into v_cfg from tenis_config where id;

  select r.cancha_id into v_cancha0 from tenis_reservas r where r.id = p_reserva_id;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  for v_clave in
    select distinct k from unnest(array['cancha:' || v_cancha0::text,
                                        'cancha:' || coalesce(p_cancha_id, v_cancha0)::text]) k
    order by k
  loop
    perform tenis_lock(v_clave);
  end loop;

  select * into v_r from tenis_reservas where id = p_reserva_id for update;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  if v_r.cancha_id not in (v_cancha0, coalesce(p_cancha_id, v_cancha0)) then
    perform tenis_error('reintentar');
  end if;

  if v_r.titular_socio_id is distinct from v_socio
     or v_r.origen <> 'socio'
     or v_r.estado <> 'confirmada' then
    perform tenis_error('reserva_no_editable');
  end if;
  if v_r.inicio - make_interval(hours => v_cfg.cancelacion_horas) < v_ahora then
    perform tenis_error('fuera_de_plazo');
  end if;
  if not tenis_es_socio_activo(v_socio) then
    perform tenis_error('no_es_socio');
  end if;

  if p_modalidad is null or p_modalidad not in ('singles', 'dobles') then
    perform tenis_error('modalidad_invalida');
  end if;
  if p_cancha_id is null or p_inicio is null then
    perform tenis_error('parametros');
  end if;
  v_fin   := p_inicio + make_interval(mins => case when p_modalidad = 'singles'
                                                 then v_cfg.singles_min else v_cfg.dobles_min end);
  v_fecha := tenis_local(p_inicio)::date;
  v_cambia := p_cancha_id <> v_r.cancha_id or p_inicio <> v_r.inicio or p_modalidad <> v_r.modalidad;

  if p_inicio <= v_ahora then
    perform tenis_error('pasado');
  end if;
  if v_fecha > tenis_hoy() + v_cfg.anticipacion_dias then
    perform tenis_error('anticipacion');
  end if;
  perform tenis_validar_turno(p_cancha_id, p_inicio, v_fin);

  if p_jugadores is null or jsonb_typeof(p_jugadores) <> 'array' then
    perform tenis_error('parametros');
  end if;
  if jsonb_array_length(p_jugadores) <> (case when p_modalidad = 'singles' then 1 else 3 end) then
    perform tenis_error('cantidad_jugadores');
  end if;

  v_socios := array[v_socio];
  v_invs   := array[null::uuid];
  for v_item in select e from jsonb_array_elements(p_jugadores) e loop
    select * into v_p from tenis_resolver_jugador(v_item, p_reserva_id, true);
    for i in 1 .. array_length(v_socios, 1) loop
      if (v_p.socio_id is not null and v_socios[i] = v_p.socio_id)
         or (v_p.invitado_id is not null and v_invs[i] = v_p.invitado_id) then
        perform tenis_error('jugadores_duplicados', tenis_nombre_persona(v_p.socio_id, v_p.invitado_id));
      end if;
    end loop;
    v_socios := array_append(v_socios, v_p.socio_id);
    v_invs   := array_append(v_invs, v_p.invitado_id);
  end loop;

  for v_clave in
    select k from unnest(v_socios, v_invs) as u(s, iv)
    cross join lateral (select coalesce('s:' || u.s::text, 'i:' || u.iv::text) as k) kk
    where k is not null
    order by k
  loop
    perform tenis_lock(v_clave);
  end loop;

  if v_cambia then
    begin
      update tenis_reservas
         set cancha_id = p_cancha_id, inicio = p_inicio, fin = v_fin, modalidad = p_modalidad
       where id = p_reserva_id;
    exception when exclusion_violation then
      perform tenis_error('turno_ocupado');
    end;
    perform tenis_validar_hueco(p_cancha_id, p_inicio, v_fin);
  end if;

  for i in 1 .. array_length(v_socios, 1) loop
    v_nuevo := not exists (
      select 1 from tenis_reserva_jugadores j
      where j.reserva_id = p_reserva_id
        and ((v_socios[i] is not null and j.socio_id = v_socios[i])
          or (v_invs[i] is not null and j.invitado_id = v_invs[i]))
    );
    if v_cambia or v_nuevo then
      perform tenis_validar_persona(v_socios[i], v_invs[i], v_fecha, i = 1);
    end if;

    if exists (
      select 1
      from tenis_reserva_jugadores j
      join tenis_reservas r on r.id = j.reserva_id
      where r.id <> p_reserva_id
        and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
        and r.rango && tstzrange(p_inicio, v_fin, '[)')
        and ((v_socios[i] is not null and j.socio_id = v_socios[i])
          or (v_invs[i] is not null and j.invitado_id = v_invs[i]))
    ) then
      perform tenis_error('jugador_ocupado', tenis_nombre_persona(v_socios[i], v_invs[i]));
    end if;

    if (v_cambia or v_nuevo)
       and tenis_jugador_turno_seguido(v_socios[i], v_invs[i], p_inicio, v_fin, p_reserva_id) then
      perform tenis_error('turno_seguido', tenis_nombre_persona(v_socios[i], v_invs[i]));
    end if;
  end loop;

  if v_fecha <> tenis_local(v_r.inicio)::date and (
    select count(*) from tenis_reservas r
    where r.titular_socio_id = v_socio
      and r.id <> p_reserva_id
      and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada', 'no_show')
      and r.inicio >= tenis_ts(v_fecha, '00:00')
      and r.inicio <  tenis_ts(v_fecha + 1, '00:00')
  ) >= v_cfg.max_reservas_dia then
    perform tenis_error('limite_dia');
  end if;
  if (
    select count(*) from tenis_reservas r
    where r.titular_socio_id = v_socio
      and r.id <> p_reserva_id
      and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada')
      and r.fin > v_ahora
  ) >= v_cfg.max_activas then
    perform tenis_error('limite_activas');
  end if;

  if p_comentario is not null and v_coment is distinct from v_r.comentario then
    update tenis_reservas set comentario = v_coment where id = p_reserva_id;
  end if;

  perform tenis_jugadores_sincronizar(p_reserva_id, v_socios, v_invs);

  if v_cambia then
    update tenis_reserva_jugadores
       set check_in_at = null, check_in_por = null
     where reserva_id = p_reserva_id and check_in_at is not null;
  end if;

  for v_j in
    select * from tenis_reserva_jugadores
     where reserva_id = p_reserva_id and (v_cambia or not cobrado)
     order by es_titular desc
  loop
    select * into v_c from tenis_cargo_jugador(v_j.socio_id, v_j.invitado_id, p_inicio, p_modalidad, p_reserva_id);
    if v_c.cargo is distinct from v_j.cargo or v_c.motivo is distinct from v_j.motivo_cargo then
      update tenis_reserva_jugadores set cargo = v_c.cargo, motivo_cargo = v_c.motivo where id = v_j.id;
    end if;
    if v_j.cobrado then
      perform tenis_cobro_ajuste_sincronizar(v_j.id);
    end if;
  end loop;

  return tenis_reserva_resumen(p_reserva_id);
exception
  when deadlock_detected then
    perform tenis_error('reintentar');
end;
$$;


ALTER FUNCTION "public"."tenis_editar_reserva"("p_reserva_id" "uuid", "p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_en_grilla"("p_local" timestamp without time zone, "p_modulo" integer) RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select extract(second from p_local) = 0
     and (extract(hour from p_local)::int * 60 + extract(minute from p_local)::int) % p_modulo = 0
$$;


ALTER FUNCTION "public"."tenis_en_grilla"("p_local" timestamp without time zone, "p_modulo" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_error"("p_codigo" "text", "p_detalle" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  raise exception using errcode = 'P0001', message = p_codigo, detail = coalesce(p_detalle, '');
end;
$$;


ALTER FUNCTION "public"."tenis_error"("p_codigo" "text", "p_detalle" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_es_socio_activo"("p_socio_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (
    select 1 from socios s
    left join categorias_socio cs on cs.id = s.categoria_id
    where s.id = p_socio_id
      and s.estado <> 'inactivo'
      and coalesce(cs.nombre, '') <> 'Cliente Gimnasio'
  )
$$;


ALTER FUNCTION "public"."tenis_es_socio_activo"("p_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_extension"("p_cancha_id" "uuid", "p_hasta" timestamp with time zone, "p_reserva_origen" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_o     tenis_reservas%rowtype;
  v_ahora timestamptz := tenis_ahora();
  v_id    uuid;
  v_j     record;
  v_c     record;
  v_clave text;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  select * into v_o from tenis_reservas where id = p_reserva_origen for update;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  if v_o.estado not in ('confirmada', 'jugada') then
    perform tenis_error('estado_invalido');
  end if;
  if p_cancha_id is null or p_hasta is null or p_hasta <= greatest(v_o.fin, v_ahora)
     or v_o.inicio > v_ahora
     or v_o.fin < v_ahora - interval '15 minutes' then
    perform tenis_error('extension_invalida');
  end if;

  perform tenis_lock('cancha:' || p_cancha_id::text);
  perform tenis_validar_turno(p_cancha_id, v_o.fin, p_hasta);

  for v_clave in
    select coalesce('s:' || j.socio_id::text, 'i:' || j.invitado_id::text) as k
    from tenis_reserva_jugadores j
    where j.reserva_id = p_reserva_origen and not j.a_designar
    order by 1
  loop
    perform tenis_lock(v_clave);
  end loop;

  for v_j in select * from tenis_reserva_jugadores where reserva_id = p_reserva_origen loop
    perform tenis_validar_persona(v_j.socio_id, v_j.invitado_id, tenis_local(v_o.fin)::date, v_j.es_titular);
    if not v_j.a_designar and exists (
      select 1
      from tenis_reserva_jugadores j
      join tenis_reservas r on r.id = j.reserva_id
      where r.id <> p_reserva_origen
        and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
        and r.rango && tstzrange(v_o.fin, p_hasta, '[)')
        and ((v_j.socio_id is not null and j.socio_id = v_j.socio_id)
          or (v_j.invitado_id is not null and j.invitado_id = v_j.invitado_id))
    ) then
      perform tenis_error('jugador_ocupado', tenis_nombre_persona(v_j.socio_id, v_j.invitado_id));
    end if;
  end loop;

  begin
    insert into tenis_reservas (cancha_id, inicio, fin, modalidad, origen, titular_socio_id,
                                titular_invitado_id, estado, creado_por)
    values (p_cancha_id, v_o.fin, p_hasta, v_o.modalidad, 'extension', v_o.titular_socio_id,
            v_o.titular_invitado_id, 'confirmada', auth.uid())
    returning id into v_id;
  exception when exclusion_violation then
    perform tenis_error('turno_ocupado');
  end;

  for v_j in select * from tenis_reserva_jugadores where reserva_id = p_reserva_origen
             order by es_titular desc loop
    select * into v_c from tenis_cargo_jugador(v_j.socio_id, v_j.invitado_id, v_o.fin, v_o.modalidad, v_id);
    insert into tenis_reserva_jugadores (reserva_id, socio_id, invitado_id, es_titular, a_designar, cargo, motivo_cargo,
                                         check_in_at, check_in_por)
    values (v_id, v_j.socio_id, v_j.invitado_id, v_j.es_titular, v_j.a_designar, v_c.cargo, v_c.motivo,
            v_j.check_in_at, case when v_j.check_in_at is not null then v_j.check_in_por end);
  end loop;

  return tenis_reserva_resumen(v_id, true);
end;
$$;


ALTER FUNCTION "public"."tenis_extension"("p_cancha_id" "uuid", "p_hasta" timestamp with time zone, "p_reserva_origen" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_grilla"("p_fecha" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if p_fecha is null then
    perform tenis_error('parametros');
  end if;

  return jsonb_build_object(
    'fecha',      p_fecha,
    'ahora',      tenis_ahora(),
    'reservable', tenis_reservable(p_fecha),
    'horario',    tenis_horario_json(p_fecha),
    'config',     tenis_config_json(),
    'canchas', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'superficie', c.superficie,
                                          'luz', c.luz, 'orden', c.orden) order by c.orden, c.nombre)
      from tenis_canchas c where c.activa
    ), '[]'::jsonb),
    'items', coalesce((
      select jsonb_agg(x.item order by x.orden, x.inicio)
      from (
        select c.orden, r.inicio,
               tenis_reserva_resumen(r.id, true) || jsonb_build_object(
                 'tipo',              tenis_tipo_reserva(r.origen),
                 'titulo',            tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id),
                 'recurrente',        false,
                 'mio',               false,
                 'titular', jsonb_build_object(
                   'tipo',        case when r.titular_socio_id is not null then 'socio' else 'invitado' end,
                   'socio_id',    r.titular_socio_id,
                   'invitado_id', r.titular_invitado_id,
                   'nombre',      tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id)
                 ),
                 'tiene_comprobante', r.comprobante_path is not null,
                 'check_ins', (select count(*) from tenis_reserva_jugadores j
                                where j.reserva_id = r.id and j.check_in_at is not null)
               ) as item
        from tenis_reservas r
        join tenis_canchas c on c.id = r.cancha_id and c.activa
        where r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada', 'no_show')
          and r.inicio >= tenis_ts(p_fecha, '00:00')
          and r.inicio <  tenis_ts(p_fecha + 1, '00:00')
        union all
        select c.orden, b.inicio,
               jsonb_build_object(
                 'cancha_id',  b.cancha_id,
                 'inicio',     b.inicio,
                 'fin',        b.fin,
                 'tipo',       b.tipo,
                 'titulo',     b.titulo,
                 'recurrente', b.recurrente,
                 'mio',        false,
                 'bloque_id',  b.bloque_id,
                 'bloque_cancha_id', tb.cancha_id,
                 'dia_semana',       tb.dia_semana,
                 'vigente_desde',    tb.vigente_desde,
                 'vigente_hasta',    tb.vigente_hasta
               )
        from tenis_bloques_dia(p_fecha) b
        join tenis_canchas c on c.id = b.cancha_id
        join tenis_bloques tb on tb.id = b.bloque_id
      ) x
    ), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_grilla"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_historial_registrar"("p_reserva_id" "uuid", "p_accion" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_id     uuid;
  v_accion text;
  v_ver    int;
  v_prio   constant text[] := array['creada', 'cancelada', 'editada', 'estado', 'jugadores', 'cobro'];
begin
  if not exists (select 1 from tenis_reservas r where r.id = p_reserva_id) then
    return;
  end if;
  perform tenis_lock('historial:' || p_reserva_id::text);

  select h.id, h.accion into v_id, v_accion
  from tenis_reservas_historial h
  where h.reserva_id = p_reserva_id and h.tx_id = txid_current() and h.tx_stmt_at = statement_timestamp()
  order by h.version desc
  limit 1;

  if v_id is not null then
    update tenis_reservas_historial
       set snapshot = tenis_historial_snapshot(p_reserva_id),
           accion = case when array_position(v_prio, p_accion) < array_position(v_prio, v_accion)
                         then p_accion else accion end
     where id = v_id;
    return;
  end if;

  select coalesce(max(h.version), 0) + 1 into v_ver from tenis_reservas_historial h where h.reserva_id = p_reserva_id;
  insert into tenis_reservas_historial (reserva_id, version, accion, snapshot, hecho_por, hecho_at)
  values (p_reserva_id, v_ver, p_accion, tenis_historial_snapshot(p_reserva_id), auth.uid(), tenis_ahora());
end;
$$;


ALTER FUNCTION "public"."tenis_historial_registrar"("p_reserva_id" "uuid", "p_accion" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_historial_snapshot"("p_reserva_id" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object(
    'fecha',              tenis_local(r.inicio)::date,
    'inicio',             r.inicio,
    'fin',                r.fin,
    'cancha',             c.nombre,
    'cancha_id',          r.cancha_id,
    'modalidad',          r.modalidad,
    'estado',             r.estado,
    'comentario',         r.comentario,
    'comprobante_estado', r.comprobante_estado,
    'jugadores', coalesce((
      select jsonb_agg(jsonb_build_object(
               'nombre',     tenis_nombre_persona(j.socio_id, j.invitado_id),
               'cobrado',    j.cobrado,
               'cargo',      j.cargo,
               'es_titular', j.es_titular,
               'a_designar', j.a_designar)
             order by j.es_titular desc, j.a_designar, tenis_nombre_persona(j.socio_id, j.invitado_id), j.id)
      from tenis_reserva_jugadores j where j.reserva_id = r.id), '[]'::jsonb))
  from tenis_reservas r
  join tenis_canchas c on c.id = r.cancha_id
  where r.id = p_reserva_id
$$;


ALTER FUNCTION "public"."tenis_historial_snapshot"("p_reserva_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_historial_tg_jugador"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if tg_op = 'DELETE' then
    perform tenis_historial_registrar(old.reserva_id, 'jugadores');
  elsif tg_op = 'INSERT' then
    perform tenis_historial_registrar(new.reserva_id, 'jugadores');
  elsif (new.socio_id, new.invitado_id, new.a_designar, new.es_titular, new.cargo)
        is distinct from (old.socio_id, old.invitado_id, old.a_designar, old.es_titular, old.cargo) then
    perform tenis_historial_registrar(new.reserva_id, 'jugadores');
  elsif (new.cobrado, new.monto_cobrado, new.cargo_no_show, new.cargo_no_show_cobrado)
        is distinct from (old.cobrado, old.monto_cobrado, old.cargo_no_show, old.cargo_no_show_cobrado) then
    perform tenis_historial_registrar(new.reserva_id, 'cobro');
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_historial_tg_jugador"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_historial_tg_reserva"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_accion text;
begin
  if tg_op = 'INSERT' then
    v_accion := 'creada';
  elsif new.estado is distinct from old.estado and new.estado = 'cancelada' then
    v_accion := 'cancelada';
  elsif (new.inicio, new.fin, new.cancha_id, new.modalidad, new.comentario)
        is distinct from (old.inicio, old.fin, old.cancha_id, old.modalidad, old.comentario) then
    v_accion := 'editada';
  elsif new.estado is distinct from old.estado or new.comprobante_estado is distinct from old.comprobante_estado then
    v_accion := 'estado';
  else
    return null;
  end if;
  perform tenis_historial_registrar(new.id, v_accion);
  return null;
end;
$$;


ALTER FUNCTION "public"."tenis_historial_tg_reserva"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_horario_dia"("p_fecha" "date") RETURNS TABLE("hora_desde" time without time zone, "hora_hasta" time without time zone, "activo" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(h.hora_desde, c.hora_desde), coalesce(h.hora_hasta, c.hora_hasta), coalesce(h.activo, true)
  from tenis_config c
  left join tenis_horarios h on h.dia_semana = extract(isodow from p_fecha)::int
  where c.id
$$;


ALTER FUNCTION "public"."tenis_horario_dia"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_horario_json"("p_fecha" "date") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('desde', to_char(h.hora_desde, 'HH24:MI'), 'hasta', to_char(h.hora_hasta, 'HH24:MI'),
                            'abierto', h.activo)
  from tenis_horario_dia(p_fecha) h
$$;


ALTER FUNCTION "public"."tenis_horario_json"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_horarios_guardar"("p" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_rows jsonb := case when jsonb_typeof(p) = 'object' then p->'horarios' else p end;
  v_e    jsonb;
  v_dia  int;
  v_h    record;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if v_rows is null or jsonb_typeof(v_rows) <> 'array' then
    perform tenis_error('parametros');
  end if;

  begin
    for v_e in select e from jsonb_array_elements(v_rows) e loop
      v_dia := (v_e->>'dia_semana')::int;
      if v_dia is null or v_dia not between 1 and 7 then
        perform tenis_error('config_invalida');
      end if;
      -- Horario actual del día (2026-11-23 es lunes = ISO 1).
      select * into v_h from tenis_horario_dia('2026-11-22'::date + v_dia);
      insert into tenis_horarios as t (dia_semana, hora_desde, hora_hasta, activo, updated_by)
      values (v_dia,
              coalesce(nullif(v_e->>'hora_desde', '')::time, v_h.hora_desde),
              coalesce(nullif(v_e->>'hora_hasta', '')::time, v_h.hora_hasta),
              coalesce((v_e->>'activo')::boolean, v_h.activo),
              auth.uid())
      on conflict (dia_semana) do update set
        hora_desde = excluded.hora_desde,
        hora_hasta = excluded.hora_hasta,
        activo     = excluded.activo,
        updated_by = excluded.updated_by;
    end loop;
  exception
    when check_violation or invalid_text_representation or invalid_datetime_format
         or datetime_field_overflow or numeric_value_out_of_range then
      perform tenis_error('config_invalida');
  end;

  return tenis_horarios_json();
end;
$$;


ALTER FUNCTION "public"."tenis_horarios_guardar"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_horarios_json"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_agg(jsonb_build_object(
           'dia_semana', d,
           'hora_desde', to_char(coalesce(h.hora_desde, c.hora_desde), 'HH24:MI'),
           'hora_hasta', to_char(coalesce(h.hora_hasta, c.hora_hasta), 'HH24:MI'),
           'activo',     coalesce(h.activo, true)) order by d)
  from generate_series(1, 7) d
  cross join tenis_config c
  left join tenis_horarios h on h.dia_semana = d
  where c.id
$$;


ALTER FUNCTION "public"."tenis_horarios_json"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_hoy"() RETURNS "date"
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  select tenis_local(tenis_ahora())::date
$$;


ALTER FUNCTION "public"."tenis_hoy"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_infraccion_crear"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p_tipo is null or p_tipo not in ('no_show', 'jugadores_incorrectos', 'otra') then
    perform tenis_error('parametros');
  end if;
  return tenis_registrar_infraccion(p_socio_id, p_invitado_id, p_reserva_id, p_tipo, p_nota, auth.uid());
end;
$$;


ALTER FUNCTION "public"."tenis_infraccion_crear"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_infraccion_perdonar"("p_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  update tenis_infracciones set perdonada = true where id = p_id;
  if not found then
    perform tenis_error('infraccion_inexistente');
  end if;
  return jsonb_build_object('id', p_id, 'perdonada', true);
end;
$$;


ALTER FUNCTION "public"."tenis_infraccion_perdonar"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_infracciones_listar"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_hoy date := tenis_hoy();
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;

  return jsonb_build_object(
    'infracciones', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',            x.id,
        'socio_id',      x.socio_id,
        'invitado_id',   x.invitado_id,
        'nombre',        tenis_nombre_persona(x.socio_id, x.invitado_id),
        'tipo',          x.tipo,
        'nota',          x.nota,
        'perdonada',     x.perdonada,
        'automatica',    x.creado_por is null,
        'reserva_id',    x.reserva_id,
        'reserva_inicio', (select r.inicio from tenis_reservas r where r.id = x.reserva_id),
        'created_at',    x.created_at,
        'infracciones_persona', (
          select count(*) from tenis_infracciones y
          where not y.perdonada
            and ((x.socio_id is not null and y.socio_id = x.socio_id)
              or (x.invitado_id is not null and y.invitado_id = x.invitado_id))
        ),
        'suspendido', tenis_suspendido(x.socio_id, x.invitado_id, v_hoy)
      ) order by x.created_at desc)
      from (
        select * from tenis_infracciones
        where created_at >= tenis_ahora() - interval '365 days'
        order by created_at desc
        limit 500
      ) x
    ), '[]'::jsonb),
    'suspensiones', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',          s.id,
        'socio_id',    s.socio_id,
        'invitado_id', s.invitado_id,
        'nombre',      tenis_nombre_persona(s.socio_id, s.invitado_id),
        'desde',       s.desde,
        'hasta',       s.hasta,
        'motivo',      s.motivo,
        'created_at',  s.created_at
      ) order by s.desde)
      from tenis_suspensiones s
      where s.levantada_at is null and s.hasta >= v_hoy
    ), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_infracciones_listar"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_invitado_comprobante"("p_reserva_id" "uuid", "p_token_hash" "text", "p_path" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_r tenis_reservas%rowtype;
begin
  select * into v_r from tenis_reservas where id = p_reserva_id for update;
  if not found or p_token_hash is null or v_r.confirmacion_token_hash is distinct from p_token_hash then
    perform tenis_error('token_invalido');
  end if;
  if v_r.estado <> 'pendiente_comprobante' or v_r.comprobante_estado = 'aprobado' then
    perform tenis_error('estado_invalido');
  end if;
  if v_r.comprobante_vence_at <= tenis_ahora() then
    perform tenis_error('comprobante_vencido');
  end if;
  if p_path is null or p_path not like p_reserva_id::text || '/%' or p_path like '%..%' then
    perform tenis_error('path_invalido');
  end if;

  update tenis_reservas
     set comprobante_path = p_path, comprobante_estado = 'pendiente', comprobante_motivo = null
   where id = p_reserva_id;

  return jsonb_build_object('reserva_id', p_reserva_id, 'comprobante_estado', 'pendiente',
                            'comprobante_path', p_path, 'comprobante_vence_at', v_r.comprobante_vence_at);
end;
$$;


ALTER FUNCTION "public"."tenis_invitado_comprobante"("p_reserva_id" "uuid", "p_token_hash" "text", "p_path" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_invitado_confirmar"("p_token_hash" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_r     tenis_reservas%rowtype;
  v_ahora timestamptz := tenis_ahora();
  v_horas int := (select c.comprobante_horas_antes from tenis_config c where c.id);
begin
  if p_token_hash is null then
    perform tenis_error('token_invalido');
  end if;
  select * into v_r from tenis_reservas where confirmacion_token_hash = p_token_hash for update;
  if not found then
    perform tenis_error('token_invalido');
  end if;

  if v_r.estado = 'pendiente_confirmacion' then
    if v_r.hold_vence_at <= v_ahora then
      perform tenis_error('hold_vencido');
    end if;
    update tenis_reservas
       set estado = 'pendiente_comprobante',
           hold_vence_at = null,
           comprobante_vence_at = v_r.inicio - make_interval(hours => v_horas)
     where id = v_r.id;
  elsif v_r.estado = 'vencida' then
    perform tenis_error('hold_vencido');
  elsif v_r.estado = 'cancelada' then
    perform tenis_error('reserva_cancelada', coalesce(v_r.cancelacion_motivo, ''));
  elsif v_r.estado not in ('pendiente_comprobante', 'confirmada', 'jugada') then
    perform tenis_error('estado_invalido');
  end if;

  return tenis_reserva_resumen(v_r.id) || jsonb_build_object(
    'alias',              (select c.alias_pago from tenis_config c where c.id),
    'comprobante_motivo', (select r.comprobante_motivo from tenis_reservas r where r.id = v_r.id),
    'titular_nombre',     tenis_nombre_persona(null, v_r.titular_invitado_id)
  );
end;
$$;


ALTER FUNCTION "public"."tenis_invitado_confirmar"("p_token_hash" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_invitado_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular" "jsonb", "p_jugadores" "jsonb", "p_token_hash" "text", "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare
  v_cfg   tenis_config%rowtype;
  v_ahora timestamptz := tenis_ahora();
  v_dni   text;
  v_mail  text;
  v_t     record;
  v_hold  timestamptz;
  v_res   jsonb;
begin
  select * into v_cfg from tenis_config where id;
  if p_titular is null or jsonb_typeof(p_titular) <> 'object'
     or p_token_hash is null or length(p_token_hash) < 32 or p_inicio is null then
    perform tenis_error('parametros');
  end if;

  v_dni  := tenis_norm_dni(p_titular->>'dni');
  v_mail := nullif(lower(btrim(p_titular->>'email')), '');
  if v_dni is null or v_dni !~ '^[0-9A-Z]{5,12}$' then
    perform tenis_error('dni_invalido');
  end if;
  if nullif(btrim(p_titular->>'nombre'), '') is null or nullif(btrim(p_titular->>'apellido'), '') is null then
    perform tenis_error('invitado_incompleto');
  end if;
  if v_mail is null or v_mail !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    perform tenis_error('email_invalido');
  end if;
  if tenis_socio_activo_por_dni(v_dni) is not null then
    perform tenis_error('titular_es_socio');
  end if;
  if p_jugadores is not null and jsonb_typeof(p_jugadores) = 'array' and exists (
    select 1 from jsonb_array_elements(p_jugadores) e
    where jsonb_typeof(e) = 'object' and (e ? 'socio_id' or e ? 'a_designar' or e ? 'invitado_id')
  ) then
    perform tenis_error('parametros');
  end if;
  if p_inicio - make_interval(hours => v_cfg.comprobante_horas_antes)
     <= v_ahora + make_interval(mins => v_cfg.hold_min) then
    perform tenis_error('plazo_invitado');
  end if;

  select * into v_t from tenis_resolver_persona(jsonb_build_object('invitado', p_titular), true);
  v_hold := v_ahora + make_interval(mins => v_cfg.hold_min);

  v_res := tenis_crear_reserva(p_cancha_id, p_inicio, p_modalidad, null, v_t.invitado_id, p_jugadores,
                               'invitado', 'pendiente_confirmacion', true, null, v_hold, p_token_hash,
                               p_comentario, false);

  return v_res || jsonb_build_object('hold_vence_at', v_hold);
end;
$_$;


ALTER FUNCTION "public"."tenis_invitado_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular" "jsonb", "p_jugadores" "jsonb", "p_token_hash" "text", "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_jugador_turno_seguido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone, "p_excluir_reserva" "uuid" DEFAULT NULL::"uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select (p_socio_id is not null or p_invitado_id is not null) and exists (
    select 1
    from tenis_reserva_jugadores j
    join tenis_reservas r on r.id = j.reserva_id
    where r.id is distinct from p_excluir_reserva
      and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
      and (r.fin = p_inicio or r.inicio = p_fin)
      and ((p_socio_id is not null and j.socio_id = p_socio_id)
        or (p_invitado_id is not null and j.invitado_id = p_invitado_id))
  )
$$;


ALTER FUNCTION "public"."tenis_jugador_turno_seguido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone, "p_excluir_reserva" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_jugadores_corregir"("p_reserva_id" "uuid", "p_jugadores" "jsonb", "p_registrar_infraccion" boolean DEFAULT false, "p_nota" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_r      tenis_reservas%rowtype;
  v_socios uuid[];
  v_invs   uuid[];
  v_item   jsonb;
  v_p      record;
  v_j      record;
  v_c      record;
  v_clave  text;
  v_inf    jsonb;
  i        int;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  select * into v_r from tenis_reservas where id = p_reserva_id for update;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  if v_r.estado not in ('confirmada', 'pendiente_comprobante') then
    perform tenis_error('estado_invalido');
  end if;
  if v_r.fin <= tenis_ahora() then
    perform tenis_error('reserva_finalizada');
  end if;
  if p_jugadores is null or jsonb_typeof(p_jugadores) <> 'array' then
    perform tenis_error('parametros');
  end if;
  if jsonb_array_length(p_jugadores) <> (case when v_r.modalidad = 'singles' then 1 else 3 end) then
    perform tenis_error('cantidad_jugadores');
  end if;

  v_socios := array[v_r.titular_socio_id];
  v_invs   := array[v_r.titular_invitado_id];
  for v_item in select e from jsonb_array_elements(p_jugadores) e loop
    select * into v_p from tenis_resolver_jugador(v_item, p_reserva_id, true);
    for i in 1 .. array_length(v_socios, 1) loop
      if (v_p.socio_id is not null and v_socios[i] = v_p.socio_id)
         or (v_p.invitado_id is not null and v_invs[i] = v_p.invitado_id) then
        perform tenis_error('jugadores_duplicados', tenis_nombre_persona(v_p.socio_id, v_p.invitado_id));
      end if;
    end loop;
    v_socios := array_append(v_socios, v_p.socio_id);
    v_invs   := array_append(v_invs, v_p.invitado_id);
  end loop;

  for v_clave in
    select k from unnest(v_socios, v_invs) as u(s, iv)
    cross join lateral (select coalesce('s:' || u.s::text, 'i:' || u.iv::text) as k) kk
    where k is not null
    order by k
  loop
    perform tenis_lock(v_clave);
  end loop;

  for i in 2 .. array_length(v_socios, 1) loop
    if (v_socios[i] is not null or v_invs[i] is not null) and not exists (
      select 1 from tenis_reserva_jugadores j
      where j.reserva_id = p_reserva_id
        and ((v_socios[i] is not null and j.socio_id = v_socios[i])
          or (v_invs[i] is not null and j.invitado_id = v_invs[i]))
    ) then
      perform tenis_validar_persona(v_socios[i], v_invs[i], tenis_local(v_r.inicio)::date, false);
      if exists (
        select 1
        from tenis_reserva_jugadores j
        join tenis_reservas r on r.id = j.reserva_id
        where r.id <> p_reserva_id
          and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
          and r.rango && v_r.rango
          and ((v_socios[i] is not null and j.socio_id = v_socios[i])
            or (v_invs[i] is not null and j.invitado_id = v_invs[i]))
      ) then
        perform tenis_error('jugador_ocupado', tenis_nombre_persona(v_socios[i], v_invs[i]));
      end if;
    end if;
  end loop;

  perform tenis_jugadores_sincronizar(p_reserva_id, v_socios, v_invs);

  for v_j in select * from tenis_reserva_jugadores where reserva_id = p_reserva_id and not cobrado loop
    select * into v_c from tenis_cargo_jugador(v_j.socio_id, v_j.invitado_id, v_r.inicio, v_r.modalidad, p_reserva_id);
    if v_c.cargo is distinct from v_j.cargo or v_c.motivo is distinct from v_j.motivo_cargo then
      update tenis_reserva_jugadores set cargo = v_c.cargo, motivo_cargo = v_c.motivo where id = v_j.id;
    end if;
  end loop;

  if coalesce(p_registrar_infraccion, false) then
    v_inf := tenis_registrar_infraccion(v_r.titular_socio_id, v_r.titular_invitado_id, p_reserva_id,
                                        'jugadores_incorrectos', p_nota, auth.uid());
  end if;

  return tenis_reserva_resumen(p_reserva_id, true) || jsonb_build_object('infraccion', v_inf);
end;
$$;


ALTER FUNCTION "public"."tenis_jugadores_corregir"("p_reserva_id" "uuid", "p_jugadores" "jsonb", "p_registrar_infraccion" boolean, "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_jugadores_sincronizar"("p_reserva_id" "uuid", "p_socios" "uuid"[], "p_invs" "uuid"[]) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_need int := 0;
  v_have int;
  i      int;
begin
  for i in 2 .. coalesce(array_length(p_socios, 1), 1) loop
    if p_socios[i] is null and p_invs[i] is null then
      v_need := v_need + 1;
    end if;
  end loop;

  delete from tenis_reserva_jugadores j
   where j.reserva_id = p_reserva_id
     and not j.es_titular
     and not j.a_designar
     and not exists (
       select 1 from unnest(p_socios, p_invs) as u(s, iv)
       where (u.s is not null and u.s = j.socio_id) or (u.iv is not null and u.iv = j.invitado_id)
     );

  select count(*) into v_have from tenis_reserva_jugadores where reserva_id = p_reserva_id and a_designar;
  if v_have > v_need then
    delete from tenis_reserva_jugadores
     where id in (select j.id from tenis_reserva_jugadores j
                   where j.reserva_id = p_reserva_id and j.a_designar
                   order by j.cobrado, j.id
                   limit v_have - v_need);
  end if;

  for i in 2 .. coalesce(array_length(p_socios, 1), 1) loop
    if p_socios[i] is not null or p_invs[i] is not null then
      insert into tenis_reserva_jugadores (reserva_id, socio_id, invitado_id, es_titular, cargo)
      select p_reserva_id, p_socios[i], p_invs[i], false, 0
      where not exists (
        select 1 from tenis_reserva_jugadores j
        where j.reserva_id = p_reserva_id
          and ((p_socios[i] is not null and j.socio_id = p_socios[i])
            or (p_invs[i] is not null and j.invitado_id = p_invs[i]))
      );
    end if;
  end loop;

  if v_need > v_have then
    insert into tenis_reserva_jugadores (reserva_id, a_designar, es_titular, cargo)
    select p_reserva_id, true, false, 0 from generate_series(1, v_need - v_have);
  end if;
end;
$$;


ALTER FUNCTION "public"."tenis_jugadores_sincronizar"("p_reserva_id" "uuid", "p_socios" "uuid"[], "p_invs" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_jugadores_tg_monto_cobrado"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if not new.cobrado then
    new.monto_cobrado := null;
  elsif new.monto_cobrado is null then
    new.monto_cobrado := new.cargo;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."tenis_jugadores_tg_monto_cobrado"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_local"("p_ts" timestamp with time zone) RETURNS timestamp without time zone
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  select p_ts at time zone 'America/Argentina/Buenos_Aires'
$$;


ALTER FUNCTION "public"."tenis_local"("p_ts" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_lock"("p_clave" "text") RETURNS "void"
    LANGUAGE "sql"
    SET "search_path" TO 'public'
    AS $$
  select pg_advisory_xact_lock(hashtextextended('tenis:' || p_clave, 0))
$$;


ALTER FUNCTION "public"."tenis_lock"("p_clave" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_mis_reservas"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_socio uuid := get_socio_id();
  v_ahora timestamptz := tenis_ahora();
  v_horas int := (select c.cancelacion_horas from tenis_config c where c.id);
begin
  if v_socio is null then
    perform tenis_error('sin_socio');
  end if;

  return coalesce((
    select jsonb_agg(
      tenis_reserva_resumen(r.id) || jsonb_build_object(
        'es_titular',       r.titular_socio_id = v_socio,
        'mi_socio_id',      v_socio,
        'mi_cargo',         j.cargo,
        'mi_motivo',        j.motivo_cargo,
        'mi_cobrado',       j.cobrado,
        'mi_cargo_no_show', j.cargo_no_show,
        'mi_cargo_no_show_cobrado', j.cargo_no_show_cobrado,
        'cancelable_hasta', r.inicio - make_interval(hours => v_horas),
        'puede_cancelar',   r.titular_socio_id = v_socio and r.estado = 'confirmada'
                            and r.inicio - make_interval(hours => v_horas) >= v_ahora
      ) order by r.inicio)
    from tenis_reservas r
    join tenis_reserva_jugadores j on j.reserva_id = r.id and j.socio_id = v_socio
    where r.estado <> 'vencida'
      and r.inicio >= v_ahora - interval '30 days'
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."tenis_mis_reservas"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_nombre_perfil"("p_profile_id" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(
    (select tenis_nombre_socio(s.id) from socios s where s.profile_id = p_profile_id limit 1),
    (select nullif(btrim(p.nombre), '') from profiles p where p.id = p_profile_id))
$$;


ALTER FUNCTION "public"."tenis_nombre_perfil"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_nombre_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case
    when p_socio_id is not null then tenis_nombre_socio(p_socio_id)
    when p_invitado_id is null then 'Socio a designar'
    else (select btrim(coalesce(i.nombre, '') || ' ' || coalesce(i.apellido, ''))
            from tenis_invitados i where i.id = p_invitado_id)
  end
$$;


ALTER FUNCTION "public"."tenis_nombre_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_nombre_socio"("p_socio_id" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(nullif(btrim(s.nombre_padron), ''), p.nombre)
  from socios s left join profiles p on p.id = s.profile_id
  where s.id = p_socio_id
$$;


ALTER FUNCTION "public"."tenis_nombre_socio"("p_socio_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_norm_comentario"("p" "text") RETURNS "text"
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
declare
  v text := nullif(btrim(coalesce(p, '')), '');
begin
  if length(v) > 280 then
    perform tenis_error('comentario_largo');
  end if;
  return v;
end;
$$;


ALTER FUNCTION "public"."tenis_norm_comentario"("p" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_norm_dni"("p_dni" "text") RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select nullif(upper(regexp_replace(coalesce(p_dni, ''), '[^0-9A-Za-z]', '', 'g')), '')
$$;


ALTER FUNCTION "public"."tenis_norm_dni"("p_dni" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_novedad_borrar"("p_id" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  delete from tenis_novedades where id = p_id;
  if not found then
    perform tenis_error('novedad_inexistente');
  end if;
  return true;
end;
$$;


ALTER FUNCTION "public"."tenis_novedad_borrar"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_novedad_guardar"("p" "jsonb") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_id  uuid;
  v_tit text := nullif(btrim(p->>'titulo'), '');
  v_txt text := nullif(btrim(p->>'texto'), '');
  v_des boolean;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    perform tenis_error('parametros');
  end if;
  if v_tit is null or v_txt is null or length(v_tit) > 120 or length(v_txt) > 4000 then
    perform tenis_error('novedad_invalida');
  end if;
  begin
    v_id  := nullif(p->>'id', '')::uuid;
    v_des := coalesce((p->>'destacada')::boolean, false);
  exception when invalid_text_representation then
    perform tenis_error('novedad_invalida');
  end;

  if v_id is null then
    insert into tenis_novedades (titulo, texto, destacada, creado_por, created_at, updated_at)
    values (v_tit, v_txt, v_des, auth.uid(), tenis_ahora(), tenis_ahora())
    returning id into v_id;
  else
    update tenis_novedades
       set titulo = v_tit, texto = v_txt, destacada = v_des, updated_at = tenis_ahora()
     where id = v_id;
    if not found then
      perform tenis_error('novedad_inexistente');
    end if;
  end if;
  return v_id;
end;
$$;


ALTER FUNCTION "public"."tenis_novedad_guardar"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_novedad_marcar_enviada"("p_id" "uuid", "p_push" integer, "p_mails" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_n tenis_novedades%rowtype;
begin
  update tenis_novedades
     set enviada_at         = coalesce(enviada_at, tenis_ahora()),
         push_enviados      = case when p_push is null then push_enviados else greatest(p_push, 0) end,
         push_terminado_at  = case when p_push is null then push_terminado_at else tenis_ahora() end,
         mails_enviados     = case when p_mails is null then mails_enviados else greatest(p_mails, 0) end,
         envio_terminado_at = case when p_mails is null then envio_terminado_at else tenis_ahora() end
   where id = p_id
  returning * into v_n;
  if not found then
    perform tenis_error('novedad_inexistente');
  end if;
  return jsonb_build_object('id', v_n.id, 'enviada_at', v_n.enviada_at,
                            'push_enviados', v_n.push_enviados, 'mails_enviados', v_n.mails_enviados,
                            'envio_completo', v_n.envio_terminado_at is not null);
end;
$$;


ALTER FUNCTION "public"."tenis_novedad_marcar_enviada"("p_id" "uuid", "p_push" integer, "p_mails" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_novedad_reclamar"("p_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_n tenis_novedades%rowtype;
begin
  update tenis_novedades
     set enviada_at = tenis_ahora()
   where id = p_id
     and envio_terminado_at is null
     and (enviada_at is null or enviada_at <= tenis_ahora() - interval '15 minutes')
  returning * into v_n;
  if found then
    return jsonb_build_object('estado', 'reclamada', 'titulo', v_n.titulo, 'texto', v_n.texto,
                              'enviada_at', v_n.enviada_at, 'push_hecho', v_n.push_terminado_at is not null,
                              'push_enviados', v_n.push_enviados);
  end if;
  select * into v_n from tenis_novedades where id = p_id;
  if not found then
    return jsonb_build_object('estado', 'inexistente');
  end if;
  return jsonb_build_object('estado', case when v_n.envio_terminado_at is not null then 'ya_enviada' else 'en_curso' end,
                            'enviada_at', v_n.enviada_at);
end;
$$;


ALTER FUNCTION "public"."tenis_novedad_reclamar"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_novedades_listar"("p_limit" integer DEFAULT 20) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if auth.uid() is null then
    perform tenis_error('no_autorizado');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', n.id, 'titulo', n.titulo, 'texto', n.texto, 'destacada', n.destacada,
             'created_at', n.created_at, 'updated_at', n.updated_at, 'enviada_at', n.enviada_at,
             'push_enviados', n.push_enviados, 'mails_enviados', n.mails_enviados,
             'envio_completo', n.envio_terminado_at is not null,
             'creado_por_nombre', tenis_nombre_perfil(n.creado_por))
           order by n.destacada desc, n.created_at desc, n.id)
    from (select * from tenis_novedades
          order by destacada desc, created_at desc, id
          limit least(greatest(coalesce(p_limit, 20), 1), 100)) n
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."tenis_novedades_listar"("p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_perfil_gestor"("p_profile_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (
    select 1 from profiles p
    where p.id = p_profile_id
      and p.activo
      and (
        p.rol = 'admin' or 'admin' = any (coalesce(p.roles, '{}'))
        or ((p.rol = 'subcomision' or 'subcomision' = any (coalesce(p.roles, '{}')))
            and p.deporte = 'tenis')
      )
  )
$$;


ALTER FUNCTION "public"."tenis_perfil_gestor"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_perfil_staff"("p_profile_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select tenis_perfil_gestor(p_profile_id) or exists (
    select 1 from profiles p
    where p.id = p_profile_id
      and p.activo
      and (p.rol = 'canchero' or 'canchero' = any (coalesce(p.roles, '{}')))
  )
$$;


ALTER FUNCTION "public"."tenis_perfil_staff"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_precio"("p_es_socio" boolean, "p_modalidad" "text") RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case
    when p_es_socio and p_modalidad = 'singles' then c.precio_socio_single
    when p_es_socio then c.precio_socio_dobles
    when p_modalidad = 'singles' then c.precio_nosocio_single
    else c.precio_nosocio_dobles
  end
  from tenis_config c where c.id
$$;


ALTER FUNCTION "public"."tenis_precio"("p_es_socio" boolean, "p_modalidad" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_procesar"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ahora   timestamptz := tenis_ahora();
  v_holds   jsonb := '[]'::jsonb;
  v_comp    jsonb := '[]'::jsonb;
  v_jugadas jsonb := '[]'::jsonb;
  v_noshows jsonb := '[]'::jsonb;
  v_sinrev  jsonb := '[]'::jsonb;
  v_res     text;
  v_r       record;
  v_total   int;
  v_inf     jsonb;
begin
  for v_r in
    select * from tenis_reservas
    where estado = 'pendiente_confirmacion' and hold_vence_at <= v_ahora
    for update skip locked
  loop
    update tenis_reservas set estado = 'vencida' where id = v_r.id;
    v_holds := v_holds || jsonb_build_array(tenis_aviso(v_r.id));
  end loop;

  for v_r in
    select * from tenis_reservas
    where estado = 'pendiente_comprobante'
      and comprobante_vence_at <= v_ahora
      and comprobante_estado is distinct from 'pendiente'
    for update skip locked
  loop
    update tenis_reservas
       set estado = 'cancelada', cancelada_at = v_ahora,
           cancelacion_motivo = 'No se recibió el comprobante a tiempo'
     where id = v_r.id;
    v_comp := v_comp || jsonb_build_array(tenis_aviso(v_r.id));
  end loop;

  for v_r in
    select * from tenis_reservas
    where estado = 'pendiente_comprobante'
      and comprobante_estado = 'pendiente'
      and fin <= v_ahora
    for update skip locked
  loop
    v_res := case when exists (select 1 from tenis_reserva_jugadores j
                                where j.reserva_id = v_r.id and j.check_in_at is not null)
                  then 'jugada' else 'no_show' end;
    update tenis_reservas set estado = v_res where id = v_r.id;
    v_sinrev := v_sinrev || jsonb_build_array(tenis_aviso(v_r.id) || jsonb_build_object('resultado', v_res));
  end loop;

  for v_r in
    select * from tenis_reservas
    where estado = 'confirmada' and fin <= v_ahora
    for update skip locked
  loop
    if exists (select 1 from tenis_reserva_jugadores j
                where j.reserva_id = v_r.id and j.check_in_at is not null) then
      update tenis_reservas set estado = 'jugada' where id = v_r.id;
      v_jugadas := v_jugadas || jsonb_build_array(v_r.id);
    else
      select coalesce(sum(tenis_precio(j.socio_id is not null or j.a_designar, v_r.modalidad)), 0)::int into v_total
      from tenis_reserva_jugadores j
      where j.reserva_id = v_r.id and not j.cobrado;

      update tenis_reserva_jugadores
         set cargo = 0, motivo_cargo = 'no_show'
       where reserva_id = v_r.id and not es_titular and not cobrado;

      update tenis_reserva_jugadores
         set cargo         = case when cobrado then cargo else v_total end,
             motivo_cargo  = case when cobrado then motivo_cargo else 'no_show' end,
             cargo_no_show = case when cobrado then v_total else 0 end,
             cargo_no_show_cobrado = false
       where reserva_id = v_r.id and es_titular;

      update tenis_reservas set estado = 'no_show' where id = v_r.id;

      v_inf := tenis_registrar_infraccion(v_r.titular_socio_id, v_r.titular_invitado_id, v_r.id,
                                          'no_show', 'Ausencia sin aviso (automática)', null);

      v_noshows := v_noshows || jsonb_build_array(
        tenis_aviso(v_r.id) || jsonb_build_object(
          'cargo_titular', v_total,
          'infraccion_id', v_inf->'infraccion_id',
          'advertencia',   v_inf->'advertencia'
        ));
    end if;
  end loop;

  delete from tenis_invitados_intentos where created_at < v_ahora - interval '24 hours';

  return jsonb_build_object(
    'ahora',                 v_ahora,
    'holds_vencidos',        v_holds,
    'comprobantes_vencidos', v_comp,
    'jugadas',               v_jugadas,
    'no_shows',              v_noshows,
    'comprobantes_sin_revisar', v_sinrev
  );
end;
$$;


ALTER FUNCTION "public"."tenis_procesar"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_registrar_infraccion"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text", "p_creado_por" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_primera boolean;
  v_id      uuid;
begin
  if (p_socio_id is null) = (p_invitado_id is null) then
    perform tenis_error('persona_requerida');
  end if;
  perform tenis_lock(coalesce('s:' || p_socio_id::text, 'i:' || p_invitado_id::text));

  v_primera := not exists (
    select 1 from tenis_infracciones x
    where (p_socio_id is not null and x.socio_id = p_socio_id)
       or (p_invitado_id is not null and x.invitado_id = p_invitado_id)
  );

  insert into tenis_infracciones (socio_id, invitado_id, reserva_id, tipo, nota, perdonada, creado_por)
  values (p_socio_id, p_invitado_id, p_reserva_id, p_tipo,
          case when v_primera
               then coalesce(nullif(btrim(p_nota), '') || ' · ', '') || 'Advertencia: primera infracción'
               else nullif(btrim(p_nota), '') end,
          v_primera, p_creado_por)
  returning id into v_id;

  return jsonb_build_object('infraccion_id', v_id, 'advertencia', v_primera);
end;
$$;


ALTER FUNCTION "public"."tenis_registrar_infraccion"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text", "p_creado_por" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reporte"("p_tipo" "text", "p_desde" "date", "p_hasta" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_filas jsonb;
  v_total jsonb;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if p_tipo is null or p_tipo not in ('uso_mensual', 'uso_diario', 'uso_hora', 'uso_general', 'uso_tipo',
                                      'ranking_reservas', 'ranking_cancelaciones') then
    perform tenis_error('reporte_invalido');
  end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 366 then
    perform tenis_error('rango_invalido');
  end if;

  if p_tipo in ('uso_mensual', 'uso_diario', 'uso_hora', 'uso_general') then
    with g as (
      select case p_tipo when 'uso_mensual' then to_char(m.fecha, 'YYYY-MM')
                         when 'uso_diario'  then lpad(extract(isodow from m.fecha)::int::text, 2, '0')
                         when 'uso_hora'    then to_char(tenis_local(m.inicio), 'HH24') || ':00'
                         else lpad(c.orden::text, 4, '0') || c.nombre end as orden,
             case p_tipo when 'uso_mensual' then to_jsonb(to_char(m.fecha, 'YYYY-MM'))
                         when 'uso_diario'  then to_jsonb(extract(isodow from m.fecha)::int)
                         when 'uso_hora'    then to_jsonb(to_char(tenis_local(m.inicio), 'HH24') || ':00')
                         else to_jsonb(c.nombre) end as clave,
             (case when p_tipo = 'uso_general' then c.id end) as cancha_id,
             coalesce(sum(m.minutos) filter (where m.bloque_tipo is null), 0)::int as disp,
             coalesce(sum(m.minutos) filter (where m.bloque_tipo is null and m.reserva_origen is not null), 0)::int as res
      from tenis_reporte_modulos(p_desde, p_hasta) m
      join tenis_canchas c on c.id = m.cancha_id
      group by 1, 2, 3
    )
    select jsonb_agg(jsonb_build_object(
             case p_tipo when 'uso_mensual' then 'mes' when 'uso_diario' then 'dia_semana'
                         when 'uso_hora' then 'hora' else 'cancha' end, g.clave,
             'minutos_disponibles', g.disp,
             'minutos_reservados',  g.res,
             'uso',        coalesce(round(100.0 * g.res / nullif(g.disp, 0), 1), 0),
             'porcentaje', coalesce(round(100.0 * g.res / nullif(g.disp, 0), 1), 0))
           || case when g.cancha_id is not null then jsonb_build_object('cancha_id', g.cancha_id) else '{}'::jsonb end
           order by g.orden),
           jsonb_build_object(
             'minutos_disponibles', coalesce(sum(g.disp), 0),
             'minutos_reservados',  coalesce(sum(g.res), 0),
             'uso',        coalesce(round(100.0 * sum(g.res) / nullif(sum(g.disp), 0), 1), 0),
             'porcentaje', coalesce(round(100.0 * sum(g.res) / nullif(sum(g.disp), 0), 1), 0))
      into v_filas, v_total
    from g;

  elsif p_tipo = 'uso_tipo' then
    with m as (
      select coalesce(x.bloque_tipo, case when x.reserva_origen is null then 'libre'
                                          else tenis_tipo_reserva(x.reserva_origen) end) as tipo,
             x.minutos
      from tenis_reporte_modulos(p_desde, p_hasta) x
    ), g as (select m.tipo, sum(m.minutos)::int as minutos from m group by m.tipo)
    select jsonb_agg(jsonb_build_object('tipo', g.tipo, 'minutos', g.minutos,
                                        'porcentaje', round(100.0 * g.minutos / nullif((select sum(minutos) from g), 0), 1))
                     order by g.minutos desc, g.tipo),
           jsonb_build_object('minutos', coalesce(sum(g.minutos), 0))
      into v_filas, v_total
    from g;

  else
    with part as (
      select j.socio_id, j.invitado_id, r.estado, j.es_titular,
             tenis_cancelado_por_tipo(r.cancelada_por, r.titular_socio_id) as cancelo
      from tenis_reserva_jugadores j
      join tenis_reservas r on r.id = j.reserva_id
      where not j.a_designar
        and r.estado not in ('vencida', 'pendiente_confirmacion')
        and r.inicio >= tenis_ts(p_desde, '00:00') and r.inicio < tenis_ts(p_hasta + 1, '00:00')
    ), g as (
      select p.socio_id, p.invitado_id,
             count(*) filter (where p.estado in ('pendiente_comprobante', 'confirmada', 'jugada'))::int as reservas,
             count(*) filter (where p.estado = 'cancelada' and p.es_titular and p.cancelo = 'titular')::int as cancelaciones,
             count(*) filter (where p.estado = 'no_show')::int as no_shows
      from part p
      group by p.socio_id, p.invitado_id
    ), f as (
      select g.*, g.reservas + g.cancelaciones + g.no_shows as total,
             tenis_nombre_persona(g.socio_id, g.invitado_id) as nombre,
             (select s.numero_socio from socios s where s.id = g.socio_id) as numero_socio,
             case when p_tipo = 'ranking_reservas' then g.reservas else g.cancelaciones end as clave
      from g
      where g.reservas + g.cancelaciones + g.no_shows > 0
        and (p_tipo = 'ranking_reservas' or g.cancelaciones > 0)
    ), t as (select * from f order by clave desc, total desc, nombre limit 200)
    select jsonb_agg(jsonb_build_object(
             'socio_id',      t.socio_id,
             'invitado_id',   t.invitado_id,
             'tipo',          case when t.socio_id is not null then 'socio' else 'invitado' end,
             'nombre',        t.nombre,
             'numero_socio',  t.numero_socio,
             'reservas',      t.reservas,
             'cancelaciones', t.cancelaciones,
             'no_shows',      t.no_shows,
             'total',         t.total,
             'cumplimiento',  round(100.0 * t.reservas / nullif(t.total, 0), 1))
           order by t.clave desc, t.total desc, t.nombre)
      into v_filas
    from t;
  end if;

  return jsonb_build_object('tipo', p_tipo, 'desde', p_desde, 'hasta', p_hasta,
                            'filas', coalesce(v_filas, '[]'::jsonb))
         || case when v_total is not null then jsonb_build_object('total', v_total) else '{}'::jsonb end;
end;
$$;


ALTER FUNCTION "public"."tenis_reporte"("p_tipo" "text", "p_desde" "date", "p_hasta" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reporte_modulos"("p_desde" "date", "p_hasta" "date") RETURNS TABLE("fecha" "date", "cancha_id" "uuid", "inicio" timestamp with time zone, "minutos" integer, "bloque_tipo" "text", "reserva_origen" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  with cfg as (select c.modulo_min from tenis_config c where c.id),
  dias as (select d::date as fecha from generate_series(p_desde::timestamp, p_hasta::timestamp, interval '1 day') d),
  mods as (
    select d.fecha, c.id as cancha_id, m as inicio, m + make_interval(mins => cfg.modulo_min) as fin
    from dias d
    cross join cfg
    cross join lateral tenis_horario_dia(d.fecha) h
    join tenis_canchas c on c.activa
    cross join lateral generate_series(tenis_ts(d.fecha, h.hora_desde),
                                       tenis_ts(d.fecha, h.hora_hasta) - make_interval(mins => cfg.modulo_min),
                                       make_interval(mins => cfg.modulo_min)) m
    where h.activo
  ),
  bloques as (select b.cancha_id, b.inicio, b.fin, b.tipo from dias d cross join lateral tenis_bloques_dia(d.fecha) b),
  reservas as (
    select r.cancha_id, r.inicio, r.fin, r.origen from tenis_reservas r
    where r.estado in ('pendiente_comprobante', 'confirmada', 'jugada', 'no_show')
      and r.inicio < tenis_ts(p_hasta + 1, '00:00') and r.fin > tenis_ts(p_desde, '00:00')
  )
  select m.fecha, m.cancha_id, m.inicio, (select modulo_min from cfg),
         (select b.tipo from bloques b where b.cancha_id = m.cancha_id and b.inicio < m.fin and b.fin > m.inicio
           order by b.inicio limit 1),
         (select r.origen from reservas r where r.cancha_id = m.cancha_id and r.inicio < m.fin and r.fin > m.inicio
           limit 1)
  from mods m
$$;


ALTER FUNCTION "public"."tenis_reporte_modulos"("p_desde" "date", "p_hasta" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reserva_coincide"("p_reserva_id" "uuid", "p_q" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select exists (
    select 1
    from tenis_reserva_jugadores j
    left join socios s on s.id = j.socio_id
    left join tenis_invitados i on i.id = j.invitado_id
    where j.reserva_id = p_reserva_id
      and (
        s.numero_socio = btrim(p_q)
        or (length(coalesce(tenis_norm_dni(p_q), '')) >= 5
            and tenis_norm_dni(coalesce(s.dni, i.dni)) = tenis_norm_dni(p_q))
        or not exists (
          select 1 from unnest(string_to_array(lower(unaccent(btrim(p_q))), ' ')) w
          where w <> ''
            and position(w in lower(unaccent(coalesce(tenis_nombre_persona(j.socio_id, j.invitado_id), '')))) = 0
        )
      )
  )
$$;


ALTER FUNCTION "public"."tenis_reserva_coincide"("p_reserva_id" "uuid", "p_q" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reserva_historial"("p_reserva_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_staff boolean := es_canchero();
  v_socio uuid := get_socio_id();
  v_r     tenis_reservas%rowtype;
begin
  if not v_staff and v_socio is null then
    perform tenis_error('no_autorizado');
  end if;
  select * into v_r from tenis_reservas where id = p_reserva_id;
  if not found then
    perform tenis_error('reserva_inexistente');
  end if;
  if not v_staff and v_r.titular_socio_id is distinct from v_socio then
    perform tenis_error('no_autorizado');
  end if;

  return jsonb_build_object(
    'reserva', jsonb_build_object(
      'reserva_id',        v_r.id,
      'tipo',              tenis_tipo_reserva(v_r.origen),
      'origen',            v_r.origen,
      'creada_at',         v_r.created_at,
      'creada_por_nombre', case when v_r.creado_por is not null then tenis_nombre_perfil(v_r.creado_por)
                                when v_r.origen = 'invitado'
                                  then tenis_nombre_persona(null, v_r.titular_invitado_id) end),
    'versiones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'version',          h.version,
               'accion',           h.accion,
               'snapshot',         h.snapshot,
               'hecho_por_nombre', tenis_nombre_perfil(h.hecho_por),
               'hecho_at',         h.hecho_at) order by h.version)
      from tenis_reservas_historial h where h.reserva_id = v_r.id), '[]'::jsonb));
end;
$$;


ALTER FUNCTION "public"."tenis_reserva_historial"("p_reserva_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reserva_item_staff"("p_reserva_id" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select tenis_reserva_resumen(r.id, true) || jsonb_build_object(
    'tipo',               tenis_tipo_reserva(r.origen),
    'titular', jsonb_build_object(
      'tipo',        case when r.titular_socio_id is not null then 'socio' else 'invitado' end,
      'socio_id',    r.titular_socio_id,
      'invitado_id', r.titular_invitado_id,
      'nombre',      tenis_nombre_persona(r.titular_socio_id, r.titular_invitado_id)),
    'created_at',         r.created_at,
    'creado_por_nombre',  tenis_nombre_perfil(r.creado_por),
    'cancelada_at',       r.cancelada_at,
    'cancelacion_motivo', r.cancelacion_motivo)
  from tenis_reservas r where r.id = p_reserva_id
$$;


ALTER FUNCTION "public"."tenis_reserva_item_staff"("p_reserva_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reserva_resumen"("p_reserva_id" "uuid", "p_detalle" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object(
    'reserva_id',           r.id,
    'cancha_id',            r.cancha_id,
    'cancha_nombre',        c.nombre,
    'inicio',               r.inicio,
    'fin',                  r.fin,
    'modalidad',            r.modalidad,
    'origen',               r.origen,
    'estado',               r.estado,
    'comentario',           r.comentario,
    'comprobante_estado',   r.comprobante_estado,
    'comprobante_vence_at', r.comprobante_vence_at,
    'jugadores', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'jugador_id',    j.id,
          'socio_id',      j.socio_id,
          'invitado_id',   j.invitado_id,
          'a_designar',    j.a_designar,
          'nombre',        tenis_nombre_persona(j.socio_id, j.invitado_id),
          'es_titular',    j.es_titular,
          'cargo',         j.cargo,
          'motivo',        j.motivo_cargo,
          'cobrado',       j.cobrado,
          'monto_cobrado', j.monto_cobrado,
          'diferencia',    case when j.cobrado then j.cargo - coalesce(j.monto_cobrado, j.cargo) else 0 end,
          'check_in_at',   j.check_in_at,
          'cargo_no_show',         j.cargo_no_show,
          'cargo_no_show_cobrado', j.cargo_no_show_cobrado,
          'pendiente',     case when j.cobrado then j.cargo - coalesce(j.monto_cobrado, j.cargo) else j.cargo end
                           + case when j.cargo_no_show_cobrado then 0 else j.cargo_no_show end
        ) || case when p_detalle then jsonb_build_object(
          'numero_socio', (select s.numero_socio from socios s where s.id = j.socio_id),
          'dni',          (select i.dni from tenis_invitados i where i.id = j.invitado_id)
        ) else '{}'::jsonb end
        order by j.es_titular desc, j.a_designar, tenis_nombre_persona(j.socio_id, j.invitado_id), j.id)
      from tenis_reserva_jugadores j where j.reserva_id = r.id
    ), '[]'::jsonb),
    'total', (select coalesce(sum(j.cargo + j.cargo_no_show), 0) from tenis_reserva_jugadores j
               where j.reserva_id = r.id),
    'total_cobrado', (select coalesce(sum(case when j.cobrado then coalesce(j.monto_cobrado, j.cargo) else 0 end
                                          + case when j.cargo_no_show_cobrado then j.cargo_no_show else 0 end), 0)
                       from tenis_reserva_jugadores j where j.reserva_id = r.id),
    'total_pendiente', (select coalesce(sum(case when j.cobrado then j.cargo - coalesce(j.monto_cobrado, j.cargo)
                                                 else j.cargo end
                                            + case when j.cargo_no_show_cobrado then 0 else j.cargo_no_show end), 0)
                         from tenis_reserva_jugadores j where j.reserva_id = r.id)
  )
  from tenis_reservas r
  join tenis_canchas c on c.id = r.cancha_id
  where r.id = p_reserva_id
$$;


ALTER FUNCTION "public"."tenis_reserva_resumen"("p_reserva_id" "uuid", "p_detalle" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reservable"("p_fecha" "date") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select p_fecha between tenis_hoy() and tenis_hoy() + c.anticipacion_dias from tenis_config c where c.id
$$;


ALTER FUNCTION "public"."tenis_reservable"("p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_socio uuid := get_socio_id();
begin
  if v_socio is null then
    perform tenis_error('sin_socio');
  end if;
  if not tenis_es_socio_activo(v_socio) then
    perform tenis_error('no_es_socio');
  end if;
  return tenis_crear_reserva(p_cancha_id, p_inicio, p_modalidad, v_socio, null, p_jugadores,
                             'socio', 'confirmada', true, auth.uid(), null, null, p_comentario, true);
end;
$$;


ALTER FUNCTION "public"."tenis_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reservar_staff"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_titular" "jsonb", "p_origen" "text" DEFAULT 'telefonica'::"text", "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_t record;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if coalesce(p_origen, 'telefonica') <> 'telefonica' then
    perform tenis_error('origen_invalido');
  end if;
  if p_titular is null or jsonb_typeof(p_titular) <> 'object' or p_titular ? 'a_designar' then
    perform tenis_error('parametros');
  end if;
  select * into v_t from tenis_resolver_persona(p_titular, true);
  return tenis_crear_reserva(p_cancha_id, p_inicio, p_modalidad, v_t.socio_id, v_t.invitado_id,
                             p_jugadores, 'telefonica', 'confirmada', false, auth.uid(), null, null,
                             p_comentario, true);
end;
$$;


ALTER FUNCTION "public"."tenis_reservar_staff"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_titular" "jsonb", "p_origen" "text", "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_reservas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text" DEFAULT NULL::"text", "p_cancha_id" "uuid" DEFAULT NULL::"uuid", "p_origen" "text" DEFAULT NULL::"text", "p_estado" "text" DEFAULT NULL::"text", "p_limit" integer DEFAULT 50, "p_offset" integer DEFAULT 0) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare
  v_q     text := nullif(btrim(coalesce(p_q, '')), '');
  v_total int;
  v_items jsonb;
begin
  if not es_canchero() then
    perform tenis_error('no_autorizado');
  end if;
  if (p_origen is not null and p_origen not in ('socio', 'invitado', 'telefonica', 'extension'))
     or (p_estado is not null and p_estado not in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada',
                                                   'jugada', 'no_show', 'cancelada', 'vencida')) then
    perform tenis_error('parametros');
  end if;

  with base as (
    select r.id, r.inicio
    from tenis_reservas r
    where (p_estado is null and r.estado <> 'vencida' or r.estado = p_estado)
      and (p_desde is null or r.inicio >= tenis_ts(p_desde, '00:00'))
      and (p_hasta is null or r.inicio <  tenis_ts(p_hasta + 1, '00:00'))
      and (p_cancha_id is null or r.cancha_id = p_cancha_id)
      and (p_origen is null or r.origen = p_origen)
      and (v_q is null or tenis_reserva_coincide(r.id, v_q))
  )
  select (select count(*) from base),
         coalesce((
           select jsonb_agg(tenis_reserva_item_staff(p.id) order by p.inicio, p.id)
           from (select * from base order by inicio, id
                 limit least(greatest(coalesce(p_limit, 50), 1), 500)
                 offset greatest(coalesce(p_offset, 0), 0)) p), '[]'::jsonb)
    into v_total, v_items;

  return jsonb_build_object('total', v_total, 'items', v_items);
end;
$$;


ALTER FUNCTION "public"."tenis_reservas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_cancha_id" "uuid", "p_origen" "text", "p_estado" "text", "p_limit" integer, "p_offset" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_resolver_jugador"("p" "jsonb", "p_reserva_id" "uuid" DEFAULT NULL::"uuid", "p_flexible" boolean DEFAULT false) RETURNS TABLE("socio_id" "uuid", "invitado_id" "uuid")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
#variable_conflict use_column
declare
  v_iid uuid;
  v_nom text;
  v_ape text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    perform tenis_error('parametros');
  end if;

  if nullif(p->>'invitado_id', '') is not null then
    if p_reserva_id is null then
      perform tenis_error('parametros');
    end if;
    begin
      v_iid := (p->>'invitado_id')::uuid;
    exception when invalid_text_representation then
      perform tenis_error('parametros');
    end;
    if not exists (select 1 from tenis_reserva_jugadores j
                    where j.reserva_id = p_reserva_id and j.invitado_id = v_iid) then
      perform tenis_error('parametros');
    end if;
    return query select null::uuid, v_iid;
    return;
  end if;

  if p ? 'a_designar' then
    if not p_flexible or jsonb_typeof(p->'a_designar') <> 'boolean' or not (p->>'a_designar')::boolean then
      perform tenis_error('parametros');
    end if;
    return query select null::uuid, null::uuid;
    return;
  end if;

  if p_flexible and jsonb_typeof(p->'invitado') = 'object' and tenis_norm_dni(p->'invitado'->>'dni') is null then
    v_nom := nullif(btrim(p->'invitado'->>'nombre'), '');
    v_ape := nullif(btrim(p->'invitado'->>'apellido'), '');
    if v_nom is null or v_ape is null then
      perform tenis_error('invitado_incompleto');
    end if;
    insert into tenis_invitados (dni, nombre, apellido) values (null, v_nom, v_ape) returning id into v_iid;
    return query select null::uuid, v_iid;
    return;
  end if;

  return query select r.socio_id, r.invitado_id from tenis_resolver_persona(p, false) r;
end;
$$;


ALTER FUNCTION "public"."tenis_resolver_jugador"("p" "jsonb", "p_reserva_id" "uuid", "p_flexible" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_resolver_persona"("p" "jsonb", "p_es_titular" boolean DEFAULT false) RETURNS TABLE("socio_id" "uuid", "invitado_id" "uuid")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
#variable_conflict use_column
declare
  v_inv  jsonb;
  v_dni  text;
  v_sid  uuid;
  v_iid  uuid;
  v_nom  text;
  v_ape  text;
  v_mail text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    perform tenis_error('parametros');
  end if;

  if nullif(p->>'socio_id', '') is not null then
    begin
      v_sid := (p->>'socio_id')::uuid;
    exception when invalid_text_representation then
      perform tenis_error('parametros');
    end;
    if not exists (select 1 from socios s where s.id = v_sid) then
      perform tenis_error('socio_no_encontrado');
    end if;
    if not tenis_es_socio_activo(v_sid) then
      perform tenis_error('no_es_socio', tenis_nombre_socio(v_sid));
    end if;
    return query select v_sid, null::uuid;
    return;
  end if;

  if jsonb_typeof(p->'invitado') = 'object' then
    v_inv := p->'invitado';
    v_dni := tenis_norm_dni(v_inv->>'dni');
    if v_dni is null or v_dni !~ '^[0-9A-Z]{5,12}$' then
      perform tenis_error('dni_invalido', v_inv->>'dni');
    end if;

    v_sid := tenis_socio_activo_por_dni(v_dni);
    if v_sid is not null then
      return query select v_sid, null::uuid;
      return;
    end if;

    v_nom  := nullif(btrim(v_inv->>'nombre'), '');
    v_ape  := nullif(btrim(v_inv->>'apellido'), '');
    v_mail := nullif(lower(btrim(v_inv->>'email')), '');

    insert into tenis_invitados as t (dni, nombre, apellido, email)
    values (v_dni, v_nom, v_ape, v_mail)
    on conflict (dni) do update set
      nombre   = case when p_es_titular then coalesce(excluded.nombre, t.nombre)
                      else coalesce(t.nombre, excluded.nombre) end,
      apellido = case when p_es_titular then coalesce(excluded.apellido, t.apellido)
                      else coalesce(t.apellido, excluded.apellido) end,
      email    = case when p_es_titular then coalesce(excluded.email, t.email)
                      else coalesce(t.email, excluded.email) end
    returning t.id, t.nombre, t.apellido into v_iid, v_nom, v_ape;

    if v_nom is null or v_ape is null then
      perform tenis_error('invitado_incompleto', v_dni);
    end if;
    return query select null::uuid, v_iid;
    return;
  end if;

  if nullif(p->>'dni', '') is not null then
    v_dni := tenis_norm_dni(p->>'dni');
    v_sid := tenis_socio_activo_por_dni(v_dni);
    if v_sid is not null then
      return query select v_sid, null::uuid;
      return;
    end if;
    select i.id into v_iid from tenis_invitados i where i.dni = v_dni;
    if v_iid is not null then
      return query select null::uuid, v_iid;
      return;
    end if;
    -- DETAIL = DNI normalizado: tenis-invitados lo usa para pedir nombre y apellido.
    perform tenis_error('socio_no_encontrado', v_dni);
  end if;

  perform tenis_error('parametros');
end;
$_$;


ALTER FUNCTION "public"."tenis_resolver_persona"("p" "jsonb", "p_es_titular" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_socio_activo_por_dni"("p_dni" "text") RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select s.id from socios s
  where tenis_norm_dni(s.dni) = tenis_norm_dni(p_dni)
    and tenis_es_socio_activo(s.id)
  limit 1
$$;


ALTER FUNCTION "public"."tenis_socio_activo_por_dni"("p_dni" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_suspender"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_dias" integer, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_hoy date := tenis_hoy();
  v_id  uuid;
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  if (p_socio_id is null) = (p_invitado_id is null) then
    perform tenis_error('persona_requerida');
  end if;
  if p_dias is null or p_dias not between 1 and 365 then
    perform tenis_error('dias_invalidos');
  end if;
  if (p_socio_id is not null and not exists (select 1 from socios s where s.id = p_socio_id))
     or (p_invitado_id is not null and not exists (select 1 from tenis_invitados i where i.id = p_invitado_id)) then
    perform tenis_error('persona_requerida');
  end if;

  insert into tenis_suspensiones (socio_id, invitado_id, desde, hasta, motivo, creado_por)
  values (p_socio_id, p_invitado_id, v_hoy, v_hoy + p_dias - 1, nullif(btrim(p_motivo), ''), auth.uid())
  returning id into v_id;

  return jsonb_build_object('suspension_id', v_id, 'desde', v_hoy, 'hasta', v_hoy + p_dias - 1);
end;
$$;


ALTER FUNCTION "public"."tenis_suspender"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_dias" integer, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_suspendido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (
    select 1 from tenis_suspensiones x
    where x.levantada_at is null
      and p_fecha between x.desde and x.hasta
      and ((p_socio_id is not null and x.socio_id = p_socio_id)
        or (p_invitado_id is not null and x.invitado_id = p_invitado_id))
  )
$$;


ALTER FUNCTION "public"."tenis_suspendido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_suspension_levantar"("p_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_at timestamptz := tenis_ahora();
begin
  if not es_gestor_tenis() then
    perform tenis_error('no_autorizado');
  end if;
  update tenis_suspensiones
     set levantada_at = v_at, levantada_por = auth.uid()
   where id = p_id and levantada_at is null;
  if not found then
    perform tenis_error('suspension_inexistente');
  end if;
  return jsonb_build_object('suspension_id', p_id, 'levantada_at', v_at);
end;
$$;


ALTER FUNCTION "public"."tenis_suspension_levantar"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_tipo_reserva"("p_origen" "text") RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select case p_origen when 'socio' then 'reserva_web' when 'telefonica' then 'reserva_telefonica'
                       when 'invitado' then 'reserva_invitado' else 'extension' end
$$;


ALTER FUNCTION "public"."tenis_tipo_reserva"("p_origen" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_ts"("p_fecha" "date", "p_hora" time without time zone) RETURNS timestamp with time zone
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$
  select (p_fecha + p_hora) at time zone 'America/Argentina/Buenos_Aires'
$$;


ALTER FUNCTION "public"."tenis_ts"("p_fecha" "date", "p_hora" time without time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_validar_hueco"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) RETURNS "void"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg   tenis_config%rowtype;
  v_h     record;
  v_fecha date := tenis_local(p_inicio)::date;
  v_prev  timestamptz;
  v_next  timestamptz;
  v_antes numeric;
  v_desp  numeric;
begin
  select * into v_cfg from tenis_config where id;
  if v_fecha = tenis_hoy() then
    return;
  end if;
  select * into v_h from tenis_horario_dia(v_fecha);

  select greatest(
           tenis_ts(v_fecha, v_h.hora_desde),
           (select max(r.fin) from tenis_reservas r
             where r.cancha_id = p_cancha_id
               and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
               and r.fin <= p_inicio and r.fin > tenis_ts(v_fecha, '00:00')),
           (select max(b.fin) from tenis_bloques_dia(v_fecha) b
             where b.cancha_id = p_cancha_id and b.fin <= p_inicio))
    into v_prev;
  select least(
           tenis_ts(v_fecha, v_h.hora_hasta),
           (select min(r.inicio) from tenis_reservas r
             where r.cancha_id = p_cancha_id
               and r.estado in ('pendiente_confirmacion', 'pendiente_comprobante', 'confirmada', 'jugada')
               and r.inicio >= p_fin and r.inicio < tenis_ts(v_fecha + 1, '00:00')),
           (select min(b.inicio) from tenis_bloques_dia(v_fecha) b
             where b.cancha_id = p_cancha_id and b.inicio >= p_fin))
    into v_next;

  v_antes := extract(epoch from (p_inicio - v_prev)) / 60;
  v_desp  := extract(epoch from (v_next - p_fin)) / 60;
  if (v_antes > 0 and v_antes < v_cfg.singles_min) or (v_desp > 0 and v_desp < v_cfg.singles_min) then
    perform tenis_error('hueco_invalido');
  end if;
end;
$$;


ALTER FUNCTION "public"."tenis_validar_hueco"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_validar_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date", "p_es_titular" boolean) RETURNS "void"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_nombre text := tenis_nombre_persona(p_socio_id, p_invitado_id);
begin
  if tenis_suspendido(p_socio_id, p_invitado_id, tenis_hoy())
     or tenis_suspendido(p_socio_id, p_invitado_id, p_fecha) then
    perform tenis_error(case when p_es_titular then 'titular_suspendido' else 'jugador_no_habilitado' end, v_nombre);
  end if;

  if p_socio_id is not null
     and (select c.bloquear_morosos from tenis_config c where c.id)
     and (select s.semaforo from socios s where s.id = p_socio_id) = 'rojo' then
    perform tenis_error(case when p_es_titular then 'titular_moroso' else 'jugador_no_habilitado' end, v_nombre);
  end if;
end;
$$;


ALTER FUNCTION "public"."tenis_validar_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date", "p_es_titular" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tenis_validar_turno"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) RETURNS "void"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_cfg    tenis_config%rowtype;
  v_h      record;
  v_ini    timestamp := tenis_local(p_inicio);
  v_fin    timestamp := tenis_local(p_fin);
  v_fecha  date      := tenis_local(p_inicio)::date;
  v_activa boolean;
begin
  select * into v_cfg from tenis_config where id;
  select * into v_h from tenis_horario_dia(v_fecha);

  select c.activa into v_activa from tenis_canchas c where c.id = p_cancha_id;
  if not found then
    perform tenis_error('cancha_inexistente');
  end if;
  if not v_activa then
    perform tenis_error('cancha_inactiva');
  end if;

  if p_fin <= p_inicio
     or not tenis_en_grilla(v_ini, v_cfg.modulo_min)
     or not tenis_en_grilla(v_fin, v_cfg.modulo_min) then
    perform tenis_error('horario_invalido');
  end if;
  if not v_h.activo or v_ini < v_fecha + v_h.hora_desde or v_fin > v_fecha + v_h.hora_hasta then
    perform tenis_error('fuera_de_horario');
  end if;

  if exists (
    select 1 from tenis_bloques_dia(v_fecha) b
    where b.cancha_id = p_cancha_id and b.inicio < p_fin and b.fin > p_inicio
  ) then
    perform tenis_error('bloqueado');
  end if;
end;
$$;


ALTER FUNCTION "public"."tenis_validar_turno"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tiene_acceso_deporte"("p_deporte" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  SELECT get_deporte_subcomision() IS NULL OR get_deporte_subcomision() = p_deporte
$$;


ALTER FUNCTION "public"."tiene_acceso_deporte"("p_deporte" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tiene_acceso_division"("p_division_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  select coalesce(p_division_id = any(divisiones), false)
  from profiles
  where id = auth.uid()
$$;


ALTER FUNCTION "public"."tiene_acceso_division"("p_division_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tiene_rol_beneficios"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM profiles
    WHERE id = auth.uid()
      AND activo
      AND 'beneficios' = ANY (roles)
  );
$$;


ALTER FUNCTION "public"."tiene_rol_beneficios"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."trg_socio_servicios_asignar_division"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_deporte text;
begin
  if not _division_automatica_activa() then
    return null;
  end if;
  begin
    v_deporte := _deporte_de_servicio(new.servicio_id);
    if v_deporte is not null then
      perform asignar_division_por_servicio(new.socio_id, v_deporte, true);
    end if;
  exception when others then
    -- Fail-open: el alta del servicio nunca falla por la asignación.
    raise warning 'asignar_division_por_servicio falló (socio %, servicio %): %',
      new.socio_id, new.servicio_id, sqlerrm;
  end;
  return null;
end;
$$;


ALTER FUNCTION "public"."trg_socio_servicios_asignar_division"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."trg_socios_asignar_division"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_deporte text;
begin
  if not _division_automatica_activa() then
    return null;
  end if;
  for v_deporte in
    select distinct _deporte_de_servicio(ss.servicio_id)
    from socio_servicios ss
    where ss.socio_id = new.id
  loop
    continue when v_deporte is null;
    begin
      perform asignar_division_por_servicio(new.id, v_deporte, true);
    exception when others then
      raise warning 'asignar_division_por_servicio falló (socio %, deporte %): %',
        new.id, v_deporte, sqlerrm;
    end;
  end loop;
  return null;
end;
$$;


ALTER FUNCTION "public"."trg_socios_asignar_division"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tutor_menores_ids"() RETURNS SETOF "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT socio_id FROM tutores_menores
  WHERE tutor_profile_id = auth.uid()
$$;


ALTER FUNCTION "public"."tutor_menores_ids"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tutor_verificacion_consumir_intento"("p_id" "uuid", "p_max" integer) RETURNS integer
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  UPDATE tutor_verificaciones
  SET intentos = intentos + 1
  WHERE id = p_id AND usado_at IS NULL AND intentos < p_max
  RETURNING intentos
$$;


ALTER FUNCTION "public"."tutor_verificacion_consumir_intento"("p_id" "uuid", "p_max" integer) OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."accesos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid",
    "punto" "text" DEFAULT 'gimnasio'::"text" NOT NULL,
    "semaforo" "text",
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    "sin_servicio" boolean DEFAULT false NOT NULL,
    "es_invitado" boolean DEFAULT false NOT NULL,
    "invitado_dni" "text",
    "invitado_nombre" "text",
    "sin_reserva" boolean DEFAULT false NOT NULL,
    "denegado" boolean DEFAULT false NOT NULL,
    "motivo_rechazo" "text",
    "sin_conexion" boolean DEFAULT false NOT NULL,
    "id_cola" "text",
    CONSTRAINT "accesos_socio_o_invitado_check" CHECK ((("socio_id" IS NOT NULL) OR ("invitado_dni" IS NOT NULL)))
);


ALTER TABLE "public"."accesos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."asistencias" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_id" "uuid" NOT NULL,
    "jugador_id" "uuid" NOT NULL,
    "division_id" "uuid" NOT NULL,
    "estado" "text" NOT NULL,
    "registrado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "asistencias_estado_check" CHECK (("estado" = ANY (ARRAY['presente'::"text", 'ausente'::"text", 'justificado'::"text"])))
);


ALTER TABLE "public"."asistencias" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."beneficios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "rubro" "text" NOT NULL,
    "descuento" "text" NOT NULL,
    "descripcion" "text",
    "condiciones" "text",
    "direccion" "text",
    "zona" "text",
    "telefono_whatsapp" "text",
    "instagram" "text",
    "sitio_web" "text",
    "logo_url" "text",
    "imagen_url" "text",
    "destacado" boolean DEFAULT false NOT NULL,
    "orden" integer DEFAULT 0 NOT NULL,
    "activo" boolean DEFAULT true NOT NULL,
    "vigente_desde" "date",
    "vigente_hasta" "date",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "beneficios_descuento_check" CHECK (("btrim"("descuento") <> ''::"text")),
    CONSTRAINT "beneficios_nombre_check" CHECK (("btrim"("nombre") <> ''::"text")),
    CONSTRAINT "beneficios_rubro_check" CHECK (("rubro" = ANY (ARRAY['gastronomia'::"text", 'deportes'::"text", 'salud'::"text", 'belleza'::"text", 'indumentaria'::"text", 'educacion'::"text", 'servicios'::"text", 'otros'::"text"]))),
    CONSTRAINT "beneficios_vigencia_check" CHECK ((("vigente_desde" IS NULL) OR ("vigente_hasta" IS NULL) OR ("vigente_desde" <= "vigente_hasta")))
);


ALTER TABLE "public"."beneficios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."categorias_socio" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "descripcion" "text",
    "monto_mensual" numeric(10,2) NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "categorias_socio_monto_mensual_check" CHECK (("monto_mensual" >= (0)::numeric))
);


ALTER TABLE "public"."categorias_socio" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."categorias_socio_historial" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "categoria_id" "uuid" NOT NULL,
    "monto_mensual" numeric(10,2) NOT NULL,
    "vigente_desde" timestamp with time zone NOT NULL,
    "vigente_hasta" timestamp with time zone DEFAULT "now"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."categorias_socio_historial" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cobranzas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_financiero_id" "uuid" NOT NULL,
    "jugador_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "monto" numeric(10,2),
    "forma_de_pago" "text",
    "fecha_pago" "date",
    "registrado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cobranzas_estado_check" CHECK (("estado" = ANY (ARRAY['pagado'::"text", 'pendiente'::"text"]))),
    CONSTRAINT "cobranzas_forma_de_pago_check" CHECK (("forma_de_pago" = ANY (ARRAY['efectivo'::"text", 'transferencia'::"text", 'otro'::"text"])))
);


ALTER TABLE "public"."cobranzas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."comprobantes_deuda" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "importacion_id" "uuid" NOT NULL,
    "socio_id" "uuid",
    "cod_cliente" "text" NOT NULL,
    "nombre_origen" "text",
    "tipo" "text",
    "prefijo" "text",
    "numero" "text",
    "fecha" "date",
    "vencimiento" "date",
    "descripcion" "text",
    "periodo" "text",
    "concepto" "text",
    "mora_dias" integer,
    "vencido" numeric(14,2) DEFAULT 0 NOT NULL,
    "a_vencer" numeric(14,2) DEFAULT 0 NOT NULL,
    "es_saldo_anterior" boolean DEFAULT false NOT NULL,
    CONSTRAINT "comprobantes_deuda_concepto_check" CHECK (("concepto" = ANY (ARRAY['cuota'::"text", 'reg_cesantes'::"text", 'otro'::"text"]))),
    CONSTRAINT "comprobantes_deuda_periodo_check" CHECK (("periodo" ~ '^\d{4}-\d{2}$'::"text"))
);


ALTER TABLE "public"."comprobantes_deuda" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuotas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "periodo" "text" NOT NULL,
    "monto" numeric(10,2) NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "comprobante_path" "text",
    CONSTRAINT "cuotas_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'en_revision'::"text", 'pagado'::"text"]))),
    CONSTRAINT "cuotas_monto_check" CHECK (("monto" >= (0)::numeric)),
    CONSTRAINT "cuotas_periodo_check" CHECK (("periodo" ~ '^\d{4}-\d{2}$'::"text"))
);


ALTER TABLE "public"."cuotas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."division_automatica_config" (
    "id" boolean DEFAULT true NOT NULL,
    "activa" boolean DEFAULT false NOT NULL,
    CONSTRAINT "division_automatica_config_id_check" CHECK ("id")
);


ALTER TABLE "public"."division_automatica_config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."divisiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "categoria" "text" NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "deporte" "text" DEFAULT 'rugby'::"text" NOT NULL,
    "edad_min" integer,
    "edad_max" integer,
    "linea" "text",
    "rama" "text",
    "siguiente_division_id" "uuid",
    "recibe_adultos" boolean DEFAULT false NOT NULL,
    CONSTRAINT "divisiones_categoria_check" CHECK (("categoria" = ANY (ARRAY['infantil'::"text", 'juvenil'::"text", 'superior'::"text", 'femenino'::"text", 'mixed'::"text"]))),
    CONSTRAINT "divisiones_deporte_check" CHECK (("deporte" = ANY (ARRAY['rugby'::"text", 'hockey'::"text", 'tenis'::"text"]))),
    CONSTRAINT "divisiones_linea_check" CHECK ((("linea" IS NULL) OR ("linea" = ANY (ARRAY['A'::"text", 'B'::"text"])))),
    CONSTRAINT "divisiones_rama_check" CHECK ((("rama" IS NULL) OR ("rama" = ANY (ARRAY['damas'::"text", 'caballeros'::"text", 'mixto'::"text"])))),
    CONSTRAINT "divisiones_rango_edad_check" CHECK (((("edad_min" IS NULL) AND ("edad_max" IS NULL)) OR (("edad_min" IS NOT NULL) AND ("edad_max" IS NOT NULL) AND ("edad_min" >= 0) AND ("edad_min" <= "edad_max")))),
    CONSTRAINT "divisiones_siguiente_distinta_check" CHECK ((("siguiente_division_id" IS NULL) OR ("siguiente_division_id" <> "id")))
);


ALTER TABLE "public"."divisiones" OWNER TO "postgres";


COMMENT ON COLUMN "public"."divisiones"."edad_min" IS 'Edad mínima en la temporada (año temporada - año nacimiento). Null = sin cálculo automático.';



COMMENT ON COLUMN "public"."divisiones"."edad_max" IS 'Edad máxima en la temporada (año temporada - año nacimiento). Null = sin cálculo automático.';



COMMENT ON COLUMN "public"."divisiones"."linea" IS 'Línea de la camada: A (oficial) o B (incompleta). Null = única.';



COMMENT ON COLUMN "public"."divisiones"."rama" IS 'damas | caballeros | mixto. Null = no aplica.';



COMMENT ON COLUMN "public"."divisiones"."siguiente_division_id" IS 'División siguiente: destino del pase de temporada para quienes superan edad_max cuando ninguna división con rango contiene su nueva edad. Null = sin destino por defecto.';



COMMENT ON COLUMN "public"."divisiones"."recibe_adultos" IS 'División donde caen automáticamente quienes superan la edad máxima de todas las divisiones con rango de su deporte + rama (p. ej. rugby caballeros -> Mayores, hockey damas -> Intermedia y Primera Damas). Debe haber una sola activa por deporte + rama.';



CREATE TABLE IF NOT EXISTS "public"."documentos_fichaje" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "fichaje_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "storage_path" "text" NOT NULL,
    "nombre_archivo" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "documentos_fichaje_tipo_check" CHECK (("tipo" = ANY (ARRAY['dni'::"text", 'ficha_medica'::"text", 'otro'::"text"])))
);


ALTER TABLE "public"."documentos_fichaje" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."egresos_evento" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_financiero_id" "uuid" NOT NULL,
    "concepto" "text" NOT NULL,
    "monto" numeric(10,2) NOT NULL,
    "fecha" "date" DEFAULT CURRENT_DATE NOT NULL,
    "registrado_por" "uuid" DEFAULT "auth"."uid"(),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "egresos_evento_concepto_check" CHECK (("btrim"("concepto") <> ''::"text")),
    CONSTRAINT "egresos_evento_monto_check" CHECK (("monto" > (0)::numeric))
);


ALTER TABLE "public"."egresos_evento" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."equipos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "division_id" "uuid" NOT NULL,
    "nombre" "text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."equipos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."eventos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tipo" "text" NOT NULL,
    "division_id" "uuid" NOT NULL,
    "fecha" "date" NOT NULL,
    "hora" time without time zone,
    "lugar" "text",
    "rival" "text",
    "creado_por" "uuid" NOT NULL,
    "cancelado" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "modalidad" "text",
    "titulo" "text",
    "recordatorio_enviado_at" timestamp with time zone,
    CONSTRAINT "eventos_modalidad_check" CHECK (("modalidad" = ANY (ARRAY['singles'::"text", 'dobles'::"text"]))),
    CONSTRAINT "eventos_tipo_check" CHECK (("tipo" = ANY (ARRAY['entrenamiento'::"text", 'partido'::"text", 'actividad'::"text"]))),
    CONSTRAINT "eventos_titulo_actividad_check" CHECK ((("tipo" <> 'actividad'::"text") OR (("titulo" IS NOT NULL) AND ("btrim"("titulo") <> ''::"text"))))
);


ALTER TABLE "public"."eventos" OWNER TO "postgres";


COMMENT ON COLUMN "public"."eventos"."recordatorio_enviado_at" IS 'Cuándo se reclamó el push de recordatorio (reclamar_recordatorios_eventos). Vuelve a NULL si cambian fecha u hora.';



CREATE TABLE IF NOT EXISTS "public"."eventos_financieros" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tipo" "text" NOT NULL,
    "nombre" "text" NOT NULL,
    "descripcion" "text",
    "fecha" "date",
    "division_id" "uuid",
    "evento_id" "uuid",
    "creado_por" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'activo'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "eventos_financieros_estado_check" CHECK (("estado" = ANY (ARRAY['activo'::"text", 'cerrado'::"text"]))),
    CONSTRAINT "eventos_financieros_tipo_check" CHECK (("tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text", 'recaudacion'::"text"])))
);


ALTER TABLE "public"."eventos_financieros" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."eventos_financieros_divisiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_financiero_id" "uuid" NOT NULL,
    "division_id" "uuid" NOT NULL
);


ALTER TABLE "public"."eventos_financieros_divisiones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."fechas_debito_automatico" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "fecha" "date" NOT NULL,
    "aviso_enviado" boolean DEFAULT false NOT NULL,
    "aviso_enviado_at" timestamp with time zone,
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."fechas_debito_automatico" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."fichajes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "jugador_id" "uuid" NOT NULL,
    "fecha_fichaje" "date" DEFAULT CURRENT_DATE NOT NULL,
    "registrado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."fichajes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."gimnasio_config" (
    "id" smallint DEFAULT 1 NOT NULL,
    "modo_cupos" "text" DEFAULT 'informativo'::"text" NOT NULL,
    "ventana_reserva" "text" DEFAULT 'mes'::"text" NOT NULL,
    "anticipacion_dias" integer DEFAULT 7 NOT NULL,
    "pct_cupo_fijos" integer DEFAULT 70 NOT NULL,
    "faltas_aviso" integer DEFAULT 2 NOT NULL,
    "faltas_baja" integer DEFAULT 3 NOT NULL,
    "semanas_fijos" integer DEFAULT 4 NOT NULL,
    "tolerancia_min" integer DEFAULT 15 NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "faltas_activas" boolean DEFAULT false NOT NULL,
    "faltas_activas_desde" timestamp without time zone,
    CONSTRAINT "gimnasio_config_anticipacion_dias_check" CHECK (("anticipacion_dias" >= 0)),
    CONSTRAINT "gimnasio_config_faltas_aviso_check" CHECK (("faltas_aviso" >= 1)),
    CONSTRAINT "gimnasio_config_faltas_check" CHECK (("faltas_baja" > "faltas_aviso")),
    CONSTRAINT "gimnasio_config_id_check" CHECK (("id" = 1)),
    CONSTRAINT "gimnasio_config_modo_cupos_check" CHECK (("modo_cupos" = ANY (ARRAY['informativo'::"text", 'bloqueante'::"text"]))),
    CONSTRAINT "gimnasio_config_pct_cupo_fijos_check" CHECK ((("pct_cupo_fijos" >= 0) AND ("pct_cupo_fijos" <= 100))),
    CONSTRAINT "gimnasio_config_semanas_fijos_check" CHECK (("semanas_fijos" >= 1)),
    CONSTRAINT "gimnasio_config_tolerancia_min_check" CHECK (("tolerancia_min" >= 0)),
    CONSTRAINT "gimnasio_config_ventana_reserva_check" CHECK (("ventana_reserva" = ANY (ARRAY['mes'::"text", 'dias'::"text"])))
);


ALTER TABLE "public"."gimnasio_config" OWNER TO "postgres";


COMMENT ON COLUMN "public"."gimnasio_config"."faltas_activas" IS 'Interruptor del proceso automático de faltas (avisos y baja del horario). Encenderlo recién cuando todos escaneen al entrar al gimnasio: la asistencia se deduce de los ingresos en accesos.';



COMMENT ON COLUMN "public"."gimnasio_config"."faltas_activas_desde" IS 'Momento (hora local del club) en que faltas_activas pasó de false a true la última vez. Sólo se evalúan reservas cuya franja terminó en ese momento o después: lo anterior nunca se evalúa ni cuenta para rachas. Apagar el interruptor no lo borra; volver a encenderlo lo mueve al nuevo momento.';



CREATE TABLE IF NOT EXISTS "public"."gimnasio_faltas_eventos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "franja_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "fecha_ref" "date" NOT NULL,
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "gimnasio_faltas_eventos_tipo_check" CHECK (("tipo" = ANY (ARRAY['aviso'::"text", 'baja'::"text"])))
);


ALTER TABLE "public"."gimnasio_faltas_eventos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."gimnasio_franjas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "dia_semana" smallint NOT NULL,
    "hora_desde" time without time zone NOT NULL,
    "hora_hasta" time without time zone NOT NULL,
    "cupo" integer NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "profesor" "text",
    CONSTRAINT "gimnasio_franjas_cupo_check" CHECK (("cupo" > 0)),
    CONSTRAINT "gimnasio_franjas_dia_semana_check" CHECK ((("dia_semana" >= 1) AND ("dia_semana" <= 7))),
    CONSTRAINT "gimnasio_franjas_horas_check" CHECK (("hora_desde" < "hora_hasta")),
    CONSTRAINT "gimnasio_franjas_profesor_check" CHECK ((("profesor" IS NULL) OR (("char_length"("profesor") <= 80) AND ("length"("btrim"("profesor")) > 0))))
);


ALTER TABLE "public"."gimnasio_franjas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."gimnasio_franjas_excepciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "fecha" "date" NOT NULL,
    "franja_id" "uuid",
    "cerrado" boolean DEFAULT true NOT NULL,
    "cupo_override" integer,
    "motivo" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "gimnasio_excepciones_efecto_check" CHECK (("cerrado" OR ("cupo_override" IS NOT NULL))),
    CONSTRAINT "gimnasio_excepciones_motivo_check" CHECK (((NOT "cerrado") OR (("length"("btrim"(COALESCE("motivo", ''::"text"))) >= 3) AND ("length"("btrim"(COALESCE("motivo", ''::"text"))) <= 300)))),
    CONSTRAINT "gimnasio_excepciones_motivo_largo_check" CHECK ((("motivo" IS NULL) OR ("length"("motivo") <= 300))),
    CONSTRAINT "gimnasio_franjas_excepciones_cupo_override_check" CHECK (("cupo_override" > 0))
);


ALTER TABLE "public"."gimnasio_franjas_excepciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."gimnasio_reservas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "franja_id" "uuid" NOT NULL,
    "fecha" "date" NOT NULL,
    "estado" "text" DEFAULT 'reservada'::"text" NOT NULL,
    "origen" "text" DEFAULT 'socio'::"text" NOT NULL,
    "turno_fijo_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "gimnasio_reservas_estado_check" CHECK (("estado" = ANY (ARRAY['reservada'::"text", 'cancelada'::"text", 'asistio'::"text", 'falto'::"text"]))),
    CONSTRAINT "gimnasio_reservas_origen_check" CHECK (("origen" = ANY (ARRAY['socio'::"text", 'fijo'::"text"])))
);


ALTER TABLE "public"."gimnasio_reservas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."gimnasio_turnos_fijos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "franja_id" "uuid" NOT NULL,
    "activo" boolean DEFAULT true NOT NULL,
    "faltas_consecutivas" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "gimnasio_turnos_fijos_faltas_consecutivas_check" CHECK (("faltas_consecutivas" >= 0))
);


ALTER TABLE "public"."gimnasio_turnos_fijos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."grtp_etapas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "numero" integer NOT NULL,
    "titulo" "text" NOT NULL,
    "descripcion" "text" NOT NULL,
    "duracion_minima_horas_adultos" integer NOT NULL,
    "duracion_minima_horas_menores" integer NOT NULL,
    CONSTRAINT "grtp_etapas_numero_check" CHECK ((("numero" >= 1) AND ("numero" <= 6)))
);


ALTER TABLE "public"."grtp_etapas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."importaciones_deuda" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "fecha_corte" "date" NOT NULL,
    "periodo_desde" "date",
    "periodo_hasta" "date",
    "archivo_nombre" "text",
    "total_vencido" numeric(14,2),
    "total_a_vencer" numeric(14,2),
    "total_general" numeric(14,2),
    "comprobantes" integer,
    "personas" integer,
    "socios_matcheados" integer,
    "sin_match" integer,
    "reconcilia" boolean NOT NULL,
    "importado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."importaciones_deuda" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."importaciones_servicios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "archivo_nombre" "text",
    "agregados" integer DEFAULT 0 NOT NULL,
    "actualizados" integer DEFAULT 0 NOT NULL,
    "eliminados" integer DEFAULT 0 NOT NULL,
    "omitidos" integer DEFAULT 0 NOT NULL,
    "sin_cambio" integer DEFAULT 0 NOT NULL,
    "errores" integer DEFAULT 0 NOT NULL,
    "importado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."importaciones_servicios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."importaciones_socios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "archivo_nombre" "text",
    "altas" integer DEFAULT 0 NOT NULL,
    "bajas" integer DEFAULT 0 NOT NULL,
    "actualizados" integer DEFAULT 0 NOT NULL,
    "sin_cambio" integer DEFAULT 0 NOT NULL,
    "errores" integer DEFAULT 0 NOT NULL,
    "importado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."importaciones_socios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."items_pedido" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "pedido_id" "uuid" NOT NULL,
    "concepto" "text" NOT NULL,
    "cantidad" integer NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "items_pedido_cantidad_check" CHECK (("cantidad" > 0))
);


ALTER TABLE "public"."items_pedido" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."jugadores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre_completo" "text" NOT NULL,
    "dni" "text" NOT NULL,
    "fecha_nacimiento" "date" NOT NULL,
    "division_id" "uuid" NOT NULL,
    "activo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "posicion" "text",
    "socio_id" "uuid",
    "fichado_temporada_actual" boolean DEFAULT false NOT NULL
);


ALTER TABLE "public"."jugadores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."lesiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "jugador_id" "uuid" NOT NULL,
    "division_id" "uuid" NOT NULL,
    "fecha" "date" NOT NULL,
    "descripcion" "text" NOT NULL,
    "grado" integer NOT NULL,
    "registrado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "lesiones_grado_check" CHECK ((("grado" >= 1) AND ("grado" <= 5)))
);


ALTER TABLE "public"."lesiones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."mesa_jugadores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "mesa_id" "uuid" NOT NULL,
    "jugador_id" "uuid" NOT NULL,
    "rol_en_mesa" "text" NOT NULL,
    CONSTRAINT "mesa_jugadores_rol_en_mesa_check" CHECK (("rol_en_mesa" = ANY (ARRAY['capitan'::"text", 'titular'::"text", 'suplente'::"text", 'cuerpo_tecnico'::"text"])))
);


ALTER TABLE "public"."mesa_jugadores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."mesas_de_partido" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_id" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "equipo_id" "uuid"
);


ALTER TABLE "public"."mesas_de_partido" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."noticias" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "titulo" "text" NOT NULL,
    "cuerpo" "text" NOT NULL,
    "imagen_path" "text",
    "autor_id" "uuid" NOT NULL,
    "etiquetas" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "publicada" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "audiencia" "text" DEFAULT 'todos'::"text" NOT NULL,
    "division_id" "uuid",
    "generada_automaticamente" boolean DEFAULT false NOT NULL,
    "notificada_at" timestamp with time zone,
    "imagenes" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    CONSTRAINT "noticias_audiencia_check" CHECK (("audiencia" = ANY (ARRAY['todos'::"text", 'cuerpo_tecnico'::"text"]))),
    CONSTRAINT "noticias_imagenes_max" CHECK (("cardinality"("imagenes") <= 6))
);


ALTER TABLE "public"."noticias" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."notificaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tipo" "text" NOT NULL,
    "origen_usuario_id" "uuid",
    "titulo" "text" NOT NULL,
    "mensaje" "text" NOT NULL,
    "evento_referencia_id" "uuid",
    "evento_referencia_tipo" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "notificaciones_evento_referencia_tipo_check" CHECK (("evento_referencia_tipo" = ANY (ARRAY['lesion'::"text", 'fichaje'::"text", 'asistencia'::"text", 'pedido'::"text", 'evento_financiero'::"text", 'cuota_pago'::"text", 'socio_nuevo'::"text"]))),
    CONSTRAINT "notificaciones_tipo_check" CHECK (("tipo" = ANY (ARRAY['manual'::"text", 'sistema'::"text"])))
);


ALTER TABLE "public"."notificaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."notificaciones_destinatarios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "notificacion_id" "uuid" NOT NULL,
    "usuario_id" "uuid" NOT NULL,
    "leida" boolean DEFAULT false NOT NULL,
    "fecha_lectura" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."notificaciones_destinatarios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."pagos_socios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "cuota_id" "uuid" NOT NULL,
    "monto" numeric(10,2) NOT NULL,
    "forma_pago" "text" NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "mp_payment_id" "text",
    "registrado_por" "uuid",
    "comprobante_path" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pagos_socios_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'aprobado'::"text", 'rechazado'::"text"]))),
    CONSTRAINT "pagos_socios_forma_pago_check" CHECK (("forma_pago" = ANY (ARRAY['mercadopago'::"text", 'efectivo'::"text", 'transferencia'::"text", 'tarjeta'::"text"]))),
    CONSTRAINT "pagos_socios_monto_check" CHECK (("monto" >= (0)::numeric))
);


ALTER TABLE "public"."pagos_socios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."pedidos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_financiero_id" "uuid" NOT NULL,
    "manager_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "fecha_confirmacion" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pedidos_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'confirmado'::"text"])))
);


ALTER TABLE "public"."pedidos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "rol" "text" NOT NULL,
    "nombre" "text" NOT NULL,
    "divisiones" "uuid"[],
    "activo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "roles" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "mail_sintetico_omitido" boolean DEFAULT false NOT NULL,
    "dni" "text",
    "deporte" "text",
    CONSTRAINT "profiles_deporte_check" CHECK (("deporte" = ANY (ARRAY['rugby'::"text", 'hockey'::"text", 'tenis'::"text"]))),
    CONSTRAINT "profiles_rol_check" CHECK (("rol" = ANY (ARRAY['subcomision'::"text", 'coordinador'::"text", 'entrenador'::"text", 'manager'::"text", 'admin'::"text", 'secretaria'::"text", 'porteria'::"text", 'canchero'::"text", 'buffet'::"text", 'cliente_gimnasio'::"text", 'socio'::"text", 'tutor'::"text", 'colaborador'::"text", 'beneficios'::"text", 'pileta'::"text"]))),
    CONSTRAINT "profiles_roles_check" CHECK (("roles" <@ ARRAY['subcomision'::"text", 'coordinador'::"text", 'entrenador'::"text", 'manager'::"text", 'admin'::"text", 'secretaria'::"text", 'porteria'::"text", 'canchero'::"text", 'buffet'::"text", 'cliente_gimnasio'::"text", 'socio'::"text", 'tutor'::"text", 'colaborador'::"text", 'beneficios'::"text", 'pileta'::"text"]))
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."protocolo_alertas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "protocolo_id" "uuid" NOT NULL,
    "descripcion" "text" NOT NULL,
    "es_criterio1" boolean DEFAULT false NOT NULL
);


ALTER TABLE "public"."protocolo_alertas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."protocolo_pasos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "protocolo_id" "uuid" NOT NULL,
    "orden" integer NOT NULL,
    "titulo" "text" NOT NULL,
    "descripcion" "text" NOT NULL,
    "es_critico" boolean DEFAULT false NOT NULL
);


ALTER TABLE "public"."protocolo_pasos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."protocolos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "titulo" "text" NOT NULL,
    "grado_asociado" integer,
    "storage_path" "text" NOT NULL,
    "nombre_archivo" "text",
    "subido_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "protocolos_grado_asociado_check" CHECK ((("grado_asociado" >= 1) AND ("grado_asociado" <= 5)))
);


ALTER TABLE "public"."protocolos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."protocolos_lesion" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tipo" "text" NOT NULL,
    "grado" integer NOT NULL,
    "titulo" "text" NOT NULL,
    "descripcion" "text" NOT NULL,
    "retiro_inmediato" boolean DEFAULT false NOT NULL,
    "notas_uar" "text",
    "disponible_offline" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "protocolos_lesion_grado_check" CHECK ((("grado" >= 1) AND ("grado" <= 5))),
    CONSTRAINT "protocolos_lesion_tipo_check" CHECK (("tipo" = ANY (ARRAY['tejidos_blandos'::"text", 'conmocion'::"text", 'columna'::"text", 'sangrado'::"text"])))
);


ALTER TABLE "public"."protocolos_lesion" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."push_tokens" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "usuario_id" "uuid" NOT NULL,
    "token" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "plataforma" "text",
    CONSTRAINT "push_tokens_plataforma_check" CHECK (("plataforma" = ANY (ARRAY['ios'::"text", 'android'::"text", 'web'::"text"])))
);


ALTER TABLE "public"."push_tokens" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reconciliaciones_socios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "ejecutado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    "dry_run" boolean NOT NULL,
    "resumen" "jsonb" NOT NULL,
    "ejecutado_por" "uuid"
);


ALTER TABLE "public"."reconciliaciones_socios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."recordatorio_eventos_envios" (
    "id" bigint NOT NULL,
    "ejecutado_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "eventos" integer NOT NULL,
    "destinatarios" integer NOT NULL,
    "pushes" integer NOT NULL,
    "sin_token" integer NOT NULL,
    "fallidos" integer NOT NULL,
    "detalle" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "errores" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL
);


ALTER TABLE "public"."recordatorio_eventos_envios" OWNER TO "postgres";


ALTER TABLE "public"."recordatorio_eventos_envios" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."recordatorio_eventos_envios_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."recordatorios_deuda_envios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "ejecutado_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "mes" "text" NOT NULL,
    "estado" "text" NOT NULL,
    "motivo" "text",
    "fecha_corte" "date",
    "destinatarios" integer DEFAULT 0 NOT NULL,
    "enviados" integer DEFAULT 0 NOT NULL,
    "sin_token" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "recordatorios_deuda_envios_estado_check" CHECK (("estado" = ANY (ARRAY['enviando'::"text", 'enviado'::"text", 'salteado'::"text", 'error'::"text"]))),
    CONSTRAINT "recordatorios_deuda_envios_mes_check" CHECK (("mes" ~ '^[0-9]{4}-[0-9]{2}$'::"text"))
);


ALTER TABLE "public"."recordatorios_deuda_envios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."recupero_intentos" (
    "clave" "text" NOT NULL,
    "inicio_at" timestamp with time zone NOT NULL,
    "cuenta" integer NOT NULL
);


ALTER TABLE "public"."recupero_intentos" OWNER TO "postgres";


COMMENT ON TABLE "public"."recupero_intentos" IS 'Conteo por ventana fija de pedidos de recupero de contraseña (login-dni). Claves hasheadas; sólo service_role.';



CREATE TABLE IF NOT EXISTS "public"."resultados" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evento_id" "uuid" NOT NULL,
    "puntos_propios" integer NOT NULL,
    "puntos_rival" integer NOT NULL,
    "registrado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "equipo_id" "uuid",
    "rival" "text",
    CONSTRAINT "resultados_puntos_propios_check" CHECK (("puntos_propios" >= 0)),
    CONSTRAINT "resultados_puntos_rival_check" CHECK (("puntos_rival" >= 0))
);


ALTER TABLE "public"."resultados" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."servicios_opcionales" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "descripcion" "text",
    "monto_mensual" numeric(10,2) DEFAULT 0 NOT NULL,
    "activo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."servicios_opcionales" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."socio_servicios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "servicio_id" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "importe" numeric(10,2),
    "variante_nuvix" "text"
);


ALTER TABLE "public"."socio_servicios" OWNER TO "postgres";


COMMENT ON COLUMN "public"."socio_servicios"."importe" IS 'Importe real liquidado por NUVIX para este vínculo puntual. Manda siempre sobre servicios_opcionales.monto_mensual, que es sólo referencia informativa.';



COMMENT ON COLUMN "public"."socio_servicios"."variante_nuvix" IS 'Texto original de NUVIX (ej. "GYM Mayor", "RUGBY CUOTA DEPORTIVA") — sólo trazabilidad, la app no lo interpreta.';



CREATE SEQUENCE IF NOT EXISTS "public"."socios_numero_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE "public"."socios_numero_seq" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."socios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profile_id" "uuid" NOT NULL,
    "numero_socio" "text" DEFAULT "lpad"(("nextval"('"public"."socios_numero_seq"'::"regclass"))::"text", 4, '0'::"text") NOT NULL,
    "dni" "text" NOT NULL,
    "fecha_nacimiento" "date",
    "categoria_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "foto_path" "text",
    "foto_validada" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "mp_customer_id" "text",
    "cabecera_id" "uuid",
    "semaforo" "text",
    "deuda_vencida" numeric(14,2) DEFAULT 0 NOT NULL,
    "meses_impagos" integer DEFAULT 0 NOT NULL,
    "mora_max_dias" integer DEFAULT 0 NOT NULL,
    "deuda_actualizada_at" timestamp with time zone,
    "recordatorio_deuda_enviado_at" timestamp with time zone,
    "ultima_importacion_id" "uuid",
    "excluir_de_import" boolean DEFAULT false NOT NULL,
    "cobro_con_tarjeta" boolean DEFAULT false NOT NULL,
    "aviso_inactividad_enviado_at" timestamp with time zone,
    "sexo" "text",
    "nombre_padron" "text",
    CONSTRAINT "socios_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'activo'::"text", 'moroso'::"text", 'inactivo'::"text"]))),
    CONSTRAINT "socios_semaforo_check" CHECK (("semaforo" = ANY (ARRAY['verde'::"text", 'amarillo'::"text", 'rojo'::"text", 'exento'::"text"]))),
    CONSTRAINT "socios_sexo_check" CHECK ((("sexo" IS NULL) OR ("sexo" = ANY (ARRAY['M'::"text", 'F'::"text"]))))
);


ALTER TABLE "public"."socios" OWNER TO "postgres";


COMMENT ON COLUMN "public"."socios"."recordatorio_deuda_enviado_at" IS 'Última vez que se envió (con éxito) el mail de recordatorio de deuda para este socio. No se resetea entre importaciones — se usa para no reenviar antes de los 15 días.';



COMMENT ON COLUMN "public"."socios"."cobro_con_tarjeta" IS 'true si Vendedor=VISA en el padrón NUVIX (paga con tarjeta, débito o crédito — ambas se cobran automáticamente el mismo día). Poblado por importar-socios (columna "Vendedor" del padrón); sin backfill retroactivo hasta el próximo import mensual.';



COMMENT ON COLUMN "public"."socios"."aviso_inactividad_enviado_at" IS 'Última vez que aviso-inactividad-gimnasio avisó por push que este socio no usa el gimnasio hace 20+ días. Se vuelve a avisar sólo si hubo un ingreso posterior (o pasaron 60 días si nunca ingresó).';



COMMENT ON COLUMN "public"."socios"."sexo" IS 'M | F. Lo llena importar-socios desde la columna Sexo del Padrón Extendido. Null = desconocido. Define la rama (F = damas, M = caballeros) para la división automática.';



CREATE TABLE IF NOT EXISTS "public"."socios_secrets" (
    "socio_id" "uuid" NOT NULL,
    "totp_secret" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "ultimo_paso_usado" bigint
);


ALTER TABLE "public"."socios_secrets" OWNER TO "postgres";


COMMENT ON COLUMN "public"."socios_secrets"."ultimo_paso_usado" IS 'Último paso TOTP (floor(epoch/60)) aceptado en la puerta. Un código con paso <= a este se rechaza.';



CREATE TABLE IF NOT EXISTS "public"."solicitudes_baja" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profile_id" "uuid" NOT NULL,
    "socio_id" "uuid",
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "procesada_at" timestamp with time zone,
    "procesada_por" "uuid",
    CONSTRAINT "solicitudes_baja_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'procesada'::"text", 'rechazada'::"text"])))
);


ALTER TABLE "public"."solicitudes_baja" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_avisos_gestores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reserva_id" "uuid" NOT NULL,
    "profile_id" "uuid" NOT NULL,
    "motivo" "text" DEFAULT 'cancelacion_tardia'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "reclamado_at" timestamp with time zone,
    "intentos" integer DEFAULT 0 NOT NULL,
    "enviado_at" timestamp with time zone,
    "descartado_at" timestamp with time zone,
    "descarte" "text",
    "error" "text",
    CONSTRAINT "tenis_avisos_gestores_descartado_check" CHECK ((("descartado_at" IS NULL) = ("descarte" IS NULL))),
    CONSTRAINT "tenis_avisos_gestores_descarte_check" CHECK (("descarte" = ANY (ARRAY['turno_pasado'::"text", 'sin_permiso'::"text", 'sin_dispositivo'::"text", 'reintentos_agotados'::"text"]))),
    CONSTRAINT "tenis_avisos_gestores_motivo_check" CHECK (("motivo" = 'cancelacion_tardia'::"text"))
);


ALTER TABLE "public"."tenis_avisos_gestores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_avisos_jugadores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reserva_id" "uuid" NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "motivo" "text" DEFAULT 'agregado'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "reclamado_at" timestamp with time zone,
    "intentos" integer DEFAULT 0 NOT NULL,
    "enviado_at" timestamp with time zone,
    "descartado_at" timestamp with time zone,
    "descarte" "text",
    "error" "text",
    CONSTRAINT "tenis_avisos_jugadores_descartado_check" CHECK ((("descartado_at" IS NULL) = ("descarte" IS NULL))),
    CONSTRAINT "tenis_avisos_jugadores_descarte_check" CHECK (("descarte" = ANY (ARRAY['reserva_inactiva'::"text", 'turno_pasado'::"text", 'jugador_quitado'::"text", 'sin_dispositivo'::"text", 'reintentos_agotados'::"text", 'reemplazado'::"text"]))),
    CONSTRAINT "tenis_avisos_jugadores_motivo_check" CHECK (("motivo" = ANY (ARRAY['agregado'::"text", 'cambio'::"text"])))
);


ALTER TABLE "public"."tenis_avisos_jugadores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_bloques" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "cancha_id" "uuid",
    "tipo" "text" NOT NULL,
    "titulo" "text" NOT NULL,
    "dia_semana" integer,
    "fecha" "date",
    "hora_desde" time without time zone NOT NULL,
    "hora_hasta" time without time zone NOT NULL,
    "vigente_desde" "date",
    "vigente_hasta" "date",
    "activo" boolean DEFAULT true NOT NULL,
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tenis_bloques_dia_o_fecha_check" CHECK ((("dia_semana" IS NULL) <> ("fecha" IS NULL))),
    CONSTRAINT "tenis_bloques_dia_semana_check" CHECK ((("dia_semana" >= 1) AND ("dia_semana" <= 7))),
    CONSTRAINT "tenis_bloques_horas_check" CHECK (("hora_desde" < "hora_hasta")),
    CONSTRAINT "tenis_bloques_tipo_check" CHECK (("tipo" = ANY (ARRAY['clase'::"text", 'entrenamiento'::"text", 'torneo'::"text", 'no_disponible'::"text", 'en_suspenso'::"text"]))),
    CONSTRAINT "tenis_bloques_titulo_check" CHECK ((("length"("btrim"("titulo")) >= 1) AND ("length"("btrim"("titulo")) <= 120))),
    CONSTRAINT "tenis_bloques_vigencia_check" CHECK ((("vigente_desde" IS NULL) OR ("vigente_hasta" IS NULL) OR ("vigente_hasta" >= "vigente_desde")))
);


ALTER TABLE "public"."tenis_bloques" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_canchas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "superficie" "text" DEFAULT 'polvo de ladrillo'::"text" NOT NULL,
    "luz" boolean DEFAULT true NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    "orden" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tenis_canchas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_cobros_ajustes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reserva_id" "uuid" NOT NULL,
    "socio_id" "uuid",
    "invitado_id" "uuid",
    "nombre" "text" NOT NULL,
    "monto" integer NOT NULL,
    "motivo" "text" NOT NULL,
    "created_by" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "resuelto_at" timestamp with time zone,
    "resuelto_por" "uuid",
    CONSTRAINT "tenis_cobros_ajustes_monto_check" CHECK (("monto" <> 0)),
    CONSTRAINT "tenis_cobros_ajustes_motivo_check" CHECK (("motivo" = ANY (ARRAY['jugador_quitado'::"text", 'cambio_turno'::"text"])))
);


ALTER TABLE "public"."tenis_cobros_ajustes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_config" (
    "id" boolean DEFAULT true NOT NULL,
    "hora_desde" time without time zone DEFAULT '08:00:00'::time without time zone NOT NULL,
    "hora_hasta" time without time zone DEFAULT '22:00:00'::time without time zone NOT NULL,
    "modulo_min" integer DEFAULT 30 NOT NULL,
    "margen_inicio_min" integer DEFAULT 5 NOT NULL,
    "singles_min" integer DEFAULT 60 NOT NULL,
    "dobles_min" integer DEFAULT 90 NOT NULL,
    "max_reservas_dia" integer DEFAULT 1 NOT NULL,
    "max_activas" integer DEFAULT 2 NOT NULL,
    "anticipacion_dias" integer DEFAULT 2 NOT NULL,
    "cancelacion_horas" integer DEFAULT 3 NOT NULL,
    "comprobante_horas_antes" integer DEFAULT 3 NOT NULL,
    "hold_min" integer DEFAULT 15 NOT NULL,
    "alias_pago" "text" DEFAULT 'club.demo.tenis'::"text" NOT NULL,
    "precio_socio_single" integer DEFAULT 9000 NOT NULL,
    "precio_socio_dobles" integer DEFAULT 10000 NOT NULL,
    "precio_nosocio_single" integer DEFAULT 16000 NOT NULL,
    "precio_nosocio_dobles" integer DEFAULT 18000 NOT NULL,
    "bloquear_morosos" boolean DEFAULT true NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_by" "uuid",
    "dias_vista" integer DEFAULT 7 NOT NULL,
    "aviso_cancelacion_horas" integer DEFAULT 3 NOT NULL,
    CONSTRAINT "tenis_config_alias_pago_check" CHECK ((("length"("btrim"("alias_pago")) >= 3) AND ("length"("btrim"("alias_pago")) <= 60))),
    CONSTRAINT "tenis_config_anticipacion_dias_check" CHECK ((("anticipacion_dias" >= 0) AND ("anticipacion_dias" <= 30))),
    CONSTRAINT "tenis_config_aviso_cancelacion_horas_check" CHECK ((("aviso_cancelacion_horas" >= 0) AND ("aviso_cancelacion_horas" <= 72))),
    CONSTRAINT "tenis_config_cancelacion_horas_check" CHECK ((("cancelacion_horas" >= 0) AND ("cancelacion_horas" <= 72))),
    CONSTRAINT "tenis_config_comprobante_horas_antes_check" CHECK ((("comprobante_horas_antes" >= 0) AND ("comprobante_horas_antes" <= 72))),
    CONSTRAINT "tenis_config_dias_vista_check" CHECK ((("dias_vista" >= 1) AND ("dias_vista" <= 31))),
    CONSTRAINT "tenis_config_dobles_min_check" CHECK (("dobles_min" > 0)),
    CONSTRAINT "tenis_config_duracion_check" CHECK (((("singles_min" % "modulo_min") = 0) AND (("dobles_min" % "modulo_min") = 0))),
    CONSTRAINT "tenis_config_hold_min_check" CHECK ((("hold_min" >= 1) AND ("hold_min" <= 120))),
    CONSTRAINT "tenis_config_horas_check" CHECK (("hora_desde" < "hora_hasta")),
    CONSTRAINT "tenis_config_id_check" CHECK ("id"),
    CONSTRAINT "tenis_config_margen_inicio_min_check" CHECK ((("margen_inicio_min" >= 0) AND ("margen_inicio_min" <= 30))),
    CONSTRAINT "tenis_config_max_activas_check" CHECK (("max_activas" >= 1)),
    CONSTRAINT "tenis_config_max_reservas_dia_check" CHECK (("max_reservas_dia" >= 1)),
    CONSTRAINT "tenis_config_modulo_min_check" CHECK ((("modulo_min" >= 5) AND ("modulo_min" <= 120))),
    CONSTRAINT "tenis_config_precio_nosocio_dobles_check" CHECK (("precio_nosocio_dobles" >= 0)),
    CONSTRAINT "tenis_config_precio_nosocio_single_check" CHECK (("precio_nosocio_single" >= 0)),
    CONSTRAINT "tenis_config_precio_socio_dobles_check" CHECK (("precio_socio_dobles" >= 0)),
    CONSTRAINT "tenis_config_precio_socio_single_check" CHECK (("precio_socio_single" >= 0)),
    CONSTRAINT "tenis_config_singles_min_check" CHECK (("singles_min" > 0))
);


ALTER TABLE "public"."tenis_config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_horarios" (
    "dia_semana" integer NOT NULL,
    "hora_desde" time without time zone NOT NULL,
    "hora_hasta" time without time zone NOT NULL,
    "activo" boolean DEFAULT true NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_by" "uuid",
    CONSTRAINT "tenis_horarios_dia_semana_check" CHECK ((("dia_semana" >= 1) AND ("dia_semana" <= 7))),
    CONSTRAINT "tenis_horarios_horas_check" CHECK (("hora_desde" < "hora_hasta"))
);


ALTER TABLE "public"."tenis_horarios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_infracciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid",
    "invitado_id" "uuid",
    "reserva_id" "uuid",
    "tipo" "text" NOT NULL,
    "nota" "text",
    "perdonada" boolean DEFAULT false NOT NULL,
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tenis_infracciones_persona_check" CHECK ((("socio_id" IS NULL) <> ("invitado_id" IS NULL))),
    CONSTRAINT "tenis_infracciones_tipo_check" CHECK (("tipo" = ANY (ARRAY['no_show'::"text", 'jugadores_incorrectos'::"text", 'otra'::"text"])))
);


ALTER TABLE "public"."tenis_infracciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_invitados" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "dni" "text",
    "nombre" "text",
    "apellido" "text",
    "email" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tenis_invitados_dni_check" CHECK (("dni" ~ '^[0-9A-Z]{5,12}$'::"text"))
);


ALTER TABLE "public"."tenis_invitados" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_invitados_intentos" (
    "id" bigint NOT NULL,
    "clave" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tenis_invitados_intentos" OWNER TO "postgres";


ALTER TABLE "public"."tenis_invitados_intentos" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."tenis_invitados_intentos_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."tenis_novedades" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "titulo" "text" NOT NULL,
    "texto" "text" NOT NULL,
    "destacada" boolean DEFAULT false NOT NULL,
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "enviada_at" timestamp with time zone,
    "push_enviados" integer DEFAULT 0 NOT NULL,
    "mails_enviados" integer DEFAULT 0 NOT NULL,
    "push_terminado_at" timestamp with time zone,
    "envio_terminado_at" timestamp with time zone,
    CONSTRAINT "tenis_novedades_mails_enviados_check" CHECK (("mails_enviados" >= 0)),
    CONSTRAINT "tenis_novedades_push_enviados_check" CHECK (("push_enviados" >= 0)),
    CONSTRAINT "tenis_novedades_texto_check" CHECK ((("length"("btrim"("texto")) >= 1) AND ("length"("btrim"("texto")) <= 4000))),
    CONSTRAINT "tenis_novedades_titulo_check" CHECK ((("length"("btrim"("titulo")) >= 1) AND ("length"("btrim"("titulo")) <= 120)))
);


ALTER TABLE "public"."tenis_novedades" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_reserva_jugadores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reserva_id" "uuid" NOT NULL,
    "socio_id" "uuid",
    "invitado_id" "uuid",
    "es_titular" boolean DEFAULT false NOT NULL,
    "cargo" integer DEFAULT 0 NOT NULL,
    "motivo_cargo" "text",
    "cobrado" boolean DEFAULT false NOT NULL,
    "cobrado_por" "uuid",
    "cobrado_at" timestamp with time zone,
    "check_in_at" timestamp with time zone,
    "check_in_por" "uuid",
    "cargo_no_show" integer DEFAULT 0 NOT NULL,
    "cargo_no_show_cobrado" boolean DEFAULT false NOT NULL,
    "cargo_no_show_cobrado_por" "uuid",
    "cargo_no_show_cobrado_at" timestamp with time zone,
    "monto_cobrado" integer,
    "a_designar" boolean DEFAULT false NOT NULL,
    CONSTRAINT "tenis_jugadores_a_designar_titular_check" CHECK ((NOT ("a_designar" AND "es_titular"))),
    CONSTRAINT "tenis_jugadores_monto_cobrado_check" CHECK (("cobrado" = ("monto_cobrado" IS NOT NULL))),
    CONSTRAINT "tenis_jugadores_persona_check" CHECK (
CASE
    WHEN "a_designar" THEN (("socio_id" IS NULL) AND ("invitado_id" IS NULL))
    ELSE (("socio_id" IS NULL) <> ("invitado_id" IS NULL))
END),
    CONSTRAINT "tenis_reserva_jugadores_cargo_check" CHECK (("cargo" >= 0)),
    CONSTRAINT "tenis_reserva_jugadores_cargo_no_show_check" CHECK (("cargo_no_show" >= 0)),
    CONSTRAINT "tenis_reserva_jugadores_monto_cobrado_check" CHECK (("monto_cobrado" >= 0)),
    CONSTRAINT "tenis_reserva_jugadores_motivo_cargo_check" CHECK (("motivo_cargo" = ANY (ARRAY['carnet_gratis'::"text", 'turno_extra'::"text", 'socio'::"text", 'no_socio'::"text", 'no_show'::"text", 'a_designar'::"text"])))
);


ALTER TABLE "public"."tenis_reserva_jugadores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_reservas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "cancha_id" "uuid" NOT NULL,
    "inicio" timestamp with time zone NOT NULL,
    "fin" timestamp with time zone NOT NULL,
    "rango" "tstzrange" GENERATED ALWAYS AS ("tstzrange"("inicio", "fin", '[)'::"text")) STORED,
    "modalidad" "text" NOT NULL,
    "origen" "text" NOT NULL,
    "titular_socio_id" "uuid",
    "titular_invitado_id" "uuid",
    "estado" "text" DEFAULT 'confirmada'::"text" NOT NULL,
    "hold_vence_at" timestamp with time zone,
    "confirmacion_token_hash" "text",
    "comprobante_path" "text",
    "comprobante_estado" "text",
    "comprobante_motivo" "text",
    "comprobante_vence_at" timestamp with time zone,
    "cancelada_por" "uuid",
    "cancelada_at" timestamp with time zone,
    "cancelacion_motivo" "text",
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "comentario" "text",
    "cancelacion_anticipacion_min" integer,
    CONSTRAINT "tenis_reservas_comentario_check" CHECK ((("comentario" IS NULL) OR ("length"("comentario") <= 280))),
    CONSTRAINT "tenis_reservas_comprobante_estado_check" CHECK (("comprobante_estado" = ANY (ARRAY['pendiente'::"text", 'aprobado'::"text", 'rechazado'::"text"]))),
    CONSTRAINT "tenis_reservas_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente_confirmacion'::"text", 'pendiente_comprobante'::"text", 'confirmada'::"text", 'jugada'::"text", 'no_show'::"text", 'cancelada'::"text", 'vencida'::"text"]))),
    CONSTRAINT "tenis_reservas_horas_check" CHECK (("fin" > "inicio")),
    CONSTRAINT "tenis_reservas_modalidad_check" CHECK (("modalidad" = ANY (ARRAY['singles'::"text", 'dobles'::"text"]))),
    CONSTRAINT "tenis_reservas_origen_check" CHECK (("origen" = ANY (ARRAY['socio'::"text", 'invitado'::"text", 'telefonica'::"text", 'extension'::"text"]))),
    CONSTRAINT "tenis_reservas_titular_check" CHECK ((("titular_socio_id" IS NULL) <> ("titular_invitado_id" IS NULL)))
);


ALTER TABLE "public"."tenis_reservas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_reservas_historial" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reserva_id" "uuid" NOT NULL,
    "version" integer NOT NULL,
    "accion" "text" NOT NULL,
    "snapshot" "jsonb" NOT NULL,
    "hecho_por" "uuid",
    "hecho_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "tx_id" bigint DEFAULT "txid_current"() NOT NULL,
    "tx_stmt_at" timestamp with time zone DEFAULT "statement_timestamp"() NOT NULL,
    CONSTRAINT "tenis_reservas_historial_accion_check" CHECK (("accion" = ANY (ARRAY['creada'::"text", 'editada'::"text", 'jugadores'::"text", 'cancelada'::"text", 'estado'::"text", 'cobro'::"text"])))
);


ALTER TABLE "public"."tenis_reservas_historial" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tenis_suspensiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid",
    "invitado_id" "uuid",
    "desde" "date" NOT NULL,
    "hasta" "date" NOT NULL,
    "motivo" "text",
    "creado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "levantada_at" timestamp with time zone,
    "levantada_por" "uuid",
    CONSTRAINT "tenis_suspensiones_fechas_check" CHECK (("hasta" >= "desde")),
    CONSTRAINT "tenis_suspensiones_persona_check" CHECK ((("socio_id" IS NULL) <> ("invitado_id" IS NULL)))
);


ALTER TABLE "public"."tenis_suspensiones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."terminos_aceptaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profile_id" "uuid" NOT NULL,
    "version_id" "uuid" NOT NULL,
    "aceptado_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."terminos_aceptaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."terminos_versiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "version" "text" NOT NULL,
    "titulo" "text" NOT NULL,
    "pdf_path" "text" NOT NULL,
    "activo" boolean DEFAULT false NOT NULL,
    "publicado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."terminos_versiones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tutor_verificaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "email" "text" NOT NULL,
    "codigo_hash" "text" NOT NULL,
    "relacion" "text" NOT NULL,
    "fecha_nacimiento_tutor" "date" NOT NULL,
    "expires_at" timestamp with time zone NOT NULL,
    "intentos" integer DEFAULT 0 NOT NULL,
    "usado_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tutor_verificaciones_email_check" CHECK (("email" = "lower"("email"))),
    CONSTRAINT "tutor_verificaciones_relacion_check" CHECK (("relacion" = ANY (ARRAY['madre'::"text", 'padre'::"text", 'tutor'::"text", 'otro'::"text"])))
);


ALTER TABLE "public"."tutor_verificaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tutores_menores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tutor_profile_id" "uuid" NOT NULL,
    "socio_id" "uuid" NOT NULL,
    "relacion" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tutores_menores_relacion_check" CHECK (("relacion" = ANY (ARRAY['madre'::"text", 'padre'::"text", 'tutor'::"text", 'otro'::"text"])))
);


ALTER TABLE "public"."tutores_menores" OWNER TO "postgres";


ALTER TABLE ONLY "public"."accesos"
    ADD CONSTRAINT "accesos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_evento_id_jugador_id_key" UNIQUE ("evento_id", "jugador_id");



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."beneficios"
    ADD CONSTRAINT "beneficios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."categorias_socio_historial"
    ADD CONSTRAINT "categorias_socio_historial_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."categorias_socio"
    ADD CONSTRAINT "categorias_socio_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cobranzas"
    ADD CONSTRAINT "cobranzas_evento_financiero_id_jugador_id_key" UNIQUE ("evento_financiero_id", "jugador_id");



ALTER TABLE ONLY "public"."cobranzas"
    ADD CONSTRAINT "cobranzas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."comprobantes_deuda"
    ADD CONSTRAINT "comprobantes_deuda_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuotas"
    ADD CONSTRAINT "cuotas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuotas"
    ADD CONSTRAINT "cuotas_socio_id_periodo_key" UNIQUE ("socio_id", "periodo");



ALTER TABLE ONLY "public"."division_automatica_config"
    ADD CONSTRAINT "division_automatica_config_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."divisiones"
    ADD CONSTRAINT "divisiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."documentos_fichaje"
    ADD CONSTRAINT "documentos_fichaje_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."egresos_evento"
    ADD CONSTRAINT "egresos_evento_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."equipos"
    ADD CONSTRAINT "equipos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."eventos_financieros_divisiones"
    ADD CONSTRAINT "eventos_financieros_divisione_evento_financiero_id_division_key" UNIQUE ("evento_financiero_id", "division_id");



ALTER TABLE ONLY "public"."eventos_financieros_divisiones"
    ADD CONSTRAINT "eventos_financieros_divisiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."eventos_financieros"
    ADD CONSTRAINT "eventos_financieros_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."eventos"
    ADD CONSTRAINT "eventos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."fechas_debito_automatico"
    ADD CONSTRAINT "fechas_debito_automatico_fecha_key" UNIQUE ("fecha");



ALTER TABLE ONLY "public"."fechas_debito_automatico"
    ADD CONSTRAINT "fechas_debito_automatico_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."fichajes"
    ADD CONSTRAINT "fichajes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_config"
    ADD CONSTRAINT "gimnasio_config_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_faltas_eventos"
    ADD CONSTRAINT "gimnasio_faltas_eventos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_faltas_eventos"
    ADD CONSTRAINT "gimnasio_faltas_eventos_uq" UNIQUE ("socio_id", "franja_id", "tipo", "fecha_ref");



ALTER TABLE ONLY "public"."gimnasio_franjas_excepciones"
    ADD CONSTRAINT "gimnasio_franjas_excepciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_franjas"
    ADD CONSTRAINT "gimnasio_franjas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_franjas"
    ADD CONSTRAINT "gimnasio_franjas_sin_solape" EXCLUDE USING "gist" ("dia_semana" WITH =, "tsrange"(('2000-01-01'::"date" + "hora_desde"), ('2000-01-01'::"date" + "hora_hasta"), '[)'::"text") WITH &&) WHERE ("activa");



ALTER TABLE ONLY "public"."gimnasio_reservas"
    ADD CONSTRAINT "gimnasio_reservas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."gimnasio_turnos_fijos"
    ADD CONSTRAINT "gimnasio_turnos_fijos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."grtp_etapas"
    ADD CONSTRAINT "grtp_etapas_numero_key" UNIQUE ("numero");



ALTER TABLE ONLY "public"."grtp_etapas"
    ADD CONSTRAINT "grtp_etapas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."importaciones_deuda"
    ADD CONSTRAINT "importaciones_deuda_fecha_corte_key" UNIQUE ("fecha_corte");



ALTER TABLE ONLY "public"."importaciones_deuda"
    ADD CONSTRAINT "importaciones_deuda_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."importaciones_servicios"
    ADD CONSTRAINT "importaciones_servicios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."importaciones_socios"
    ADD CONSTRAINT "importaciones_socios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."items_pedido"
    ADD CONSTRAINT "items_pedido_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."jugadores"
    ADD CONSTRAINT "jugadores_dni_division_id_key" UNIQUE ("dni", "division_id");



ALTER TABLE ONLY "public"."jugadores"
    ADD CONSTRAINT "jugadores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."lesiones"
    ADD CONSTRAINT "lesiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."mesa_jugadores"
    ADD CONSTRAINT "mesa_jugadores_mesa_id_jugador_id_key" UNIQUE ("mesa_id", "jugador_id");



ALTER TABLE ONLY "public"."mesa_jugadores"
    ADD CONSTRAINT "mesa_jugadores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."mesas_de_partido"
    ADD CONSTRAINT "mesas_de_partido_evento_equipo_unique" UNIQUE ("evento_id", "equipo_id");



ALTER TABLE ONLY "public"."mesas_de_partido"
    ADD CONSTRAINT "mesas_de_partido_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."noticias"
    ADD CONSTRAINT "noticias_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."notificaciones_destinatarios"
    ADD CONSTRAINT "notificaciones_destinatarios_notificacion_id_usuario_id_key" UNIQUE ("notificacion_id", "usuario_id");



ALTER TABLE ONLY "public"."notificaciones_destinatarios"
    ADD CONSTRAINT "notificaciones_destinatarios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."notificaciones"
    ADD CONSTRAINT "notificaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pagos_socios"
    ADD CONSTRAINT "pagos_socios_mp_payment_id_key" UNIQUE ("mp_payment_id");



ALTER TABLE ONLY "public"."pagos_socios"
    ADD CONSTRAINT "pagos_socios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pedidos"
    ADD CONSTRAINT "pedidos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."protocolo_alertas"
    ADD CONSTRAINT "protocolo_alertas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."protocolo_pasos"
    ADD CONSTRAINT "protocolo_pasos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."protocolo_pasos"
    ADD CONSTRAINT "protocolo_pasos_protocolo_id_orden_key" UNIQUE ("protocolo_id", "orden");



ALTER TABLE ONLY "public"."protocolos_lesion"
    ADD CONSTRAINT "protocolos_lesion_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."protocolos"
    ADD CONSTRAINT "protocolos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."push_tokens"
    ADD CONSTRAINT "push_tokens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."push_tokens"
    ADD CONSTRAINT "push_tokens_token_key" UNIQUE ("token");



ALTER TABLE ONLY "public"."reconciliaciones_socios"
    ADD CONSTRAINT "reconciliaciones_socios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."recordatorio_eventos_envios"
    ADD CONSTRAINT "recordatorio_eventos_envios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."recordatorios_deuda_envios"
    ADD CONSTRAINT "recordatorios_deuda_envios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."recupero_intentos"
    ADD CONSTRAINT "recupero_intentos_pkey" PRIMARY KEY ("clave");



ALTER TABLE ONLY "public"."resultados"
    ADD CONSTRAINT "resultados_evento_equipo_unique" UNIQUE ("evento_id", "equipo_id");



ALTER TABLE ONLY "public"."resultados"
    ADD CONSTRAINT "resultados_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."servicios_opcionales"
    ADD CONSTRAINT "servicios_opcionales_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."socio_servicios"
    ADD CONSTRAINT "socio_servicios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."socio_servicios"
    ADD CONSTRAINT "socio_servicios_socio_id_servicio_id_key" UNIQUE ("socio_id", "servicio_id");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_dni_key" UNIQUE ("dni");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_numero_socio_key" UNIQUE ("numero_socio");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_profile_id_key" UNIQUE ("profile_id");



ALTER TABLE ONLY "public"."socios_secrets"
    ADD CONSTRAINT "socios_secrets_pkey" PRIMARY KEY ("socio_id");



ALTER TABLE ONLY "public"."solicitudes_baja"
    ADD CONSTRAINT "solicitudes_baja_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_avisos_gestores"
    ADD CONSTRAINT "tenis_avisos_gestores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_avisos_gestores"
    ADD CONSTRAINT "tenis_avisos_gestores_uq" UNIQUE ("reserva_id", "profile_id", "motivo");



ALTER TABLE ONLY "public"."tenis_avisos_jugadores"
    ADD CONSTRAINT "tenis_avisos_jugadores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_bloques"
    ADD CONSTRAINT "tenis_bloques_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_canchas"
    ADD CONSTRAINT "tenis_canchas_nombre_key" UNIQUE ("nombre");



ALTER TABLE ONLY "public"."tenis_canchas"
    ADD CONSTRAINT "tenis_canchas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_config"
    ADD CONSTRAINT "tenis_config_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_horarios"
    ADD CONSTRAINT "tenis_horarios_pkey" PRIMARY KEY ("dia_semana");



ALTER TABLE ONLY "public"."tenis_infracciones"
    ADD CONSTRAINT "tenis_infracciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_invitados"
    ADD CONSTRAINT "tenis_invitados_dni_key" UNIQUE ("dni");



ALTER TABLE ONLY "public"."tenis_invitados_intentos"
    ADD CONSTRAINT "tenis_invitados_intentos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_invitados"
    ADD CONSTRAINT "tenis_invitados_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_jugadores_invitado_uq" UNIQUE ("reserva_id", "invitado_id");



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_jugadores_socio_uq" UNIQUE ("reserva_id", "socio_id");



ALTER TABLE ONLY "public"."tenis_novedades"
    ADD CONSTRAINT "tenis_novedades_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_reservas_historial"
    ADD CONSTRAINT "tenis_reservas_historial_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_reservas_historial"
    ADD CONSTRAINT "tenis_reservas_historial_version_uq" UNIQUE ("reserva_id", "version");



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_sin_solape" EXCLUDE USING "gist" ("cancha_id" WITH =, "rango" WITH &&) WHERE (("estado" = ANY (ARRAY['pendiente_confirmacion'::"text", 'pendiente_comprobante'::"text", 'confirmada'::"text", 'jugada'::"text"])));



ALTER TABLE ONLY "public"."tenis_suspensiones"
    ADD CONSTRAINT "tenis_suspensiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."terminos_aceptaciones"
    ADD CONSTRAINT "terminos_aceptaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."terminos_aceptaciones"
    ADD CONSTRAINT "terminos_aceptaciones_profile_id_version_id_key" UNIQUE ("profile_id", "version_id");



ALTER TABLE ONLY "public"."terminos_versiones"
    ADD CONSTRAINT "terminos_versiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."terminos_versiones"
    ADD CONSTRAINT "terminos_versiones_version_key" UNIQUE ("version");



ALTER TABLE ONLY "public"."tutor_verificaciones"
    ADD CONSTRAINT "tutor_verificaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tutores_menores"
    ADD CONSTRAINT "tutores_menores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tutores_menores"
    ADD CONSTRAINT "tutores_menores_tutor_profile_id_socio_id_key" UNIQUE ("tutor_profile_id", "socio_id");



CREATE INDEX "accesos_creado_en_idx" ON "public"."accesos" USING "btree" ("creado_en");



CREATE UNIQUE INDEX "accesos_id_cola_uq" ON "public"."accesos" USING "btree" ("id_cola");



CREATE INDEX "accesos_invitado_dni_idx" ON "public"."accesos" USING "btree" ("invitado_dni") WHERE ("invitado_dni" IS NOT NULL);



CREATE INDEX "accesos_socio_id_idx" ON "public"."accesos" USING "btree" ("socio_id");



CREATE INDEX "asistencias_division_id_idx" ON "public"."asistencias" USING "btree" ("division_id");



CREATE INDEX "asistencias_estado_idx" ON "public"."asistencias" USING "btree" ("estado");



CREATE INDEX "asistencias_evento_id_idx" ON "public"."asistencias" USING "btree" ("evento_id");



CREATE INDEX "asistencias_jugador_id_idx" ON "public"."asistencias" USING "btree" ("jugador_id");



CREATE INDEX "asistencias_registrado_por_idx" ON "public"."asistencias" USING "btree" ("registrado_por");



CREATE INDEX "beneficios_activo_orden_idx" ON "public"."beneficios" USING "btree" ("activo", "orden");



CREATE INDEX "categorias_socio_activa_idx" ON "public"."categorias_socio" USING "btree" ("activa");



CREATE INDEX "categorias_socio_historial_categoria_id_idx" ON "public"."categorias_socio_historial" USING "btree" ("categoria_id");



CREATE INDEX "cobranzas_estado_idx" ON "public"."cobranzas" USING "btree" ("estado");



CREATE INDEX "cobranzas_evento_financiero_id_idx" ON "public"."cobranzas" USING "btree" ("evento_financiero_id");



CREATE INDEX "cobranzas_jugador_id_idx" ON "public"."cobranzas" USING "btree" ("jugador_id");



CREATE INDEX "cobranzas_registrado_por_idx" ON "public"."cobranzas" USING "btree" ("registrado_por");



CREATE INDEX "comprobantes_deuda_importacion_id_idx" ON "public"."comprobantes_deuda" USING "btree" ("importacion_id");



CREATE INDEX "comprobantes_deuda_socio_id_idx" ON "public"."comprobantes_deuda" USING "btree" ("socio_id");



CREATE INDEX "cuotas_estado_idx" ON "public"."cuotas" USING "btree" ("estado");



CREATE INDEX "cuotas_periodo_idx" ON "public"."cuotas" USING "btree" ("periodo");



CREATE INDEX "cuotas_socio_id_idx" ON "public"."cuotas" USING "btree" ("socio_id");



CREATE INDEX "cuotas_socio_id_periodo_idx" ON "public"."cuotas" USING "btree" ("socio_id", "periodo");



CREATE UNIQUE INDEX "divisiones_recibe_adultos_unico" ON "public"."divisiones" USING "btree" ("deporte", "rama") WHERE ("activa" AND "recibe_adultos");



CREATE INDEX "documentos_fichaje_fichaje_id_idx" ON "public"."documentos_fichaje" USING "btree" ("fichaje_id");



CREATE INDEX "egresos_evento_evento_financiero_id_idx" ON "public"."egresos_evento" USING "btree" ("evento_financiero_id");



CREATE INDEX "equipos_created_by_idx" ON "public"."equipos" USING "btree" ("created_by");



CREATE INDEX "equipos_division_id_idx" ON "public"."equipos" USING "btree" ("division_id");



CREATE UNIQUE INDEX "equipos_division_nombre_key" ON "public"."equipos" USING "btree" ("division_id", "nombre");



CREATE INDEX "eventos_cancelado_idx" ON "public"."eventos" USING "btree" ("cancelado");



CREATE INDEX "eventos_creado_por_idx" ON "public"."eventos" USING "btree" ("creado_por");



CREATE INDEX "eventos_division_id_idx" ON "public"."eventos" USING "btree" ("division_id");



CREATE INDEX "eventos_fecha_idx" ON "public"."eventos" USING "btree" ("fecha");



CREATE INDEX "eventos_financieros_creado_por_idx" ON "public"."eventos_financieros" USING "btree" ("creado_por");



CREATE INDEX "eventos_financieros_division_id_idx" ON "public"."eventos_financieros" USING "btree" ("division_id");



CREATE INDEX "eventos_financieros_divisiones_division_id_idx" ON "public"."eventos_financieros_divisiones" USING "btree" ("division_id");



CREATE INDEX "eventos_financieros_estado_idx" ON "public"."eventos_financieros" USING "btree" ("estado");



CREATE INDEX "eventos_financieros_evento_id_idx" ON "public"."eventos_financieros" USING "btree" ("evento_id");



CREATE INDEX "eventos_financieros_tipo_idx" ON "public"."eventos_financieros" USING "btree" ("tipo");



CREATE INDEX "eventos_tipo_idx" ON "public"."eventos" USING "btree" ("tipo");



CREATE INDEX "fichajes_jugador_id_idx" ON "public"."fichajes" USING "btree" ("jugador_id");



CREATE INDEX "fichajes_registrado_por_idx" ON "public"."fichajes" USING "btree" ("registrado_por");



CREATE UNIQUE INDEX "gimnasio_excepciones_fecha_franja_uq" ON "public"."gimnasio_franjas_excepciones" USING "btree" ("fecha", "franja_id") WHERE ("franja_id" IS NOT NULL);



CREATE UNIQUE INDEX "gimnasio_excepciones_fecha_general_uq" ON "public"."gimnasio_franjas_excepciones" USING "btree" ("fecha") WHERE ("franja_id" IS NULL);



CREATE INDEX "gimnasio_faltas_eventos_franja_idx" ON "public"."gimnasio_faltas_eventos" USING "btree" ("franja_id");



CREATE INDEX "gimnasio_franjas_dia_idx" ON "public"."gimnasio_franjas" USING "btree" ("dia_semana") WHERE "activa";



CREATE UNIQUE INDEX "gimnasio_reservas_activa_uq" ON "public"."gimnasio_reservas" USING "btree" ("socio_id", "franja_id", "fecha") WHERE ("estado" <> 'cancelada'::"text");



CREATE INDEX "gimnasio_reservas_franja_fecha_idx" ON "public"."gimnasio_reservas" USING "btree" ("franja_id", "fecha");



CREATE INDEX "gimnasio_reservas_socio_fecha_idx" ON "public"."gimnasio_reservas" USING "btree" ("socio_id", "fecha");



CREATE INDEX "gimnasio_reservas_turno_fijo_idx" ON "public"."gimnasio_reservas" USING "btree" ("turno_fijo_id") WHERE ("turno_fijo_id" IS NOT NULL);



CREATE UNIQUE INDEX "gimnasio_turnos_fijos_activo_uq" ON "public"."gimnasio_turnos_fijos" USING "btree" ("socio_id", "franja_id") WHERE "activo";



CREATE INDEX "gimnasio_turnos_fijos_franja_idx" ON "public"."gimnasio_turnos_fijos" USING "btree" ("franja_id") WHERE "activo";



CREATE INDEX "idx_notif_dest_notif_usuario" ON "public"."notificaciones_destinatarios" USING "btree" ("notificacion_id", "usuario_id");



CREATE INDEX "importaciones_servicios_created_at_idx" ON "public"."importaciones_servicios" USING "btree" ("created_at" DESC);



CREATE INDEX "items_pedido_pedido_id_idx" ON "public"."items_pedido" USING "btree" ("pedido_id");



CREATE INDEX "jugadores_activo_idx" ON "public"."jugadores" USING "btree" ("activo");



CREATE INDEX "jugadores_division_id_idx" ON "public"."jugadores" USING "btree" ("division_id");



CREATE INDEX "jugadores_dni_idx" ON "public"."jugadores" USING "btree" ("dni");



CREATE INDEX "jugadores_socio_id_idx" ON "public"."jugadores" USING "btree" ("socio_id");



CREATE INDEX "lesiones_division_id_idx" ON "public"."lesiones" USING "btree" ("division_id");



CREATE INDEX "lesiones_fecha_idx" ON "public"."lesiones" USING "btree" ("fecha");



CREATE INDEX "lesiones_grado_idx" ON "public"."lesiones" USING "btree" ("grado");



CREATE INDEX "lesiones_jugador_id_idx" ON "public"."lesiones" USING "btree" ("jugador_id");



CREATE INDEX "lesiones_registrado_por_idx" ON "public"."lesiones" USING "btree" ("registrado_por");



CREATE INDEX "mesa_jugadores_jugador_id_idx" ON "public"."mesa_jugadores" USING "btree" ("jugador_id");



CREATE INDEX "mesa_jugadores_mesa_id_idx" ON "public"."mesa_jugadores" USING "btree" ("mesa_id");



CREATE INDEX "mesas_de_partido_equipo_id_idx" ON "public"."mesas_de_partido" USING "btree" ("equipo_id");



CREATE INDEX "mesas_de_partido_evento_id_idx" ON "public"."mesas_de_partido" USING "btree" ("evento_id");



CREATE INDEX "noticias_autor_id_idx" ON "public"."noticias" USING "btree" ("autor_id");



CREATE INDEX "noticias_created_at_idx" ON "public"."noticias" USING "btree" ("created_at" DESC);



CREATE INDEX "noticias_etiquetas_idx" ON "public"."noticias" USING "gin" ("etiquetas");



CREATE INDEX "noticias_publicada_idx" ON "public"."noticias" USING "btree" ("publicada");



CREATE INDEX "notificaciones_created_at_idx" ON "public"."notificaciones" USING "btree" ("created_at" DESC);



CREATE INDEX "notificaciones_destinatarios_leida_idx" ON "public"."notificaciones_destinatarios" USING "btree" ("leida");



CREATE INDEX "notificaciones_destinatarios_notificacion_id_idx" ON "public"."notificaciones_destinatarios" USING "btree" ("notificacion_id");



CREATE INDEX "notificaciones_destinatarios_usuario_id_idx" ON "public"."notificaciones_destinatarios" USING "btree" ("usuario_id");



CREATE INDEX "notificaciones_destinatarios_usuario_id_leida_idx" ON "public"."notificaciones_destinatarios" USING "btree" ("usuario_id", "leida");



CREATE INDEX "notificaciones_origen_usuario_id_idx" ON "public"."notificaciones" USING "btree" ("origen_usuario_id");



CREATE INDEX "pagos_socios_cuota_id_idx" ON "public"."pagos_socios" USING "btree" ("cuota_id");



CREATE INDEX "pagos_socios_estado_idx" ON "public"."pagos_socios" USING "btree" ("estado");



CREATE INDEX "pagos_socios_mp_payment_id_idx" ON "public"."pagos_socios" USING "btree" ("mp_payment_id");



CREATE INDEX "pagos_socios_registrado_por_idx" ON "public"."pagos_socios" USING "btree" ("registrado_por");



CREATE INDEX "pagos_socios_socio_id_idx" ON "public"."pagos_socios" USING "btree" ("socio_id");



CREATE INDEX "pedidos_estado_idx" ON "public"."pedidos" USING "btree" ("estado");



CREATE INDEX "pedidos_evento_financiero_id_idx" ON "public"."pedidos" USING "btree" ("evento_financiero_id");



CREATE INDEX "pedidos_manager_id_idx" ON "public"."pedidos" USING "btree" ("manager_id");



CREATE INDEX "profiles_activo_idx" ON "public"."profiles" USING "btree" ("activo");



CREATE INDEX "profiles_divisiones_idx" ON "public"."profiles" USING "gin" ("divisiones");



CREATE UNIQUE INDEX "profiles_dni_unique" ON "public"."profiles" USING "btree" ("dni") WHERE ("dni" IS NOT NULL);



CREATE INDEX "profiles_rol_idx" ON "public"."profiles" USING "btree" ("rol");



CREATE INDEX "protocolo_alertas_protocolo_id_idx" ON "public"."protocolo_alertas" USING "btree" ("protocolo_id");



CREATE INDEX "protocolo_pasos_protocolo_id_idx" ON "public"."protocolo_pasos" USING "btree" ("protocolo_id");



CREATE INDEX "protocolos_grado_asociado_idx" ON "public"."protocolos" USING "btree" ("grado_asociado");



CREATE INDEX "push_tokens_usuario_id_idx" ON "public"."push_tokens" USING "btree" ("usuario_id");



CREATE INDEX "reconciliaciones_socios_ejecutado_en_idx" ON "public"."reconciliaciones_socios" USING "btree" ("ejecutado_en" DESC);



CREATE INDEX "recordatorio_eventos_envios_ejecutado_idx" ON "public"."recordatorio_eventos_envios" USING "btree" ("ejecutado_at" DESC);



CREATE INDEX "recordatorios_deuda_envios_ejecutado_at_idx" ON "public"."recordatorios_deuda_envios" USING "btree" ("ejecutado_at" DESC);



CREATE UNIQUE INDEX "recordatorios_deuda_envios_un_envio_por_mes" ON "public"."recordatorios_deuda_envios" USING "btree" ("mes") WHERE ("estado" = ANY (ARRAY['enviando'::"text", 'enviado'::"text"]));



CREATE INDEX "resultados_equipo_id_idx" ON "public"."resultados" USING "btree" ("equipo_id");



CREATE INDEX "resultados_evento_id_idx" ON "public"."resultados" USING "btree" ("evento_id");



CREATE INDEX "resultados_registrado_por_idx" ON "public"."resultados" USING "btree" ("registrado_por");



CREATE INDEX "socio_servicios_servicio_id_idx" ON "public"."socio_servicios" USING "btree" ("servicio_id");



CREATE INDEX "socio_servicios_socio_id_idx" ON "public"."socio_servicios" USING "btree" ("socio_id");



CREATE INDEX "socios_cabecera_id_idx" ON "public"."socios" USING "btree" ("cabecera_id");



CREATE INDEX "socios_categoria_id_idx" ON "public"."socios" USING "btree" ("categoria_id");



CREATE INDEX "socios_dni_idx" ON "public"."socios" USING "btree" ("dni");



CREATE INDEX "socios_dni_norm_idx" ON "public"."socios" USING "btree" ("public"."tenis_norm_dni"("dni"));



CREATE INDEX "socios_estado_idx" ON "public"."socios" USING "btree" ("estado");



CREATE INDEX "socios_numero_socio_idx" ON "public"."socios" USING "btree" ("numero_socio");



CREATE INDEX "socios_profile_id_idx" ON "public"."socios" USING "btree" ("profile_id");



CREATE INDEX "socios_semaforo_idx" ON "public"."socios" USING "btree" ("semaforo");



CREATE INDEX "solicitudes_baja_estado_created_at_idx" ON "public"."solicitudes_baja" USING "btree" ("estado", "created_at");



CREATE INDEX "solicitudes_baja_profile_id_created_at_idx" ON "public"."solicitudes_baja" USING "btree" ("profile_id", "created_at" DESC);



CREATE INDEX "solicitudes_baja_socio_id_idx" ON "public"."solicitudes_baja" USING "btree" ("socio_id");



CREATE UNIQUE INDEX "solicitudes_baja_una_pendiente_por_perfil" ON "public"."solicitudes_baja" USING "btree" ("profile_id") WHERE ("estado" = 'pendiente'::"text");



CREATE INDEX "tenis_avisos_gestores_pendientes_idx" ON "public"."tenis_avisos_gestores" USING "btree" ("created_at") WHERE (("enviado_at" IS NULL) AND ("descartado_at" IS NULL));



CREATE UNIQUE INDEX "tenis_avisos_jugadores_agregado_uq" ON "public"."tenis_avisos_jugadores" USING "btree" ("reserva_id", "socio_id") WHERE ("motivo" = 'agregado'::"text");



CREATE UNIQUE INDEX "tenis_avisos_jugadores_cambio_pendiente_uq" ON "public"."tenis_avisos_jugadores" USING "btree" ("reserva_id", "socio_id") WHERE (("motivo" = 'cambio'::"text") AND ("enviado_at" IS NULL) AND ("descartado_at" IS NULL));



CREATE INDEX "tenis_avisos_jugadores_pendientes_idx" ON "public"."tenis_avisos_jugadores" USING "btree" ("created_at") WHERE (("enviado_at" IS NULL) AND ("descartado_at" IS NULL));



CREATE INDEX "tenis_bloques_dia_idx" ON "public"."tenis_bloques" USING "btree" ("dia_semana") WHERE (("dia_semana" IS NOT NULL) AND "activo");



CREATE INDEX "tenis_bloques_fecha_idx" ON "public"."tenis_bloques" USING "btree" ("fecha") WHERE (("fecha" IS NOT NULL) AND "activo");



CREATE INDEX "tenis_cobros_ajustes_abiertos_idx" ON "public"."tenis_cobros_ajustes" USING "btree" ("created_at") WHERE ("resuelto_at" IS NULL);



CREATE UNIQUE INDEX "tenis_cobros_ajustes_cambio_abierto_uq" ON "public"."tenis_cobros_ajustes" USING "btree" ("reserva_id", COALESCE("socio_id", "invitado_id")) WHERE (("motivo" = 'cambio_turno'::"text") AND ("resuelto_at" IS NULL));



CREATE INDEX "tenis_cobros_ajustes_reserva_idx" ON "public"."tenis_cobros_ajustes" USING "btree" ("reserva_id");



CREATE INDEX "tenis_infracciones_invitado_idx" ON "public"."tenis_infracciones" USING "btree" ("invitado_id") WHERE ("invitado_id" IS NOT NULL);



CREATE INDEX "tenis_infracciones_socio_idx" ON "public"."tenis_infracciones" USING "btree" ("socio_id") WHERE ("socio_id" IS NOT NULL);



CREATE INDEX "tenis_invitados_intentos_clave_idx" ON "public"."tenis_invitados_intentos" USING "btree" ("clave", "created_at");



CREATE INDEX "tenis_jugadores_invitado_idx" ON "public"."tenis_reserva_jugadores" USING "btree" ("invitado_id") WHERE ("invitado_id" IS NOT NULL);



CREATE INDEX "tenis_jugadores_socio_idx" ON "public"."tenis_reserva_jugadores" USING "btree" ("socio_id") WHERE ("socio_id" IS NOT NULL);



CREATE UNIQUE INDEX "tenis_jugadores_titular_uq" ON "public"."tenis_reserva_jugadores" USING "btree" ("reserva_id") WHERE "es_titular";



CREATE INDEX "tenis_novedades_orden_idx" ON "public"."tenis_novedades" USING "btree" ("destacada" DESC, "created_at" DESC);



CREATE INDEX "tenis_reservas_inicio_idx" ON "public"."tenis_reservas" USING "btree" ("inicio");



CREATE INDEX "tenis_reservas_pendientes_idx" ON "public"."tenis_reservas" USING "btree" ("estado") WHERE ("estado" = ANY (ARRAY['pendiente_confirmacion'::"text", 'pendiente_comprobante'::"text", 'confirmada'::"text"]));



CREATE INDEX "tenis_reservas_titular_inv_idx" ON "public"."tenis_reservas" USING "btree" ("titular_invitado_id", "inicio") WHERE ("titular_invitado_id" IS NOT NULL);



CREATE INDEX "tenis_reservas_titular_socio_idx" ON "public"."tenis_reservas" USING "btree" ("titular_socio_id", "inicio") WHERE ("titular_socio_id" IS NOT NULL);



CREATE UNIQUE INDEX "tenis_reservas_token_uq" ON "public"."tenis_reservas" USING "btree" ("confirmacion_token_hash") WHERE ("confirmacion_token_hash" IS NOT NULL);



CREATE INDEX "tenis_suspensiones_invitado_idx" ON "public"."tenis_suspensiones" USING "btree" ("invitado_id") WHERE ("invitado_id" IS NOT NULL);



CREATE INDEX "tenis_suspensiones_socio_idx" ON "public"."tenis_suspensiones" USING "btree" ("socio_id") WHERE ("socio_id" IS NOT NULL);



CREATE INDEX "terminos_aceptaciones_profile_id_idx" ON "public"."terminos_aceptaciones" USING "btree" ("profile_id");



CREATE UNIQUE INDEX "terminos_versiones_una_activa" ON "public"."terminos_versiones" USING "btree" ("activo") WHERE "activo";



CREATE INDEX "tutor_verificaciones_socio_email_idx" ON "public"."tutor_verificaciones" USING "btree" ("socio_id", "email", "created_at" DESC);



CREATE INDEX "tutores_menores_socio_id_idx" ON "public"."tutores_menores" USING "btree" ("socio_id");



CREATE OR REPLACE TRIGGER "asistencias_updated_at" BEFORE UPDATE ON "public"."asistencias" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "beneficios_updated_at" BEFORE UPDATE ON "public"."beneficios" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "categorias_socio_log_precio" BEFORE UPDATE ON "public"."categorias_socio" FOR EACH ROW EXECUTE FUNCTION "public"."log_categoria_precio_anterior"();



CREATE OR REPLACE TRIGGER "categorias_socio_updated_at" BEFORE UPDATE ON "public"."categorias_socio" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "cobranzas_updated_at" BEFORE UPDATE ON "public"."cobranzas" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "cuotas_updated_at" BEFORE UPDATE ON "public"."cuotas" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "eventos_financieros_updated_at" BEFORE UPDATE ON "public"."eventos_financieros" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "eventos_rearmar_recordatorio" BEFORE UPDATE ON "public"."eventos" FOR EACH ROW EXECUTE FUNCTION "public"."eventos_rearmar_recordatorio"();



CREATE OR REPLACE TRIGGER "eventos_updated_at" BEFORE UPDATE ON "public"."eventos" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "gimnasio_config_faltas_desde" BEFORE INSERT OR UPDATE ON "public"."gimnasio_config" FOR EACH ROW EXECUTE FUNCTION "public"."gimnasio_config_faltas_desde"();



CREATE OR REPLACE TRIGGER "gimnasio_config_updated_at" BEFORE UPDATE ON "public"."gimnasio_config" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "gimnasio_franjas_excepciones_updated_at" BEFORE UPDATE ON "public"."gimnasio_franjas_excepciones" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "gimnasio_franjas_updated_at" BEFORE UPDATE ON "public"."gimnasio_franjas" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "gimnasio_reservas_updated_at" BEFORE UPDATE ON "public"."gimnasio_reservas" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "gimnasio_turnos_fijos_updated_at" BEFORE UPDATE ON "public"."gimnasio_turnos_fijos" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "guard_cuotas_update" BEFORE UPDATE ON "public"."cuotas" FOR EACH ROW EXECUTE FUNCTION "public"."guard_cuota_update"();



CREATE OR REPLACE TRIGGER "guard_eventos_financieros_update" BEFORE UPDATE ON "public"."eventos_financieros" FOR EACH ROW EXECUTE FUNCTION "public"."guard_evento_financiero_update"();



CREATE OR REPLACE TRIGGER "guard_profiles_role_update" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."guard_profile_role_update"();



CREATE OR REPLACE TRIGGER "guard_socios_nombre_padron_update" BEFORE UPDATE OF "nombre_padron" ON "public"."socios" FOR EACH ROW EXECUTE FUNCTION "public"."guard_socio_nombre_padron_update"();



CREATE OR REPLACE TRIGGER "guard_socios_sexo_update" BEFORE UPDATE OF "sexo" ON "public"."socios" FOR EACH ROW EXECUTE FUNCTION "public"."guard_socio_sexo_update"();



CREATE OR REPLACE TRIGGER "guard_socios_update" BEFORE UPDATE ON "public"."socios" FOR EACH ROW EXECUTE FUNCTION "public"."guard_socio_update"();



CREATE OR REPLACE TRIGGER "impedir_borrar_profile_de_socio" BEFORE DELETE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."impedir_borrar_profile_de_socio"();



CREATE OR REPLACE TRIGGER "jugadores_updated_at" BEFORE UPDATE ON "public"."jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "lesiones_updated_at" BEFORE UPDATE ON "public"."lesiones" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "mesas_de_partido_updated_at" BEFORE UPDATE ON "public"."mesas_de_partido" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "noticias_proteger_notificada_at" BEFORE INSERT OR UPDATE ON "public"."noticias" FOR EACH ROW EXECUTE FUNCTION "public"."noticias_proteger_notificada_at"();



CREATE OR REPLACE TRIGGER "noticias_updated_at" BEFORE UPDATE ON "public"."noticias" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "pagos_socios_updated_at" BEFORE UPDATE ON "public"."pagos_socios" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "pedidos_updated_at" BEFORE UPDATE ON "public"."pedidos" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "profiles_updated_at" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "protocolos_updated_at" BEFORE UPDATE ON "public"."protocolos" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "push_tokens_updated_at" BEFORE UPDATE ON "public"."push_tokens" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "resultados_updated_at" BEFORE UPDATE ON "public"."resultados" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "socios_updated_at" BEFORE UPDATE ON "public"."socios" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "sync_eventos_financieros_division" AFTER INSERT ON "public"."eventos_financieros" FOR EACH ROW EXECUTE FUNCTION "public"."sync_evento_financiero_division"();



CREATE OR REPLACE TRIGGER "tenis_avisos_gestores_cancelada" AFTER UPDATE OF "estado" ON "public"."tenis_reservas" FOR EACH ROW WHEN ((("new"."estado" = 'cancelada'::"text") AND ("old"."estado" IS DISTINCT FROM 'cancelada'::"text"))) EXECUTE FUNCTION "public"."tenis_avisos_gestores_tg_cancelada"();



CREATE OR REPLACE TRIGGER "tenis_avisos_jugadores_cambio" AFTER UPDATE OF "inicio", "cancha_id", "modalidad" ON "public"."tenis_reservas" FOR EACH ROW WHEN ((("old"."inicio" IS DISTINCT FROM "new"."inicio") OR ("old"."cancha_id" IS DISTINCT FROM "new"."cancha_id") OR ("old"."modalidad" IS DISTINCT FROM "new"."modalidad"))) EXECUTE FUNCTION "public"."tenis_avisos_jugadores_tg_cambio"();



CREATE OR REPLACE TRIGGER "tenis_avisos_jugadores_confirmada" AFTER UPDATE OF "estado" ON "public"."tenis_reservas" FOR EACH ROW WHEN ((("old"."estado" = 'pendiente_confirmacion'::"text") AND ("new"."estado" = ANY (ARRAY['pendiente_comprobante'::"text", 'confirmada'::"text"])))) EXECUTE FUNCTION "public"."tenis_avisos_jugadores_tg_confirmada"();



CREATE OR REPLACE TRIGGER "tenis_avisos_jugadores_delete" AFTER DELETE ON "public"."tenis_reserva_jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_avisos_jugadores_tg_delete"();



CREATE OR REPLACE TRIGGER "tenis_avisos_jugadores_insert" AFTER INSERT ON "public"."tenis_reserva_jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_avisos_jugadores_tg_insert"();



CREATE OR REPLACE TRIGGER "tenis_cobros_ajustes_jugador_quitado" AFTER DELETE ON "public"."tenis_reserva_jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_cobros_ajustes_tg_jugador_quitado"();



CREATE OR REPLACE TRIGGER "tenis_config_updated_at" BEFORE UPDATE ON "public"."tenis_config" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "tenis_historial_jugadores" AFTER INSERT OR DELETE OR UPDATE ON "public"."tenis_reserva_jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_historial_tg_jugador"();



CREATE OR REPLACE TRIGGER "tenis_historial_reserva" AFTER INSERT OR UPDATE ON "public"."tenis_reservas" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_historial_tg_reserva"();



CREATE OR REPLACE TRIGGER "tenis_horarios_updated_at" BEFORE UPDATE ON "public"."tenis_horarios" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "tenis_invitados_updated_at" BEFORE UPDATE ON "public"."tenis_invitados" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "tenis_jugadores_monto_cobrado" BEFORE INSERT OR UPDATE ON "public"."tenis_reserva_jugadores" FOR EACH ROW EXECUTE FUNCTION "public"."tenis_jugadores_tg_monto_cobrado"();



CREATE OR REPLACE TRIGGER "tenis_reservas_cancelacion" BEFORE UPDATE OF "estado" ON "public"."tenis_reservas" FOR EACH ROW WHEN ((("new"."estado" = 'cancelada'::"text") AND ("old"."estado" IS DISTINCT FROM 'cancelada'::"text"))) EXECUTE FUNCTION "public"."tenis_cancelacion_tg"();



CREATE OR REPLACE TRIGGER "trg_socio_servicios_asignar_division" AFTER INSERT ON "public"."socio_servicios" FOR EACH ROW EXECUTE FUNCTION "public"."trg_socio_servicios_asignar_division"();



CREATE OR REPLACE TRIGGER "trg_socios_asignar_division" AFTER UPDATE OF "sexo", "fecha_nacimiento" ON "public"."socios" FOR EACH ROW WHEN ((("new"."sexo" IS DISTINCT FROM "old"."sexo") OR ("new"."fecha_nacimiento" IS DISTINCT FROM "old"."fecha_nacimiento"))) EXECUTE FUNCTION "public"."trg_socios_asignar_division"();



CREATE OR REPLACE TRIGGER "trg_sync_profile_dni" AFTER INSERT OR UPDATE OF "dni" ON "public"."socios" FOR EACH ROW EXECUTE FUNCTION "public"."sync_profile_dni"();



ALTER TABLE ONLY "public"."accesos"
    ADD CONSTRAINT "accesos_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_evento_id_fkey" FOREIGN KEY ("evento_id") REFERENCES "public"."eventos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_jugador_id_fkey" FOREIGN KEY ("jugador_id") REFERENCES "public"."jugadores"("id");



ALTER TABLE ONLY "public"."asistencias"
    ADD CONSTRAINT "asistencias_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."categorias_socio_historial"
    ADD CONSTRAINT "categorias_socio_historial_categoria_id_fkey" FOREIGN KEY ("categoria_id") REFERENCES "public"."categorias_socio"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."cobranzas"
    ADD CONSTRAINT "cobranzas_evento_financiero_id_fkey" FOREIGN KEY ("evento_financiero_id") REFERENCES "public"."eventos_financieros"("id");



ALTER TABLE ONLY "public"."cobranzas"
    ADD CONSTRAINT "cobranzas_jugador_id_fkey" FOREIGN KEY ("jugador_id") REFERENCES "public"."jugadores"("id");



ALTER TABLE ONLY "public"."cobranzas"
    ADD CONSTRAINT "cobranzas_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."comprobantes_deuda"
    ADD CONSTRAINT "comprobantes_deuda_importacion_id_fkey" FOREIGN KEY ("importacion_id") REFERENCES "public"."importaciones_deuda"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."comprobantes_deuda"
    ADD CONSTRAINT "comprobantes_deuda_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id");



ALTER TABLE ONLY "public"."cuotas"
    ADD CONSTRAINT "cuotas_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."divisiones"
    ADD CONSTRAINT "divisiones_siguiente_division_id_fkey" FOREIGN KEY ("siguiente_division_id") REFERENCES "public"."divisiones"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."documentos_fichaje"
    ADD CONSTRAINT "documentos_fichaje_fichaje_id_fkey" FOREIGN KEY ("fichaje_id") REFERENCES "public"."fichajes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."egresos_evento"
    ADD CONSTRAINT "egresos_evento_evento_financiero_id_fkey" FOREIGN KEY ("evento_financiero_id") REFERENCES "public"."eventos_financieros"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."egresos_evento"
    ADD CONSTRAINT "egresos_evento_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."equipos"
    ADD CONSTRAINT "equipos_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."equipos"
    ADD CONSTRAINT "equipos_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."eventos"
    ADD CONSTRAINT "eventos_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."eventos"
    ADD CONSTRAINT "eventos_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."eventos_financieros"
    ADD CONSTRAINT "eventos_financieros_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."eventos_financieros"
    ADD CONSTRAINT "eventos_financieros_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."eventos_financieros_divisiones"
    ADD CONSTRAINT "eventos_financieros_divisiones_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."eventos_financieros_divisiones"
    ADD CONSTRAINT "eventos_financieros_divisiones_evento_financiero_id_fkey" FOREIGN KEY ("evento_financiero_id") REFERENCES "public"."eventos_financieros"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."eventos_financieros"
    ADD CONSTRAINT "eventos_financieros_evento_id_fkey" FOREIGN KEY ("evento_id") REFERENCES "public"."eventos"("id");



ALTER TABLE ONLY "public"."fechas_debito_automatico"
    ADD CONSTRAINT "fechas_debito_automatico_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."fichajes"
    ADD CONSTRAINT "fichajes_jugador_id_fkey" FOREIGN KEY ("jugador_id") REFERENCES "public"."jugadores"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."fichajes"
    ADD CONSTRAINT "fichajes_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."gimnasio_faltas_eventos"
    ADD CONSTRAINT "gimnasio_faltas_eventos_franja_id_fkey" FOREIGN KEY ("franja_id") REFERENCES "public"."gimnasio_franjas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_faltas_eventos"
    ADD CONSTRAINT "gimnasio_faltas_eventos_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_franjas_excepciones"
    ADD CONSTRAINT "gimnasio_franjas_excepciones_franja_id_fkey" FOREIGN KEY ("franja_id") REFERENCES "public"."gimnasio_franjas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_reservas"
    ADD CONSTRAINT "gimnasio_reservas_franja_id_fkey" FOREIGN KEY ("franja_id") REFERENCES "public"."gimnasio_franjas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_reservas"
    ADD CONSTRAINT "gimnasio_reservas_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_reservas"
    ADD CONSTRAINT "gimnasio_reservas_turno_fijo_id_fkey" FOREIGN KEY ("turno_fijo_id") REFERENCES "public"."gimnasio_turnos_fijos"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."gimnasio_turnos_fijos"
    ADD CONSTRAINT "gimnasio_turnos_fijos_franja_id_fkey" FOREIGN KEY ("franja_id") REFERENCES "public"."gimnasio_franjas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."gimnasio_turnos_fijos"
    ADD CONSTRAINT "gimnasio_turnos_fijos_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."importaciones_deuda"
    ADD CONSTRAINT "importaciones_deuda_importado_por_fkey" FOREIGN KEY ("importado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."importaciones_servicios"
    ADD CONSTRAINT "importaciones_servicios_importado_por_fkey" FOREIGN KEY ("importado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."importaciones_socios"
    ADD CONSTRAINT "importaciones_socios_importado_por_fkey" FOREIGN KEY ("importado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."items_pedido"
    ADD CONSTRAINT "items_pedido_pedido_id_fkey" FOREIGN KEY ("pedido_id") REFERENCES "public"."pedidos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."jugadores"
    ADD CONSTRAINT "jugadores_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."jugadores"
    ADD CONSTRAINT "jugadores_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id");



ALTER TABLE ONLY "public"."lesiones"
    ADD CONSTRAINT "lesiones_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id");



ALTER TABLE ONLY "public"."lesiones"
    ADD CONSTRAINT "lesiones_jugador_id_fkey" FOREIGN KEY ("jugador_id") REFERENCES "public"."jugadores"("id");



ALTER TABLE ONLY "public"."lesiones"
    ADD CONSTRAINT "lesiones_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."mesa_jugadores"
    ADD CONSTRAINT "mesa_jugadores_jugador_id_fkey" FOREIGN KEY ("jugador_id") REFERENCES "public"."jugadores"("id");



ALTER TABLE ONLY "public"."mesa_jugadores"
    ADD CONSTRAINT "mesa_jugadores_mesa_id_fkey" FOREIGN KEY ("mesa_id") REFERENCES "public"."mesas_de_partido"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."mesas_de_partido"
    ADD CONSTRAINT "mesas_de_partido_equipo_id_fkey" FOREIGN KEY ("equipo_id") REFERENCES "public"."equipos"("id");



ALTER TABLE ONLY "public"."mesas_de_partido"
    ADD CONSTRAINT "mesas_de_partido_evento_id_fkey" FOREIGN KEY ("evento_id") REFERENCES "public"."eventos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."noticias"
    ADD CONSTRAINT "noticias_autor_id_fkey" FOREIGN KEY ("autor_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."noticias"
    ADD CONSTRAINT "noticias_division_id_fkey" FOREIGN KEY ("division_id") REFERENCES "public"."divisiones"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."notificaciones_destinatarios"
    ADD CONSTRAINT "notificaciones_destinatarios_notificacion_id_fkey" FOREIGN KEY ("notificacion_id") REFERENCES "public"."notificaciones"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notificaciones_destinatarios"
    ADD CONSTRAINT "notificaciones_destinatarios_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notificaciones"
    ADD CONSTRAINT "notificaciones_origen_usuario_id_fkey" FOREIGN KEY ("origen_usuario_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."pagos_socios"
    ADD CONSTRAINT "pagos_socios_cuota_id_fkey" FOREIGN KEY ("cuota_id") REFERENCES "public"."cuotas"("id");



ALTER TABLE ONLY "public"."pagos_socios"
    ADD CONSTRAINT "pagos_socios_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."pagos_socios"
    ADD CONSTRAINT "pagos_socios_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."pedidos"
    ADD CONSTRAINT "pedidos_evento_financiero_id_fkey" FOREIGN KEY ("evento_financiero_id") REFERENCES "public"."eventos_financieros"("id");



ALTER TABLE ONLY "public"."pedidos"
    ADD CONSTRAINT "pedidos_manager_id_fkey" FOREIGN KEY ("manager_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."protocolo_alertas"
    ADD CONSTRAINT "protocolo_alertas_protocolo_id_fkey" FOREIGN KEY ("protocolo_id") REFERENCES "public"."protocolos_lesion"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."protocolo_pasos"
    ADD CONSTRAINT "protocolo_pasos_protocolo_id_fkey" FOREIGN KEY ("protocolo_id") REFERENCES "public"."protocolos_lesion"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."protocolos"
    ADD CONSTRAINT "protocolos_subido_por_fkey" FOREIGN KEY ("subido_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."push_tokens"
    ADD CONSTRAINT "push_tokens_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reconciliaciones_socios"
    ADD CONSTRAINT "reconciliaciones_socios_ejecutado_por_fkey" FOREIGN KEY ("ejecutado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."resultados"
    ADD CONSTRAINT "resultados_equipo_id_fkey" FOREIGN KEY ("equipo_id") REFERENCES "public"."equipos"("id");



ALTER TABLE ONLY "public"."resultados"
    ADD CONSTRAINT "resultados_evento_id_fkey" FOREIGN KEY ("evento_id") REFERENCES "public"."eventos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."resultados"
    ADD CONSTRAINT "resultados_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."socio_servicios"
    ADD CONSTRAINT "socio_servicios_servicio_id_fkey" FOREIGN KEY ("servicio_id") REFERENCES "public"."servicios_opcionales"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."socio_servicios"
    ADD CONSTRAINT "socio_servicios_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_cabecera_id_fkey" FOREIGN KEY ("cabecera_id") REFERENCES "public"."socios"("id");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_categoria_id_fkey" FOREIGN KEY ("categoria_id") REFERENCES "public"."categorias_socio"("id");



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."socios_secrets"
    ADD CONSTRAINT "socios_secrets_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."socios"
    ADD CONSTRAINT "socios_ultima_importacion_id_fkey" FOREIGN KEY ("ultima_importacion_id") REFERENCES "public"."importaciones_socios"("id");



ALTER TABLE ONLY "public"."solicitudes_baja"
    ADD CONSTRAINT "solicitudes_baja_procesada_por_fkey" FOREIGN KEY ("procesada_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."solicitudes_baja"
    ADD CONSTRAINT "solicitudes_baja_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."solicitudes_baja"
    ADD CONSTRAINT "solicitudes_baja_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id");



ALTER TABLE ONLY "public"."tenis_avisos_gestores"
    ADD CONSTRAINT "tenis_avisos_gestores_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_avisos_gestores"
    ADD CONSTRAINT "tenis_avisos_gestores_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_avisos_jugadores"
    ADD CONSTRAINT "tenis_avisos_jugadores_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_avisos_jugadores"
    ADD CONSTRAINT "tenis_avisos_jugadores_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_bloques"
    ADD CONSTRAINT "tenis_bloques_cancha_id_fkey" FOREIGN KEY ("cancha_id") REFERENCES "public"."tenis_canchas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_bloques"
    ADD CONSTRAINT "tenis_bloques_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_invitado_id_fkey" FOREIGN KEY ("invitado_id") REFERENCES "public"."tenis_invitados"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_resuelto_por_fkey" FOREIGN KEY ("resuelto_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_cobros_ajustes"
    ADD CONSTRAINT "tenis_cobros_ajustes_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_config"
    ADD CONSTRAINT "tenis_config_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_horarios"
    ADD CONSTRAINT "tenis_horarios_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_infracciones"
    ADD CONSTRAINT "tenis_infracciones_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_infracciones"
    ADD CONSTRAINT "tenis_infracciones_invitado_id_fkey" FOREIGN KEY ("invitado_id") REFERENCES "public"."tenis_invitados"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_infracciones"
    ADD CONSTRAINT "tenis_infracciones_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_infracciones"
    ADD CONSTRAINT "tenis_infracciones_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_novedades"
    ADD CONSTRAINT "tenis_novedades_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_cargo_no_show_cobrado_por_fkey" FOREIGN KEY ("cargo_no_show_cobrado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_check_in_por_fkey" FOREIGN KEY ("check_in_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_cobrado_por_fkey" FOREIGN KEY ("cobrado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_invitado_id_fkey" FOREIGN KEY ("invitado_id") REFERENCES "public"."tenis_invitados"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_reserva_jugadores"
    ADD CONSTRAINT "tenis_reserva_jugadores_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_cancelada_por_fkey" FOREIGN KEY ("cancelada_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_cancha_id_fkey" FOREIGN KEY ("cancha_id") REFERENCES "public"."tenis_canchas"("id");



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reservas_historial"
    ADD CONSTRAINT "tenis_reservas_historial_hecho_por_fkey" FOREIGN KEY ("hecho_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_reservas_historial"
    ADD CONSTRAINT "tenis_reservas_historial_reserva_id_fkey" FOREIGN KEY ("reserva_id") REFERENCES "public"."tenis_reservas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_titular_invitado_id_fkey" FOREIGN KEY ("titular_invitado_id") REFERENCES "public"."tenis_invitados"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_reservas"
    ADD CONSTRAINT "tenis_reservas_titular_socio_id_fkey" FOREIGN KEY ("titular_socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_suspensiones"
    ADD CONSTRAINT "tenis_suspensiones_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_suspensiones"
    ADD CONSTRAINT "tenis_suspensiones_invitado_id_fkey" FOREIGN KEY ("invitado_id") REFERENCES "public"."tenis_invitados"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tenis_suspensiones"
    ADD CONSTRAINT "tenis_suspensiones_levantada_por_fkey" FOREIGN KEY ("levantada_por") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tenis_suspensiones"
    ADD CONSTRAINT "tenis_suspensiones_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."terminos_aceptaciones"
    ADD CONSTRAINT "terminos_aceptaciones_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."terminos_aceptaciones"
    ADD CONSTRAINT "terminos_aceptaciones_version_id_fkey" FOREIGN KEY ("version_id") REFERENCES "public"."terminos_versiones"("id");



ALTER TABLE ONLY "public"."terminos_versiones"
    ADD CONSTRAINT "terminos_versiones_publicado_por_fkey" FOREIGN KEY ("publicado_por") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."tutor_verificaciones"
    ADD CONSTRAINT "tutor_verificaciones_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tutores_menores"
    ADD CONSTRAINT "tutores_menores_socio_id_fkey" FOREIGN KEY ("socio_id") REFERENCES "public"."socios"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tutores_menores"
    ADD CONSTRAINT "tutores_menores_tutor_profile_id_fkey" FOREIGN KEY ("tutor_profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE "public"."accesos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "admin_subcomision_select_accesos" ON "public"."accesos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text"])));



ALTER TABLE "public"."asistencias" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "asistencias_delete_admin" ON "public"."asistencias" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "asistencias_delete_subcomision" ON "public"."asistencias" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "asistencias"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "asistencias_insert_admin" ON "public"."asistencias" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "asistencias_insert_colaborador" ON "public"."asistencias" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division") AND ("division_id" = ( SELECT "e"."division_id"
   FROM "public"."eventos" "e"
  WHERE ("e"."id" = "asistencias"."evento_id")))));



CREATE POLICY "asistencias_insert_entrenador" ON "public"."asistencias" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "asistencias_select_admin" ON "public"."asistencias" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "asistencias_select_colaborador" ON "public"."asistencias" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "asistencias_select_division" ON "public"."asistencias" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "asistencias_select_subcomision" ON "public"."asistencias" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "asistencias"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "asistencias_update_admin" ON "public"."asistencias" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "asistencias_update_colaborador" ON "public"."asistencias" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division"))) WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division") AND ("division_id" = ( SELECT "e"."division_id"
   FROM "public"."eventos" "e"
  WHERE ("e"."id" = "asistencias"."evento_id")))));



CREATE POLICY "asistencias_update_entrenador" ON "public"."asistencias" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"("asistencias"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "authenticated_select_importaciones" ON "public"."importaciones_deuda" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."beneficios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "beneficios_delete_admin" ON "public"."beneficios" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "beneficios_delete_rol_beneficios" ON "public"."beneficios" FOR DELETE TO "authenticated" USING (( SELECT "public"."tiene_rol_beneficios"() AS "tiene_rol_beneficios"));



CREATE POLICY "beneficios_insert_admin" ON "public"."beneficios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "beneficios_insert_rol_beneficios" ON "public"."beneficios" FOR INSERT TO "authenticated" WITH CHECK (( SELECT "public"."tiene_rol_beneficios"() AS "tiene_rol_beneficios"));



CREATE POLICY "beneficios_select_admin" ON "public"."beneficios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "beneficios_select_rol_beneficios" ON "public"."beneficios" FOR SELECT TO "authenticated" USING (( SELECT "public"."tiene_rol_beneficios"() AS "tiene_rol_beneficios"));



CREATE POLICY "beneficios_select_socio" ON "public"."beneficios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['socio'::"text", 'tutor'::"text"])) AND "activo" AND (("vigente_desde" IS NULL) OR ("vigente_desde" <= (("now"() AT TIME ZONE 'America/Argentina/Buenos_Aires'::"text"))::"date")) AND (("vigente_hasta" IS NULL) OR ("vigente_hasta" >= (("now"() AT TIME ZONE 'America/Argentina/Buenos_Aires'::"text"))::"date"))));



CREATE POLICY "beneficios_update_admin" ON "public"."beneficios" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "beneficios_update_rol_beneficios" ON "public"."beneficios" FOR UPDATE TO "authenticated" USING (( SELECT "public"."tiene_rol_beneficios"() AS "tiene_rol_beneficios")) WITH CHECK (( SELECT "public"."tiene_rol_beneficios"() AS "tiene_rol_beneficios"));



ALTER TABLE "public"."categorias_socio" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "categorias_socio_delete_staff" ON "public"."categorias_socio" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



ALTER TABLE "public"."categorias_socio_historial" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "categorias_socio_insert_staff" ON "public"."categorias_socio" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "categorias_socio_select_all" ON "public"."categorias_socio" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "categorias_socio_update_staff" ON "public"."categorias_socio" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



ALTER TABLE "public"."cobranzas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cobranzas_delete_admin" ON "public"."cobranzas" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "cobranzas_delete_subcomision" ON "public"."cobranzas" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."cobranza_permitida_subcomision"("evento_financiero_id", "jugador_id", true)));



CREATE POLICY "cobranzas_insert_admin" ON "public"."cobranzas" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "cobranzas_insert_manager" ON "public"."cobranzas" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("registrado_por" = ( SELECT "auth"."uid"() AS "uid")) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "cobranzas"."jugador_id"))) AS "tiene_acceso_division") AND "public"."jugador_en_evento_financiero"("evento_financiero_id", "jugador_id") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "cobranzas"."evento_financiero_id") AND ("ef"."estado" = 'activo'::"text"))))));



CREATE POLICY "cobranzas_insert_subcomision" ON "public"."cobranzas" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ("registrado_por" = ( SELECT "auth"."uid"() AS "uid")) AND "public"."cobranza_permitida_subcomision"("evento_financiero_id", "jugador_id", true)));



CREATE POLICY "cobranzas_select_admin" ON "public"."cobranzas" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "cobranzas_select_division" ON "public"."cobranzas" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "cobranzas"."jugador_id"))) AS "tiene_acceso_division")));



CREATE POLICY "cobranzas_select_subcomision" ON "public"."cobranzas" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."cobranza_permitida_subcomision"("evento_financiero_id", "jugador_id", false)));



CREATE POLICY "cobranzas_update_admin" ON "public"."cobranzas" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "cobranzas_update_manager" ON "public"."cobranzas" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "cobranzas"."jugador_id"))) AS "tiene_acceso_division") AND "public"."jugador_en_evento_financiero"("evento_financiero_id", "jugador_id") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "cobranzas"."evento_financiero_id") AND ("ef"."estado" = 'activo'::"text")))))) WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "cobranzas"."jugador_id"))) AS "tiene_acceso_division") AND "public"."jugador_en_evento_financiero"("evento_financiero_id", "jugador_id") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "cobranzas"."evento_financiero_id") AND ("ef"."estado" = 'activo'::"text"))))));



CREATE POLICY "cobranzas_update_subcomision" ON "public"."cobranzas" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."cobranza_permitida_subcomision"("evento_financiero_id", "jugador_id", true)));



ALTER TABLE "public"."comprobantes_deuda" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "comprobantes_deuda_select_tutor" ON "public"."comprobantes_deuda" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("socio_id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))));



ALTER TABLE "public"."cuotas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuotas_insert_staff" ON "public"."cuotas" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "cuotas_select_own" ON "public"."cuotas" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text") AND (( SELECT "public"."get_socio_id"() AS "get_socio_id") = "socio_id")));



CREATE POLICY "cuotas_select_staff" ON "public"."cuotas" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "cuotas_select_tutor" ON "public"."cuotas" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("socio_id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))));



CREATE POLICY "cuotas_update_own_comprobante" ON "public"."cuotas" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_socio_id"() AS "get_socio_id") = "socio_id")) WITH CHECK ((( SELECT "public"."get_socio_id"() AS "get_socio_id") = "socio_id"));



CREATE POLICY "cuotas_update_staff" ON "public"."cuotas" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



ALTER TABLE "public"."division_automatica_config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."divisiones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "divisiones_delete" ON "public"."divisiones" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"("divisiones"."deporte") AS "tiene_acceso_deporte")));



CREATE POLICY "divisiones_delete_admin" ON "public"."divisiones" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "divisiones_insert_admin" ON "public"."divisiones" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "divisiones_select" ON "public"."divisiones" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") <> 'subcomision'::"text") OR ( SELECT "public"."tiene_acceso_deporte"("divisiones"."deporte") AS "tiene_acceso_deporte")));



CREATE POLICY "divisiones_update_admin" ON "public"."divisiones" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



ALTER TABLE "public"."documentos_fichaje" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "documentos_fichaje_delete_admin" ON "public"."documentos_fichaje" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "documentos_fichaje_delete_manager" ON "public"."documentos_fichaje" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "j"."division_id"
           FROM ("public"."fichajes" "f"
             JOIN "public"."jugadores" "j" ON (("j"."id" = "f"."jugador_id")))
          WHERE ("f"."id" = "documentos_fichaje"."fichaje_id"))) AS "tiene_acceso_division")));



CREATE POLICY "documentos_fichaje_delete_subcomision" ON "public"."documentos_fichaje" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM (("public"."fichajes" "f"
             JOIN "public"."jugadores" "j" ON (("j"."id" = "f"."jugador_id")))
             JOIN "public"."divisiones" "d" ON (("d"."id" = "j"."division_id")))
          WHERE ("f"."id" = "documentos_fichaje"."fichaje_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "documentos_fichaje_insert_admin" ON "public"."documentos_fichaje" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "documentos_fichaje_insert_manager" ON "public"."documentos_fichaje" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "j"."division_id"
           FROM ("public"."fichajes" "f"
             JOIN "public"."jugadores" "j" ON (("j"."id" = "f"."jugador_id")))
          WHERE ("f"."id" = "documentos_fichaje"."fichaje_id"))) AS "tiene_acceso_division")));



CREATE POLICY "documentos_fichaje_select_admin" ON "public"."documentos_fichaje" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "documentos_fichaje_select_division" ON "public"."documentos_fichaje" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "j"."division_id"
           FROM ("public"."fichajes" "f"
             JOIN "public"."jugadores" "j" ON (("j"."id" = "f"."jugador_id")))
          WHERE ("f"."id" = "documentos_fichaje"."fichaje_id"))) AS "tiene_acceso_division")));



CREATE POLICY "documentos_fichaje_select_subcomision" ON "public"."documentos_fichaje" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM (("public"."fichajes" "f"
             JOIN "public"."jugadores" "j" ON (("j"."id" = "f"."jugador_id")))
             JOIN "public"."divisiones" "d" ON (("d"."id" = "j"."division_id")))
          WHERE ("f"."id" = "documentos_fichaje"."fichaje_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "documentos_fichaje_update_admin" ON "public"."documentos_fichaje" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



ALTER TABLE "public"."egresos_evento" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "egresos_evento_all_admin" ON "public"."egresos_evento" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "egresos_evento_delete_manager" ON "public"."egresos_evento" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND "public"."egreso_evento_editable_por_manager"("evento_financiero_id")));



CREATE POLICY "egresos_evento_delete_subcomision" ON "public"."egresos_evento" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."egreso_evento_editable_por_subcomision"("evento_financiero_id")));



CREATE POLICY "egresos_evento_insert_manager" ON "public"."egresos_evento" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("registrado_por" = ( SELECT "auth"."uid"() AS "uid")) AND "public"."egreso_evento_editable_por_manager"("evento_financiero_id")));



CREATE POLICY "egresos_evento_insert_subcomision" ON "public"."egresos_evento" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ("registrado_por" = ( SELECT "auth"."uid"() AS "uid")) AND "public"."egreso_evento_editable_por_subcomision"("evento_financiero_id")));



CREATE POLICY "egresos_evento_select" ON "public"."egresos_evento" FOR SELECT TO "authenticated" USING ((((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."evento_financiero_visible_subcomision"("evento_financiero_id")) OR ((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE ("ef"."id" = "egresos_evento"."evento_financiero_id"))))));



ALTER TABLE "public"."equipos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "equipos_delete_entrenador" ON "public"."equipos" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"("equipos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "equipos_delete_subcomision_admin" ON "public"."equipos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "equipos_insert_entrenador" ON "public"."equipos" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"("equipos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "equipos_insert_subcomision_admin" ON "public"."equipos" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "equipos_select_division" ON "public"."equipos" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"("equipos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "equipos_select_subcomision_admin" ON "public"."equipos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "equipos_update_entrenador" ON "public"."equipos" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"("equipos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "equipos_update_subcomision_admin" ON "public"."equipos" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['subcomision'::"text", 'admin'::"text"])));



ALTER TABLE "public"."eventos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "eventos_delete_admin" ON "public"."eventos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_delete_subcomision" ON "public"."eventos" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos"."division_id"))) AS "tiene_acceso_deporte")));



ALTER TABLE "public"."eventos_financieros" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "eventos_financieros_delete_admin" ON "public"."eventos_financieros" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_financieros_delete_subcomision" ON "public"."eventos_financieros" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."evento_financiero_visible_subcomision"("id")));



ALTER TABLE "public"."eventos_financieros_divisiones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "eventos_financieros_divisiones_all_admin" ON "public"."eventos_financieros_divisiones" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_financieros_divisiones_insert_coordinador" ON "public"."eventos_financieros_divisiones" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'coordinador'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "eventos_financieros_divisiones"."evento_financiero_id") AND ("ef"."tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"]))))) AND ( SELECT "public"."tiene_acceso_division"("eventos_financieros_divisiones"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_financieros_divisiones_insert_manager" ON "public"."eventos_financieros_divisiones" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "eventos_financieros_divisiones"."evento_financiero_id") AND ("ef"."tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"])) AND ("ef"."estado" = 'activo'::"text") AND ("ef"."creado_por" = ( SELECT "auth"."uid"() AS "uid"))))) AND (( SELECT "divisiones"."deporte"
   FROM "public"."divisiones"
  WHERE ("divisiones"."id" = "eventos_financieros_divisiones"."division_id")) = ANY (( SELECT "public"."deportes_del_usuario"() AS "deportes_del_usuario")::"text"[]))));



CREATE POLICY "eventos_financieros_divisiones_insert_subcomision" ON "public"."eventos_financieros_divisiones" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE (("ef"."id" = "eventos_financieros_divisiones"."evento_financiero_id") AND ("ef"."tipo" = 'recaudacion'::"text")))) AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos_financieros_divisiones"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "eventos_financieros_divisiones_select" ON "public"."eventos_financieros_divisiones" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."eventos_financieros" "ef"
  WHERE ("ef"."id" = "eventos_financieros_divisiones"."evento_financiero_id"))));



CREATE POLICY "eventos_financieros_insert_admin" ON "public"."eventos_financieros" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_financieros_insert_coordinador" ON "public"."eventos_financieros" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'coordinador'::"text") AND ("tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"])) AND ("division_id" IS NOT NULL) AND ( SELECT "public"."tiene_acceso_division"("eventos_financieros"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_financieros_insert_manager" ON "public"."eventos_financieros" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"])) AND ("creado_por" = ( SELECT "auth"."uid"() AS "uid")) AND ("division_id" IS NOT NULL) AND (( SELECT "divisiones"."deporte"
   FROM "public"."divisiones"
  WHERE ("divisiones"."id" = "eventos_financieros"."division_id")) = ANY (( SELECT "public"."deportes_del_usuario"() AS "deportes_del_usuario")::"text"[]))));



CREATE POLICY "eventos_financieros_insert_subcomision" ON "public"."eventos_financieros" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ("tipo" = 'recaudacion'::"text") AND (("division_id" IS NULL) OR ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos_financieros"."division_id"))) AS "tiene_acceso_deporte"))));



CREATE POLICY "eventos_financieros_select_admin" ON "public"."eventos_financieros" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_financieros_select_division" ON "public"."eventos_financieros" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND (("creado_por" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."evento_financiero_es_global"("id") OR "public"."evento_financiero_toca_mis_divisiones"("id"))));



CREATE POLICY "eventos_financieros_select_subcomision" ON "public"."eventos_financieros" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."evento_financiero_visible_subcomision"("id")));



CREATE POLICY "eventos_financieros_update_admin" ON "public"."eventos_financieros" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_financieros_update_coordinador" ON "public"."eventos_financieros" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'coordinador'::"text") AND ("division_id" IS NOT NULL) AND ( SELECT "public"."tiene_acceso_division"("eventos_financieros"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_financieros_update_manager" ON "public"."eventos_financieros" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"])) AND (("creado_por" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."evento_financiero_toca_mis_divisiones"("id")))) WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("tipo" = ANY (ARRAY['viaje'::"text", 'tercer_tiempo'::"text"])) AND (("creado_por" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."evento_financiero_toca_mis_divisiones"("id"))));



CREATE POLICY "eventos_financieros_update_subcomision" ON "public"."eventos_financieros" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND "public"."evento_financiero_visible_subcomision"("id"))) WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ("tipo" = 'recaudacion'::"text") AND (("division_id" IS NULL) OR ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos_financieros"."division_id"))) AS "tiene_acceso_deporte"))));



CREATE POLICY "eventos_insert_admin" ON "public"."eventos" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_insert_colaborador" ON "public"."eventos" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ("tipo" = 'entrenamiento'::"text") AND ("creado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_insert_coordinador_subcomision" ON "public"."eventos" FOR INSERT TO "authenticated" WITH CHECK ((((( SELECT "public"."get_rol"() AS "get_rol") = 'coordinador'::"text") AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")) OR ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos"."division_id"))) AS "tiene_acceso_deporte"))));



CREATE POLICY "eventos_insert_entrenador" ON "public"."eventos" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ("tipo" = 'entrenamiento'::"text") AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_select_admin" ON "public"."eventos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_select_colaborador" ON "public"."eventos" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_select_division" ON "public"."eventos" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "eventos_select_socio" ON "public"."eventos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text"));



CREATE POLICY "eventos_select_subcomision" ON "public"."eventos" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "eventos_select_tutor" ON "public"."eventos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text"));



CREATE POLICY "eventos_update_admin" ON "public"."eventos" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "eventos_update_coordinador_subcomision" ON "public"."eventos" FOR UPDATE TO "authenticated" USING ((((( SELECT "public"."get_rol"() AS "get_rol") = 'coordinador'::"text") AND ( SELECT "public"."tiene_acceso_division"("eventos"."division_id") AS "tiene_acceso_division")) OR ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "eventos"."division_id"))) AS "tiene_acceso_deporte"))));



ALTER TABLE "public"."fechas_debito_automatico" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."fichajes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "fichajes_delete_admin" ON "public"."fichajes" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "fichajes_delete_subcomision" ON "public"."fichajes" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."jugadores" "j"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "j"."division_id")))
          WHERE ("j"."id" = "fichajes"."jugador_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "fichajes_insert_admin" ON "public"."fichajes" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "fichajes_insert_manager" ON "public"."fichajes" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "fichajes"."jugador_id"))) AS "tiene_acceso_division")));



CREATE POLICY "fichajes_select_admin" ON "public"."fichajes" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "fichajes_select_division" ON "public"."fichajes" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "jugadores"."division_id"
           FROM "public"."jugadores"
          WHERE ("jugadores"."id" = "fichajes"."jugador_id"))) AS "tiene_acceso_division")));



CREATE POLICY "fichajes_select_subcomision" ON "public"."fichajes" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."jugadores" "j"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "j"."division_id")))
          WHERE ("j"."id" = "fichajes"."jugador_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "fichajes_update_admin" ON "public"."fichajes" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



ALTER TABLE "public"."gimnasio_config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."gimnasio_faltas_eventos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."gimnasio_franjas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."gimnasio_franjas_excepciones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."gimnasio_reservas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "gimnasio_staff_select_config" ON "public"."gimnasio_config" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



CREATE POLICY "gimnasio_staff_select_excepciones" ON "public"."gimnasio_franjas_excepciones" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



CREATE POLICY "gimnasio_staff_select_faltas_eventos" ON "public"."gimnasio_faltas_eventos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



CREATE POLICY "gimnasio_staff_select_franjas" ON "public"."gimnasio_franjas" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



CREATE POLICY "gimnasio_staff_select_reservas" ON "public"."gimnasio_reservas" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



CREATE POLICY "gimnasio_staff_select_turnos_fijos" ON "public"."gimnasio_turnos_fijos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text", 'porteria'::"text"])));



ALTER TABLE "public"."gimnasio_turnos_fijos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."grtp_etapas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "grtp_etapas_admin_all" ON "public"."grtp_etapas" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "grtp_etapas_select_all" ON "public"."grtp_etapas" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."importaciones_deuda" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."importaciones_servicios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."importaciones_socios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."items_pedido" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "items_pedido_delete_admin" ON "public"."items_pedido" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "items_pedido_delete_manager" ON "public"."items_pedido" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND (( SELECT "pedidos"."manager_id"
   FROM "public"."pedidos"
  WHERE ("pedidos"."id" = "items_pedido"."pedido_id")) = "auth"."uid"()) AND (( SELECT "pedidos"."estado"
   FROM "public"."pedidos"
  WHERE ("pedidos"."id" = "items_pedido"."pedido_id")) = 'pendiente'::"text")));



CREATE POLICY "items_pedido_delete_subcomision" ON "public"."items_pedido" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "items_pedido_insert_admin" ON "public"."items_pedido" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "items_pedido_insert_manager" ON "public"."items_pedido" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND (( SELECT "pedidos"."manager_id"
   FROM "public"."pedidos"
  WHERE ("pedidos"."id" = "items_pedido"."pedido_id")) = "auth"."uid"()) AND (( SELECT "pedidos"."estado"
   FROM "public"."pedidos"
  WHERE ("pedidos"."id" = "items_pedido"."pedido_id")) = 'pendiente'::"text")));



CREATE POLICY "items_pedido_select_admin" ON "public"."items_pedido" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "items_pedido_select_own" ON "public"."items_pedido" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND (( SELECT "pedidos"."manager_id"
   FROM "public"."pedidos"
  WHERE ("pedidos"."id" = "items_pedido"."pedido_id")) = "auth"."uid"())));



CREATE POLICY "items_pedido_select_subcomision" ON "public"."items_pedido" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "items_pedido_update_admin" ON "public"."items_pedido" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



ALTER TABLE "public"."jugadores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "jugadores_delete_admin" ON "public"."jugadores" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "jugadores_delete_subcomision" ON "public"."jugadores" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "jugadores"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "jugadores_insert_admin" ON "public"."jugadores" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "jugadores_insert_manager" ON "public"."jugadores" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"("jugadores"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "jugadores_select_admin" ON "public"."jugadores" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "jugadores_select_colaborador" ON "public"."jugadores" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'colaborador'::"text") AND ( SELECT "public"."tiene_acceso_division"("jugadores"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "jugadores_select_division" ON "public"."jugadores" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"("jugadores"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "jugadores_select_subcomision" ON "public"."jugadores" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "jugadores"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "jugadores_update_admin" ON "public"."jugadores" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "jugadores_update_manager" ON "public"."jugadores" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ( SELECT "public"."tiene_acceso_division"("jugadores"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "jugadores_update_subcomision" ON "public"."jugadores" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "jugadores"."division_id"))) AS "tiene_acceso_deporte")));



ALTER TABLE "public"."lesiones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "lesiones_delete_admin" ON "public"."lesiones" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "lesiones_delete_subcomision" ON "public"."lesiones" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "lesiones"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "lesiones_insert_admin" ON "public"."lesiones" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "lesiones_insert_entrenador" ON "public"."lesiones" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"("lesiones"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "lesiones_select_admin" ON "public"."lesiones" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "lesiones_select_division" ON "public"."lesiones" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text"])) AND ( SELECT "public"."tiene_acceso_division"("lesiones"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "lesiones_select_subcomision" ON "public"."lesiones" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "lesiones"."division_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "lesiones_update_admin" ON "public"."lesiones" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "lesiones_update_entrenador" ON "public"."lesiones" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"("lesiones"."division_id") AS "tiene_acceso_division")));



CREATE POLICY "lesiones_update_subcomision" ON "public"."lesiones" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "divisiones"."deporte"
           FROM "public"."divisiones"
          WHERE ("divisiones"."id" = "lesiones"."division_id"))) AS "tiene_acceso_deporte")));



ALTER TABLE "public"."mesa_jugadores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "mesa_jugadores_delete_admin" ON "public"."mesa_jugadores" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesa_jugadores_delete_entrenador" ON "public"."mesa_jugadores" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "e"."division_id"
           FROM ("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_division")));



CREATE POLICY "mesa_jugadores_delete_subcomision" ON "public"."mesa_jugadores" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM (("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "mesa_jugadores_insert_admin" ON "public"."mesa_jugadores" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesa_jugadores_insert_entrenador" ON "public"."mesa_jugadores" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "e"."division_id"
           FROM ("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_division")));



CREATE POLICY "mesa_jugadores_select_admin" ON "public"."mesa_jugadores" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesa_jugadores_select_division" ON "public"."mesa_jugadores" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "e"."division_id"
           FROM ("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_division")));



CREATE POLICY "mesa_jugadores_select_subcomision" ON "public"."mesa_jugadores" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM (("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "mesa_jugadores_update_admin" ON "public"."mesa_jugadores" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesa_jugadores_update_entrenador" ON "public"."mesa_jugadores" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "e"."division_id"
           FROM ("public"."mesas_de_partido" "m"
             JOIN "public"."eventos" "e" ON (("e"."id" = "m"."evento_id")))
          WHERE ("m"."id" = "mesa_jugadores"."mesa_id"))) AS "tiene_acceso_division")));



ALTER TABLE "public"."mesas_de_partido" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "mesas_de_partido_delete_admin" ON "public"."mesas_de_partido" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesas_de_partido_delete_subcomision" ON "public"."mesas_de_partido" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."eventos" "e"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("e"."id" = "mesas_de_partido"."evento_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "mesas_de_partido_insert_admin" ON "public"."mesas_de_partido" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesas_de_partido_insert_entrenador" ON "public"."mesas_de_partido" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "mesas_de_partido"."evento_id"))) AS "tiene_acceso_division")));



CREATE POLICY "mesas_de_partido_select_admin" ON "public"."mesas_de_partido" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesas_de_partido_select_division" ON "public"."mesas_de_partido" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "mesas_de_partido"."evento_id"))) AS "tiene_acceso_division")));



CREATE POLICY "mesas_de_partido_select_subcomision" ON "public"."mesas_de_partido" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."eventos" "e"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("e"."id" = "mesas_de_partido"."evento_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "mesas_de_partido_update_admin" ON "public"."mesas_de_partido" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "mesas_de_partido_update_entrenador" ON "public"."mesas_de_partido" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "mesas_de_partido"."evento_id"))) AS "tiene_acceso_division")));



ALTER TABLE "public"."noticias" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "noticias_delete_buffet_own" ON "public"."noticias" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'buffet'::"text") AND ("autor_id" = "auth"."uid"())));



CREATE POLICY "noticias_delete_staff" ON "public"."noticias" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "noticias_insert_buffet" ON "public"."noticias" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'buffet'::"text") AND ("autor_id" = "auth"."uid"()) AND ("audiencia" = 'todos'::"text") AND (COALESCE("array_length"("etiquetas", 1), 0) = 0)));



CREATE POLICY "noticias_insert_secretaria" ON "public"."noticias" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'secretaria'::"text") AND ("audiencia" = 'todos'::"text")));



CREATE POLICY "noticias_insert_staff" ON "public"."noticias" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "noticias_select_buffet_own" ON "public"."noticias" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'buffet'::"text") AND ("autor_id" = "auth"."uid"())));



CREATE POLICY "noticias_select_cuerpo_tecnico" ON "public"."noticias" FOR SELECT TO "authenticated" USING ((("publicada" = true) AND (( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"]))));



CREATE POLICY "noticias_select_socio" ON "public"."noticias" FOR SELECT TO "authenticated" USING ((("publicada" = true) AND ("audiencia" = 'todos'::"text") AND (( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text")));



CREATE POLICY "noticias_select_staff" ON "public"."noticias" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "noticias_select_tutor" ON "public"."noticias" FOR SELECT TO "authenticated" USING ((("publicada" = true) AND ("audiencia" = 'todos'::"text") AND (( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text")));



CREATE POLICY "noticias_update_buffet_own" ON "public"."noticias" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'buffet'::"text") AND ("autor_id" = "auth"."uid"()))) WITH CHECK ((("autor_id" = "auth"."uid"()) AND ("audiencia" = 'todos'::"text") AND (COALESCE("array_length"("etiquetas", 1), 0) = 0)));



CREATE POLICY "noticias_update_staff" ON "public"."noticias" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



ALTER TABLE "public"."notificaciones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "notificaciones_delete_admin" ON "public"."notificaciones" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_delete_subcomision" ON "public"."notificaciones" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



ALTER TABLE "public"."notificaciones_destinatarios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "notificaciones_destinatarios_delete_admin" ON "public"."notificaciones_destinatarios" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_destinatarios_delete_subcomision" ON "public"."notificaciones_destinatarios" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "notificaciones_destinatarios_insert_admin" ON "public"."notificaciones_destinatarios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_destinatarios_insert_subcomision" ON "public"."notificaciones_destinatarios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "notificaciones_destinatarios_select_admin" ON "public"."notificaciones_destinatarios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_destinatarios_select_own" ON "public"."notificaciones_destinatarios" FOR SELECT TO "authenticated" USING (("usuario_id" = "auth"."uid"()));



CREATE POLICY "notificaciones_destinatarios_select_subcomision" ON "public"."notificaciones_destinatarios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "notificaciones_destinatarios_update_admin" ON "public"."notificaciones_destinatarios" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_destinatarios_update_own" ON "public"."notificaciones_destinatarios" FOR UPDATE TO "authenticated" USING (("usuario_id" = "auth"."uid"()));



CREATE POLICY "notificaciones_insert_admin" ON "public"."notificaciones" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_insert_subcomision" ON "public"."notificaciones" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "notificaciones_select_admin" ON "public"."notificaciones" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "notificaciones_select_destinatario" ON "public"."notificaciones" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."notificaciones_destinatarios"
  WHERE (("notificaciones_destinatarios"."notificacion_id" = "notificaciones"."id") AND ("notificaciones_destinatarios"."usuario_id" = "auth"."uid"())))));



CREATE POLICY "notificaciones_select_subcomision" ON "public"."notificaciones" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "notificaciones_update_admin" ON "public"."notificaciones" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



ALTER TABLE "public"."pagos_socios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pagos_socios_insert_staff" ON "public"."pagos_socios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "pagos_socios_select_own" ON "public"."pagos_socios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text") AND (( SELECT "public"."get_socio_id"() AS "get_socio_id") = "socio_id")));



CREATE POLICY "pagos_socios_select_staff" ON "public"."pagos_socios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "pagos_socios_select_tutor" ON "public"."pagos_socios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("socio_id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))));



CREATE POLICY "pagos_socios_update_staff" ON "public"."pagos_socios" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



ALTER TABLE "public"."pedidos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pedidos_delete_admin" ON "public"."pedidos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "pedidos_delete_subcomision" ON "public"."pedidos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "pedidos_insert_admin" ON "public"."pedidos" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "pedidos_insert_manager" ON "public"."pedidos" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("manager_id" = "auth"."uid"())));



CREATE POLICY "pedidos_select_admin" ON "public"."pedidos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "pedidos_select_own" ON "public"."pedidos" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("manager_id" = "auth"."uid"())));



CREATE POLICY "pedidos_select_subcomision" ON "public"."pedidos" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "pedidos_update_admin" ON "public"."pedidos" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "pedidos_update_own" ON "public"."pedidos" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'manager'::"text") AND ("manager_id" = "auth"."uid"()) AND ("estado" = 'pendiente'::"text")));



ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profiles_delete_admin" ON "public"."profiles" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "profiles_delete_subcomision" ON "public"."profiles" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "profiles_select_admin" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "profiles_select_own" ON "public"."profiles" FOR SELECT TO "authenticated" USING (("id" = "auth"."uid"()));



CREATE POLICY "profiles_select_secretaria" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'porteria'::"text"])));



CREATE POLICY "profiles_select_subcomision" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "profiles_select_titular_de_menor13" ON "public"."profiles" FOR SELECT TO "authenticated" USING (("id" IN ( SELECT "socios"."profile_id"
   FROM "public"."socios"
  WHERE ("socios"."id" IN ( SELECT "public"."dependientes_menores_13_ids"() AS "dependientes_menores_13_ids")))));



CREATE POLICY "profiles_select_tutor_de_menor" ON "public"."profiles" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("id" IN ( SELECT "socios"."profile_id"
   FROM "public"."socios"
  WHERE ("socios"."id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))))));



CREATE POLICY "profiles_update_admin" ON "public"."profiles" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "profiles_update_own" ON "public"."profiles" FOR UPDATE TO "authenticated" USING (("id" = "auth"."uid"()));



CREATE POLICY "profiles_update_subcomision" ON "public"."profiles" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



ALTER TABLE "public"."protocolo_alertas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "protocolo_alertas_admin_all" ON "public"."protocolo_alertas" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolo_alertas_select_all" ON "public"."protocolo_alertas" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."protocolo_pasos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "protocolo_pasos_admin_all" ON "public"."protocolo_pasos" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolo_pasos_select_all" ON "public"."protocolo_pasos" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."protocolos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "protocolos_delete_admin" ON "public"."protocolos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolos_delete_subcomision" ON "public"."protocolos" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



CREATE POLICY "protocolos_insert_admin" ON "public"."protocolos" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolos_insert_subcomision" ON "public"."protocolos" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



ALTER TABLE "public"."protocolos_lesion" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "protocolos_lesion_admin_all" ON "public"."protocolos_lesion" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text")) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolos_lesion_select_all" ON "public"."protocolos_lesion" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "protocolos_select_all" ON "public"."protocolos" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "protocolos_update_admin" ON "public"."protocolos" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "protocolos_update_subcomision" ON "public"."protocolos" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text"));



ALTER TABLE "public"."push_tokens" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "push_tokens_delete_admin" ON "public"."push_tokens" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "push_tokens_delete_own" ON "public"."push_tokens" FOR DELETE TO "authenticated" USING (("usuario_id" = "auth"."uid"()));



CREATE POLICY "push_tokens_insert_admin" ON "public"."push_tokens" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "push_tokens_insert_own" ON "public"."push_tokens" FOR INSERT TO "authenticated" WITH CHECK (("usuario_id" = "auth"."uid"()));



CREATE POLICY "push_tokens_select_admin" ON "public"."push_tokens" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "push_tokens_select_own" ON "public"."push_tokens" FOR SELECT TO "authenticated" USING (("usuario_id" = "auth"."uid"()));



CREATE POLICY "push_tokens_update_admin" ON "public"."push_tokens" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "push_tokens_update_own" ON "public"."push_tokens" FOR UPDATE TO "authenticated" USING (("usuario_id" = "auth"."uid"())) WITH CHECK (("usuario_id" = "auth"."uid"()));



ALTER TABLE "public"."reconciliaciones_socios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."recordatorio_eventos_envios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."recordatorios_deuda_envios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."recupero_intentos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."resultados" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "resultados_delete_admin" ON "public"."resultados" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "resultados_delete_subcomision" ON "public"."resultados" FOR DELETE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."eventos" "e"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("e"."id" = "resultados"."evento_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "resultados_insert_admin" ON "public"."resultados" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "resultados_insert_entrenador" ON "public"."resultados" FOR INSERT TO "authenticated" WITH CHECK (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ("registrado_por" = "auth"."uid"()) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "resultados"."evento_id"))) AS "tiene_acceso_division")));



CREATE POLICY "resultados_select_admin" ON "public"."resultados" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "resultados_select_division" ON "public"."resultados" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['coordinador'::"text", 'entrenador'::"text", 'manager'::"text"])) AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "resultados"."evento_id"))) AS "tiene_acceso_division")));



CREATE POLICY "resultados_select_socio" ON "public"."resultados" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text"));



CREATE POLICY "resultados_select_subcomision" ON "public"."resultados" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."eventos" "e"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("e"."id" = "resultados"."evento_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "resultados_select_tutor" ON "public"."resultados" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text"));



CREATE POLICY "resultados_update_admin" ON "public"."resultados" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = 'admin'::"text"));



CREATE POLICY "resultados_update_entrenador" ON "public"."resultados" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'entrenador'::"text") AND ( SELECT "public"."tiene_acceso_division"(( SELECT "eventos"."division_id"
           FROM "public"."eventos"
          WHERE ("eventos"."id" = "resultados"."evento_id"))) AS "tiene_acceso_division")));



CREATE POLICY "resultados_update_subcomision" ON "public"."resultados" FOR UPDATE TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'subcomision'::"text") AND ( SELECT "public"."tiene_acceso_deporte"(( SELECT "d"."deporte"
           FROM ("public"."eventos" "e"
             JOIN "public"."divisiones" "d" ON (("d"."id" = "e"."division_id")))
          WHERE ("e"."id" = "resultados"."evento_id"))) AS "tiene_acceso_deporte")));



CREATE POLICY "secretaria_admin_all_comprobantes" ON "public"."comprobantes_deuda" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_all_fechas_debito" ON "public"."fechas_debito_automatico" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_all_importaciones" ON "public"."importaciones_deuda" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_all_importaciones_socios" ON "public"."importaciones_socios" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_insert_importaciones_servicios" ON "public"."importaciones_servicios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_leen_categorias_historial" ON "public"."categorias_socio_historial" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "secretaria_admin_leen_reconciliaciones" ON "public"."reconciliaciones_socios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "secretaria_admin_select_importaciones_servicios" ON "public"."importaciones_servicios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_select_solicitudes_baja" ON "public"."solicitudes_baja" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_admin_subcomision_select_recordatorios_deuda_envios" ON "public"."recordatorios_deuda_envios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "secretaria_admin_update_solicitudes_baja" ON "public"."solicitudes_baja" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "secretaria_gestiona_socio_servicios" ON "public"."socio_servicios" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "secretaria_modifica_servicios_opcionales" ON "public"."servicios_opcionales" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text", 'subcomision'::"text"])));



ALTER TABLE "public"."servicios_opcionales" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "socio_lee_propios_servicios" ON "public"."socio_servicios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'socio'::"text") AND ("socio_id" = ( SELECT "public"."get_socio_id"() AS "get_socio_id"))));



CREATE POLICY "socio_select_own_comprobantes" ON "public"."comprobantes_deuda" FOR SELECT TO "authenticated" USING (("socio_id" IN ( SELECT "socios"."id"
   FROM "public"."socios"
  WHERE ("socios"."profile_id" = ( SELECT "auth"."uid"() AS "uid")))));



ALTER TABLE "public"."socio_servicios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "socio_servicios_select_tutor" ON "public"."socio_servicios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("socio_id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))));



ALTER TABLE "public"."socios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "socios_delete_staff" ON "public"."socios" FOR DELETE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



CREATE POLICY "socios_insert_staff" ON "public"."socios" FOR INSERT TO "authenticated" WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'admin'::"text"])));



ALTER TABLE "public"."socios_secrets" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "socios_select_own" ON "public"."socios" FOR SELECT TO "authenticated" USING (("profile_id" = "auth"."uid"()));



CREATE POLICY "socios_select_staff" ON "public"."socios" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "socios_select_titular_de_menor13" ON "public"."socios" FOR SELECT TO "authenticated" USING (("id" IN ( SELECT "public"."dependientes_menores_13_ids"() AS "dependientes_menores_13_ids")));



CREATE POLICY "socios_select_tutor" ON "public"."socios" FOR SELECT TO "authenticated" USING (((( SELECT "public"."get_rol"() AS "get_rol") = 'tutor'::"text") AND ("id" IN ( SELECT "public"."tutor_menores_ids"() AS "tutor_menores_ids"))));



CREATE POLICY "socios_update_own_foto" ON "public"."socios" FOR UPDATE TO "authenticated" USING (("profile_id" = "auth"."uid"()));



CREATE POLICY "socios_update_staff" ON "public"."socios" FOR UPDATE TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



ALTER TABLE "public"."solicitudes_baja" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_avisos_gestores" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_avisos_jugadores" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_bloques" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_canchas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_cobros_ajustes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_horarios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_infracciones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_invitados" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_invitados_intentos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_novedades" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_reserva_jugadores" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_reservas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_reservas_historial" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tenis_suspensiones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."terminos_aceptaciones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "terminos_aceptaciones_insert_own" ON "public"."terminos_aceptaciones" FOR INSERT TO "authenticated" WITH CHECK (("profile_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "terminos_aceptaciones_select_admin" ON "public"."terminos_aceptaciones" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "terminos_aceptaciones_select_own" ON "public"."terminos_aceptaciones" FOR SELECT TO "authenticated" USING (("profile_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."terminos_versiones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "terminos_versiones_select_authenticated" ON "public"."terminos_versiones" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "terminos_versiones_write_admin" ON "public"."terminos_versiones" TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text"]))) WITH CHECK ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['admin'::"text", 'subcomision'::"text"])));



CREATE POLICY "todos_leen_servicios_opcionales" ON "public"."servicios_opcionales" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."tutor_verificaciones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tutores_menores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tutores_menores_select_own" ON "public"."tutores_menores" FOR SELECT TO "authenticated" USING (("tutor_profile_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "tutores_menores_select_staff" ON "public"."tutores_menores" FOR SELECT TO "authenticated" USING ((( SELECT "public"."get_rol"() AS "get_rol") = ANY (ARRAY['secretaria'::"text", 'subcomision'::"text", 'admin'::"text"])));



CREATE POLICY "usuario_inserta_su_solicitud_baja" ON "public"."solicitudes_baja" FOR INSERT TO "authenticated" WITH CHECK ((("profile_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'pendiente'::"text") AND ("procesada_at" IS NULL) AND ("procesada_por" IS NULL) AND (("socio_id" IS NULL) OR (EXISTS ( SELECT 1
   FROM "public"."socios" "s"
  WHERE (("s"."id" = "solicitudes_baja"."socio_id") AND ("s"."profile_id" = ( SELECT "auth"."uid"() AS "uid"))))))));



CREATE POLICY "usuario_lee_sus_solicitudes_baja" ON "public"."solicitudes_baja" FOR SELECT TO "authenticated" USING (("profile_id" = ( SELECT "auth"."uid"() AS "uid")));





ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";





GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey16_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey16_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey16_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey16_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey16_out"("public"."gbtreekey16") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey16_out"("public"."gbtreekey16") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey16_out"("public"."gbtreekey16") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey16_out"("public"."gbtreekey16") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey2_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey2_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey2_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey2_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey2_out"("public"."gbtreekey2") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey2_out"("public"."gbtreekey2") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey2_out"("public"."gbtreekey2") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey2_out"("public"."gbtreekey2") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey32_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey32_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey32_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey32_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey32_out"("public"."gbtreekey32") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey32_out"("public"."gbtreekey32") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey32_out"("public"."gbtreekey32") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey32_out"("public"."gbtreekey32") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey4_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey4_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey4_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey4_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey4_out"("public"."gbtreekey4") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey4_out"("public"."gbtreekey4") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey4_out"("public"."gbtreekey4") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey4_out"("public"."gbtreekey4") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey8_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey8_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey8_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey8_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey8_out"("public"."gbtreekey8") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey8_out"("public"."gbtreekey8") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey8_out"("public"."gbtreekey8") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey8_out"("public"."gbtreekey8") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey_var_in"("cstring") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_in"("cstring") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_in"("cstring") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_in"("cstring") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbtreekey_var_out"("public"."gbtreekey_var") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_out"("public"."gbtreekey_var") TO "anon";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_out"("public"."gbtreekey_var") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbtreekey_var_out"("public"."gbtreekey_var") TO "service_role";































































































































































REVOKE ALL ON FUNCTION "public"."_deporte_de_servicio"("p_servicio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_deporte_de_servicio"("p_servicio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."_destino_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_temporada" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_destino_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_temporada" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."_division_automatica_activa"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_division_automatica_activa"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."_mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid", "p_reset_fichado" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid", "p_reset_fichado" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."agenda_socio"("p_desde" "date", "p_hasta" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."agenda_socio"("p_desde" "date", "p_hasta" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."agenda_socio"("p_desde" "date", "p_hasta" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."asignar_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_aplicar" boolean, "p_temporada" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."asignar_division_por_servicio"("p_socio_id" "uuid", "p_deporte" "text", "p_aplicar" boolean, "p_temporada" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."asignar_divisiones_pendientes"("p_aplicar" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."asignar_divisiones_pendientes"("p_aplicar" boolean) TO "service_role";



GRANT ALL ON FUNCTION "public"."buscar_socios_por_nombre"("q" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."buscar_socios_por_nombre"("q" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."buscar_socios_por_nombre"("q" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."cash_dist"("money", "money") TO "postgres";
GRANT ALL ON FUNCTION "public"."cash_dist"("money", "money") TO "anon";
GRANT ALL ON FUNCTION "public"."cash_dist"("money", "money") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cash_dist"("money", "money") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cobranza_permitida_subcomision"("p_evento_id" "uuid", "p_jugador_id" "uuid", "p_escritura" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cobranza_permitida_subcomision"("p_evento_id" "uuid", "p_jugador_id" "uuid", "p_escritura" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."cobranza_permitida_subcomision"("p_evento_id" "uuid", "p_jugador_id" "uuid", "p_escritura" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."consumir_paso_totp"("p_socio_id" "uuid", "p_paso" bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."consumir_paso_totp"("p_socio_id" "uuid", "p_paso" bigint) TO "service_role";



REVOKE ALL ON FUNCTION "public"."crear_evento_financiero"("p_nombre" "text", "p_tipo" "text", "p_descripcion" "text", "p_division_ids" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."crear_evento_financiero"("p_nombre" "text", "p_tipo" "text", "p_descripcion" "text", "p_division_ids" "uuid"[]) TO "authenticated";
GRANT ALL ON FUNCTION "public"."crear_evento_financiero"("p_nombre" "text", "p_tipo" "text", "p_descripcion" "text", "p_division_ids" "uuid"[]) TO "service_role";



GRANT ALL ON FUNCTION "public"."date_dist"("date", "date") TO "postgres";
GRANT ALL ON FUNCTION "public"."date_dist"("date", "date") TO "anon";
GRANT ALL ON FUNCTION "public"."date_dist"("date", "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."date_dist"("date", "date") TO "service_role";



GRANT ALL ON FUNCTION "public"."dependientes_menores_13_ids"() TO "anon";
GRANT ALL ON FUNCTION "public"."dependientes_menores_13_ids"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."dependientes_menores_13_ids"() TO "service_role";



GRANT ALL ON FUNCTION "public"."deportes_del_usuario"() TO "anon";
GRANT ALL ON FUNCTION "public"."deportes_del_usuario"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."deportes_del_usuario"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."egreso_evento_editable_por_manager"("p_evento_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."egreso_evento_editable_por_manager"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."egreso_evento_editable_por_manager"("p_evento_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."egreso_evento_editable_por_subcomision"("p_evento_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."egreso_evento_editable_por_subcomision"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."egreso_evento_editable_por_subcomision"("p_evento_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."es_canchero"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."es_canchero"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."es_canchero"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."es_gestor_tenis"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."es_gestor_tenis"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."es_gestor_tenis"() TO "service_role";



GRANT ALL ON FUNCTION "public"."es_menor_de_13"("p_fecha_nacimiento" "date") TO "anon";
GRANT ALL ON FUNCTION "public"."es_menor_de_13"("p_fecha_nacimiento" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."es_menor_de_13"("p_fecha_nacimiento" "date") TO "service_role";



GRANT ALL ON FUNCTION "public"."evento_financiero_es_global"("p_evento_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."evento_financiero_es_global"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."evento_financiero_es_global"("p_evento_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."evento_financiero_toca_mis_divisiones"("p_evento_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."evento_financiero_toca_mis_divisiones"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."evento_financiero_toca_mis_divisiones"("p_evento_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."evento_financiero_visible_subcomision"("p_evento_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."evento_financiero_visible_subcomision"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."evento_financiero_visible_subcomision"("p_evento_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."eventos_rearmar_recordatorio"() TO "anon";
GRANT ALL ON FUNCTION "public"."eventos_rearmar_recordatorio"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."eventos_rearmar_recordatorio"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."fichar_jugador"("p_nombre" "text", "p_dni" "text", "p_fecha_nacimiento" "date", "p_division_id" "uuid", "p_posicion" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."fichar_jugador"("p_nombre" "text", "p_dni" "text", "p_fecha_nacimiento" "date", "p_division_id" "uuid", "p_posicion" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."fichar_jugador"("p_nombre" "text", "p_dni" "text", "p_fecha_nacimiento" "date", "p_division_id" "uuid", "p_posicion" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."float4_dist"(real, real) TO "postgres";
GRANT ALL ON FUNCTION "public"."float4_dist"(real, real) TO "anon";
GRANT ALL ON FUNCTION "public"."float4_dist"(real, real) TO "authenticated";
GRANT ALL ON FUNCTION "public"."float4_dist"(real, real) TO "service_role";



GRANT ALL ON FUNCTION "public"."float8_dist"(double precision, double precision) TO "postgres";
GRANT ALL ON FUNCTION "public"."float8_dist"(double precision, double precision) TO "anon";
GRANT ALL ON FUNCTION "public"."float8_dist"(double precision, double precision) TO "authenticated";
GRANT ALL ON FUNCTION "public"."float8_dist"(double precision, double precision) TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_consistent"("internal", bit, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_consistent"("internal", bit, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_consistent"("internal", bit, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_consistent"("internal", bit, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bit_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bit_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bit_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bit_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_consistent"("internal", boolean, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_consistent"("internal", boolean, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_consistent"("internal", boolean, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_consistent"("internal", boolean, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_same"("public"."gbtreekey2", "public"."gbtreekey2", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_same"("public"."gbtreekey2", "public"."gbtreekey2", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_same"("public"."gbtreekey2", "public"."gbtreekey2", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_same"("public"."gbtreekey2", "public"."gbtreekey2", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bool_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bool_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bool_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bool_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bpchar_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bpchar_consistent"("internal", character, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_consistent"("internal", character, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_consistent"("internal", character, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bpchar_consistent"("internal", character, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_consistent"("internal", "bytea", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_consistent"("internal", "bytea", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_consistent"("internal", "bytea", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_consistent"("internal", "bytea", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_bytea_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_bytea_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_bytea_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_bytea_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_consistent"("internal", "money", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_consistent"("internal", "money", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_consistent"("internal", "money", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_consistent"("internal", "money", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_distance"("internal", "money", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_distance"("internal", "money", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_distance"("internal", "money", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_distance"("internal", "money", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_cash_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_cash_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_cash_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_cash_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_consistent"("internal", "date", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_consistent"("internal", "date", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_consistent"("internal", "date", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_consistent"("internal", "date", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_distance"("internal", "date", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_distance"("internal", "date", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_distance"("internal", "date", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_distance"("internal", "date", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_date_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_date_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_date_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_date_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_decompress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_decompress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_decompress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_decompress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_consistent"("internal", "anyenum", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_consistent"("internal", "anyenum", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_consistent"("internal", "anyenum", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_consistent"("internal", "anyenum", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_enum_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_enum_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_enum_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_enum_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_consistent"("internal", real, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_consistent"("internal", real, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_consistent"("internal", real, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_consistent"("internal", real, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_distance"("internal", real, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_distance"("internal", real, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_distance"("internal", real, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_distance"("internal", real, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float4_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float4_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float4_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float4_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_consistent"("internal", double precision, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_consistent"("internal", double precision, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_consistent"("internal", double precision, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_consistent"("internal", double precision, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_distance"("internal", double precision, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_distance"("internal", double precision, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_distance"("internal", double precision, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_distance"("internal", double precision, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_float8_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_float8_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_float8_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_float8_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_consistent"("internal", "inet", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_consistent"("internal", "inet", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_consistent"("internal", "inet", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_consistent"("internal", "inet", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_inet_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_inet_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_inet_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_inet_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_consistent"("internal", smallint, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_consistent"("internal", smallint, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_consistent"("internal", smallint, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_consistent"("internal", smallint, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_distance"("internal", smallint, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_distance"("internal", smallint, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_distance"("internal", smallint, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_distance"("internal", smallint, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_same"("public"."gbtreekey4", "public"."gbtreekey4", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_same"("public"."gbtreekey4", "public"."gbtreekey4", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_same"("public"."gbtreekey4", "public"."gbtreekey4", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_same"("public"."gbtreekey4", "public"."gbtreekey4", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int2_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int2_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int2_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int2_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_consistent"("internal", integer, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_consistent"("internal", integer, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_consistent"("internal", integer, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_consistent"("internal", integer, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_distance"("internal", integer, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_distance"("internal", integer, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_distance"("internal", integer, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_distance"("internal", integer, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int4_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int4_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int4_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int4_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_consistent"("internal", bigint, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_consistent"("internal", bigint, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_consistent"("internal", bigint, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_consistent"("internal", bigint, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_distance"("internal", bigint, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_distance"("internal", bigint, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_distance"("internal", bigint, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_distance"("internal", bigint, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_int8_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_int8_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_int8_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_int8_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_consistent"("internal", interval, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_consistent"("internal", interval, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_consistent"("internal", interval, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_consistent"("internal", interval, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_decompress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_decompress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_decompress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_decompress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_distance"("internal", interval, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_distance"("internal", interval, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_distance"("internal", interval, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_distance"("internal", interval, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_intv_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_intv_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_intv_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_intv_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_consistent"("internal", "macaddr8", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_consistent"("internal", "macaddr8", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_consistent"("internal", "macaddr8", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_consistent"("internal", "macaddr8", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad8_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad8_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad8_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad8_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_consistent"("internal", "macaddr", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_consistent"("internal", "macaddr", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_consistent"("internal", "macaddr", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_consistent"("internal", "macaddr", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_macad_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_macad_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_macad_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_macad_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_consistent"("internal", numeric, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_consistent"("internal", numeric, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_consistent"("internal", numeric, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_consistent"("internal", numeric, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_numeric_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_numeric_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_numeric_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_numeric_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_consistent"("internal", "oid", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_consistent"("internal", "oid", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_consistent"("internal", "oid", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_consistent"("internal", "oid", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_distance"("internal", "oid", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_distance"("internal", "oid", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_distance"("internal", "oid", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_distance"("internal", "oid", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_same"("public"."gbtreekey8", "public"."gbtreekey8", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_oid_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_oid_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_oid_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_oid_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_consistent"("internal", "text", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_consistent"("internal", "text", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_consistent"("internal", "text", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_consistent"("internal", "text", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_same"("public"."gbtreekey_var", "public"."gbtreekey_var", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_text_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_text_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_text_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_text_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_consistent"("internal", time without time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_consistent"("internal", time without time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_consistent"("internal", time without time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_consistent"("internal", time without time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_distance"("internal", time without time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_distance"("internal", time without time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_distance"("internal", time without time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_distance"("internal", time without time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_time_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_time_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_time_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_time_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_timetz_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_timetz_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_timetz_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_timetz_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_timetz_consistent"("internal", time with time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_timetz_consistent"("internal", time with time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_timetz_consistent"("internal", time with time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_timetz_consistent"("internal", time with time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_consistent"("internal", timestamp without time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_consistent"("internal", timestamp without time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_consistent"("internal", timestamp without time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_consistent"("internal", timestamp without time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_distance"("internal", timestamp without time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_distance"("internal", timestamp without time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_distance"("internal", timestamp without time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_distance"("internal", timestamp without time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_same"("public"."gbtreekey16", "public"."gbtreekey16", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_ts_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_ts_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_ts_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_ts_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_tstz_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_tstz_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_tstz_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_tstz_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_tstz_consistent"("internal", timestamp with time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_tstz_consistent"("internal", timestamp with time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_tstz_consistent"("internal", timestamp with time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_tstz_consistent"("internal", timestamp with time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_tstz_distance"("internal", timestamp with time zone, smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_tstz_distance"("internal", timestamp with time zone, smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_tstz_distance"("internal", timestamp with time zone, smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_tstz_distance"("internal", timestamp with time zone, smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_compress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_compress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_compress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_compress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_consistent"("internal", "uuid", smallint, "oid", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_consistent"("internal", "uuid", smallint, "oid", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_consistent"("internal", "uuid", smallint, "oid", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_consistent"("internal", "uuid", smallint, "oid", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_penalty"("internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_penalty"("internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_penalty"("internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_penalty"("internal", "internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_picksplit"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_picksplit"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_picksplit"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_picksplit"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_same"("public"."gbtreekey32", "public"."gbtreekey32", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_uuid_union"("internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_uuid_union"("internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_uuid_union"("internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_uuid_union"("internal", "internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_var_decompress"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_var_decompress"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_var_decompress"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_var_decompress"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."gbt_var_fetch"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."gbt_var_fetch"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."gbt_var_fetch"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."gbt_var_fetch"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_deporte_subcomision"() TO "anon";
GRANT ALL ON FUNCTION "public"."get_deporte_subcomision"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_deporte_subcomision"() TO "service_role";



GRANT ALL ON FUNCTION "public"."get_rol"() TO "anon";
GRANT ALL ON FUNCTION "public"."get_rol"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_rol"() TO "service_role";



GRANT ALL ON FUNCTION "public"."get_socio_id"() TO "anon";
GRANT ALL ON FUNCTION "public"."get_socio_id"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_socio_id"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_ahora"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_ahora"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_cancelar_por_cierre"("p_fecha" "date", "p_franja_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_cancelar_por_cierre"("p_fecha" "date", "p_franja_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_cierre_afectadas"("p_fecha" "date", "p_franja_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_cierre_afectadas"("p_fecha" "date", "p_franja_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."gimnasio_config_faltas_desde"() TO "anon";
GRANT ALL ON FUNCTION "public"."gimnasio_config_faltas_desde"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."gimnasio_config_faltas_desde"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_disponibilidad"("p_desde" "date", "p_hasta" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_disponibilidad"("p_desde" "date", "p_hasta" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_estado_franja"("p_franja_id" "uuid", "p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_estado_franja"("p_franja_id" "uuid", "p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_fallo"("p_codigo" "text", "p_motivo" "text", "p_extra" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_fallo"("p_codigo" "text", "p_motivo" "text", "p_extra" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_importar_franjas"("p_filas" "jsonb", "p_modo" "text", "p_aplicar" boolean, "p_plan_hash" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_importar_franjas"("p_filas" "jsonb", "p_modo" "text", "p_aplicar" boolean, "p_plan_hash" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_liberar_fijo"("p_turno_fijo_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_liberar_fijo"("p_turno_fijo_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_materializar_fijos"("p_turno_fijo_id" "uuid", "p_hasta" "date", "p_aplicar" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_materializar_fijos"("p_turno_fijo_id" "uuid", "p_hasta" "date", "p_aplicar" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_procesar_faltas"("p_aplicar" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_procesar_faltas"("p_aplicar" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_rachas"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_rachas"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_reservar"("p_socio_id" "uuid", "p_franja_id" "uuid", "p_fecha" "date", "p_origen" "text", "p_turno_fijo_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_reservar"("p_socio_id" "uuid", "p_franja_id" "uuid", "p_fecha" "date", "p_origen" "text", "p_turno_fijo_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."gimnasio_turno_actual"("p_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gimnasio_turno_actual"("p_socio_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."guard_cuota_update"() TO "anon";
GRANT ALL ON FUNCTION "public"."guard_cuota_update"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."guard_cuota_update"() TO "service_role";



GRANT ALL ON FUNCTION "public"."guard_evento_financiero_update"() TO "anon";
GRANT ALL ON FUNCTION "public"."guard_evento_financiero_update"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."guard_evento_financiero_update"() TO "service_role";



GRANT ALL ON FUNCTION "public"."guard_profile_role_update"() TO "anon";
GRANT ALL ON FUNCTION "public"."guard_profile_role_update"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."guard_profile_role_update"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."guard_socio_nombre_padron_update"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guard_socio_nombre_padron_update"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."guard_socio_sexo_update"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guard_socio_sexo_update"() TO "service_role";



GRANT ALL ON FUNCTION "public"."guard_socio_update"() TO "anon";
GRANT ALL ON FUNCTION "public"."guard_socio_update"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."guard_socio_update"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."guardar_mesa"("p_evento" "uuid", "p_equipo" "uuid", "p_jugadores" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guardar_mesa"("p_evento" "uuid", "p_equipo" "uuid", "p_jugadores" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."guardar_mesa"("p_evento" "uuid", "p_equipo" "uuid", "p_jugadores" "jsonb") TO "service_role";



GRANT ALL ON FUNCTION "public"."impedir_borrar_profile_de_socio"() TO "anon";
GRANT ALL ON FUNCTION "public"."impedir_borrar_profile_de_socio"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."impedir_borrar_profile_de_socio"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."importar_deuda_nuvix"("p_payload" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."importar_deuda_nuvix"("p_payload" "jsonb") TO "service_role";



GRANT ALL ON FUNCTION "public"."int2_dist"(smallint, smallint) TO "postgres";
GRANT ALL ON FUNCTION "public"."int2_dist"(smallint, smallint) TO "anon";
GRANT ALL ON FUNCTION "public"."int2_dist"(smallint, smallint) TO "authenticated";
GRANT ALL ON FUNCTION "public"."int2_dist"(smallint, smallint) TO "service_role";



GRANT ALL ON FUNCTION "public"."int4_dist"(integer, integer) TO "postgres";
GRANT ALL ON FUNCTION "public"."int4_dist"(integer, integer) TO "anon";
GRANT ALL ON FUNCTION "public"."int4_dist"(integer, integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."int4_dist"(integer, integer) TO "service_role";



GRANT ALL ON FUNCTION "public"."int8_dist"(bigint, bigint) TO "postgres";
GRANT ALL ON FUNCTION "public"."int8_dist"(bigint, bigint) TO "anon";
GRANT ALL ON FUNCTION "public"."int8_dist"(bigint, bigint) TO "authenticated";
GRANT ALL ON FUNCTION "public"."int8_dist"(bigint, bigint) TO "service_role";



GRANT ALL ON FUNCTION "public"."interval_dist"(interval, interval) TO "postgres";
GRANT ALL ON FUNCTION "public"."interval_dist"(interval, interval) TO "anon";
GRANT ALL ON FUNCTION "public"."interval_dist"(interval, interval) TO "authenticated";
GRANT ALL ON FUNCTION "public"."interval_dist"(interval, interval) TO "service_role";



GRANT ALL ON FUNCTION "public"."jugador_en_evento_financiero"("p_evento_id" "uuid", "p_jugador_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."jugador_en_evento_financiero"("p_evento_id" "uuid", "p_jugador_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."jugador_en_evento_financiero"("p_evento_id" "uuid", "p_jugador_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."liberar_aviso_noticia"("p_noticia_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."liberar_aviso_noticia"("p_noticia_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."log_categoria_precio_anterior"() TO "anon";
GRANT ALL ON FUNCTION "public"."log_categoria_precio_anterior"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."log_categoria_precio_anterior"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."mover_jugador_division"("p_jugador_id" "uuid", "p_division_destino" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."noticias_proteger_notificada_at"() TO "anon";
GRANT ALL ON FUNCTION "public"."noticias_proteger_notificada_at"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."noticias_proteger_notificada_at"() TO "service_role";



GRANT ALL ON FUNCTION "public"."oid_dist"("oid", "oid") TO "postgres";
GRANT ALL ON FUNCTION "public"."oid_dist"("oid", "oid") TO "anon";
GRANT ALL ON FUNCTION "public"."oid_dist"("oid", "oid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."oid_dist"("oid", "oid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."pase_de_temporada"("p_temporada" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."pase_de_temporada"("p_temporada" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."reclamar_aviso_noticia"("p_noticia_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reclamar_aviso_noticia"("p_noticia_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."reclamar_recordatorios_eventos"("p_ahora" timestamp with time zone, "p_minutos" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reclamar_recordatorios_eventos"("p_ahora" timestamp with time zone, "p_minutos" integer) TO "service_role";



GRANT ALL ON FUNCTION "public"."register_push_token"("p_token" "text", "p_plataforma" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."register_push_token"("p_token" "text", "p_plataforma" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."register_push_token"("p_token" "text", "p_plataforma" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."registrar_intento_recupero"("p_claves" "text"[], "p_ventanas" interval[], "p_maximos" integer[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registrar_intento_recupero"("p_claves" "text"[], "p_ventanas" interval[], "p_maximos" integer[]) TO "service_role";



REVOKE ALL ON FUNCTION "public"."resumen_cobranzas_eventos"("p_ids" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resumen_cobranzas_eventos"("p_ids" "uuid"[]) TO "authenticated";
GRANT ALL ON FUNCTION "public"."resumen_cobranzas_eventos"("p_ids" "uuid"[]) TO "service_role";



REVOKE ALL ON FUNCTION "public"."resumen_egresos_evento"("p_evento_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resumen_egresos_evento"("p_evento_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."resumen_egresos_evento"("p_evento_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "anon";
GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."socio_habilitado_deporte"("p_socio_id" "uuid", "p_deporte" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."socio_habilitado_deporte"("p_socio_id" "uuid", "p_deporte" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."sync_evento_financiero_division"() TO "anon";
GRANT ALL ON FUNCTION "public"."sync_evento_financiero_division"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."sync_evento_financiero_division"() TO "service_role";



GRANT ALL ON FUNCTION "public"."sync_profile_dni"() TO "anon";
GRANT ALL ON FUNCTION "public"."sync_profile_dni"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."sync_profile_dni"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_ahora"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_ahora"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_ahora"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_audiencia_novedades"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_audiencia_novedades"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_aviso"("p_reserva_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_aviso"("p_reserva_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_gestores_marcar"("p_resultados" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_gestores_marcar"("p_resultados" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_gestores_reclamar"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_gestores_reclamar"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_gestores_tg_cancelada"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_gestores_tg_cancelada"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_encolar"("p_reserva_id" "uuid", "p_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_encolar"("p_reserva_id" "uuid", "p_socio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_marcar"("p_resultados" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_marcar"("p_resultados" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_reclamar"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_reclamar"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_cambio"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_cambio"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_confirmada"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_confirmada"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_delete"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_delete"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_insert"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_avisos_jugadores_tg_insert"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_bloque_borrar"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_bloque_borrar"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_bloque_borrar"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_bloque_guardar"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_bloque_guardar"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_bloque_guardar"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_bloqueo_puntual"("p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_bloqueo_puntual"("p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_bloqueo_puntual"("p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_bloqueo_puntual_editar"("p_id" "uuid", "p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_bloqueo_puntual_editar"("p_id" "uuid", "p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_bloqueo_puntual_editar"("p_id" "uuid", "p_cancha_id" "uuid", "p_desde" timestamp with time zone, "p_hasta" timestamp with time zone, "p_tipo" "text", "p_titulo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_bloques_dia"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_bloques_dia"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_buscar_jugadores"("p_q" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_buscar_jugadores"("p_q" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_buscar_jugadores"("p_q" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cancelacion_tg"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cancelacion_tg"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_canceladas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_motivo" "text", "p_cancelado_por" "text", "p_limit" integer, "p_offset" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_canceladas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_motivo" "text", "p_cancelado_por" "text", "p_limit" integer, "p_offset" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_canceladas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_motivo" "text", "p_cancelado_por" "text", "p_limit" integer, "p_offset" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cancelado_por_tipo"("p_cancelada_por" "uuid", "p_titular_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cancelado_por_tipo"("p_cancelada_por" "uuid", "p_titular_socio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cancelar"("p_reserva_id" "uuid", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cancelar"("p_reserva_id" "uuid", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cancelar"("p_reserva_id" "uuid", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cancelar_varias"("p_ids" "uuid"[], "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cancelar_varias"("p_ids" "uuid"[], "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cancelar_varias"("p_ids" "uuid"[], "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cargo_jugador"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_excluir_reserva" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cargo_jugador"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_excluir_reserva" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cargo_jugador"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_excluir_reserva" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_checkin"("p_dni" "text", "p_numero_socio" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_checkin"("p_dni" "text", "p_numero_socio" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_checkin"("p_dni" "text", "p_numero_socio" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cobro_ajuste_resolver"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cobro_ajuste_resolver"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cobro_ajuste_resolver"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cobro_ajuste_sincronizar"("p_jugador_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cobro_ajuste_sincronizar"("p_jugador_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cobro_marcar"("p_jugador_id" "uuid", "p_cobrado" boolean, "p_concepto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cobro_marcar"("p_jugador_id" "uuid", "p_cobrado" boolean, "p_concepto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cobro_marcar"("p_jugador_id" "uuid", "p_cobrado" boolean, "p_concepto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cobros_ajustes_pendientes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cobros_ajustes_pendientes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cobros_ajustes_pendientes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cobros_ajustes_tg_jugador_quitado"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cobros_ajustes_tg_jugador_quitado"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_comprobante_resolver"("p_reserva_id" "uuid", "p_aprobado" boolean, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_comprobante_resolver"("p_reserva_id" "uuid", "p_aprobado" boolean, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_comprobante_resolver"("p_reserva_id" "uuid", "p_aprobado" boolean, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_comprobantes_pendientes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_comprobantes_pendientes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_comprobantes_pendientes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_config_guardar"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_config_guardar"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_config_guardar"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_config_json"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_config_json"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_cotizar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_reserva_id" "uuid", "p_titular_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_cotizar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_reserva_id" "uuid", "p_titular_socio_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_cotizar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_reserva_id" "uuid", "p_titular_socio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_crear_reserva"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular_socio_id" "uuid", "p_titular_invitado_id" "uuid", "p_jugadores" "jsonb", "p_origen" "text", "p_estado" "text", "p_aplicar_limites" boolean, "p_creado_por" "uuid", "p_hold_vence_at" timestamp with time zone, "p_token_hash" "text", "p_comentario" "text", "p_flexible" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_crear_reserva"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular_socio_id" "uuid", "p_titular_invitado_id" "uuid", "p_jugadores" "jsonb", "p_origen" "text", "p_estado" "text", "p_aplicar_limites" boolean, "p_creado_por" "uuid", "p_hold_vence_at" timestamp with time zone, "p_token_hash" "text", "p_comentario" "text", "p_flexible" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_dias_vista"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_dias_vista"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_disponibilidad"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_disponibilidad"("p_fecha" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_disponibilidad"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_disponibilidad_semana"("p_desde" "date", "p_dias" integer, "p_modalidad" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_disponibilidad_semana"("p_desde" "date", "p_dias" integer, "p_modalidad" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_disponibilidad_semana"("p_desde" "date", "p_dias" integer, "p_modalidad" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_editar_reserva"("p_reserva_id" "uuid", "p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_editar_reserva"("p_reserva_id" "uuid", "p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_editar_reserva"("p_reserva_id" "uuid", "p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_en_grilla"("p_local" timestamp without time zone, "p_modulo" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_en_grilla"("p_local" timestamp without time zone, "p_modulo" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_error"("p_codigo" "text", "p_detalle" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_error"("p_codigo" "text", "p_detalle" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_es_socio_activo"("p_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_es_socio_activo"("p_socio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_extension"("p_cancha_id" "uuid", "p_hasta" timestamp with time zone, "p_reserva_origen" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_extension"("p_cancha_id" "uuid", "p_hasta" timestamp with time zone, "p_reserva_origen" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_extension"("p_cancha_id" "uuid", "p_hasta" timestamp with time zone, "p_reserva_origen" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_grilla"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_grilla"("p_fecha" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_grilla"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_historial_registrar"("p_reserva_id" "uuid", "p_accion" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_historial_registrar"("p_reserva_id" "uuid", "p_accion" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_historial_snapshot"("p_reserva_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_historial_snapshot"("p_reserva_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_historial_tg_jugador"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_historial_tg_jugador"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_historial_tg_reserva"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_historial_tg_reserva"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_horario_dia"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_horario_dia"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_horario_json"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_horario_json"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_horarios_guardar"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_horarios_guardar"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_horarios_guardar"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_horarios_json"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_horarios_json"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_hoy"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_hoy"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_infraccion_crear"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_infraccion_crear"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_infraccion_crear"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_infraccion_perdonar"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_infraccion_perdonar"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_infraccion_perdonar"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_infracciones_listar"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_infracciones_listar"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_infracciones_listar"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_invitado_comprobante"("p_reserva_id" "uuid", "p_token_hash" "text", "p_path" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_invitado_comprobante"("p_reserva_id" "uuid", "p_token_hash" "text", "p_path" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_invitado_confirmar"("p_token_hash" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_invitado_confirmar"("p_token_hash" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_invitado_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular" "jsonb", "p_jugadores" "jsonb", "p_token_hash" "text", "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_invitado_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_titular" "jsonb", "p_jugadores" "jsonb", "p_token_hash" "text", "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_jugador_turno_seguido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone, "p_excluir_reserva" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_jugador_turno_seguido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone, "p_excluir_reserva" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_jugadores_corregir"("p_reserva_id" "uuid", "p_jugadores" "jsonb", "p_registrar_infraccion" boolean, "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_jugadores_corregir"("p_reserva_id" "uuid", "p_jugadores" "jsonb", "p_registrar_infraccion" boolean, "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_jugadores_corregir"("p_reserva_id" "uuid", "p_jugadores" "jsonb", "p_registrar_infraccion" boolean, "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_jugadores_sincronizar"("p_reserva_id" "uuid", "p_socios" "uuid"[], "p_invs" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_jugadores_sincronizar"("p_reserva_id" "uuid", "p_socios" "uuid"[], "p_invs" "uuid"[]) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_jugadores_tg_monto_cobrado"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_jugadores_tg_monto_cobrado"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_local"("p_ts" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_local"("p_ts" timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_lock"("p_clave" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_lock"("p_clave" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_mis_reservas"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_mis_reservas"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_mis_reservas"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_nombre_perfil"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_nombre_perfil"("p_profile_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_nombre_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_nombre_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_nombre_socio"("p_socio_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_nombre_socio"("p_socio_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_norm_comentario"("p" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_norm_comentario"("p" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_norm_dni"("p_dni" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_norm_dni"("p_dni" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_novedad_borrar"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_novedad_borrar"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_novedad_borrar"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_novedad_guardar"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_novedad_guardar"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_novedad_guardar"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_novedad_marcar_enviada"("p_id" "uuid", "p_push" integer, "p_mails" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_novedad_marcar_enviada"("p_id" "uuid", "p_push" integer, "p_mails" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_novedad_reclamar"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_novedad_reclamar"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_novedades_listar"("p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_novedades_listar"("p_limit" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_novedades_listar"("p_limit" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_perfil_gestor"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_perfil_gestor"("p_profile_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_perfil_staff"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_perfil_staff"("p_profile_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_precio"("p_es_socio" boolean, "p_modalidad" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_precio"("p_es_socio" boolean, "p_modalidad" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_procesar"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_procesar"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_registrar_infraccion"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text", "p_creado_por" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_registrar_infraccion"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_reserva_id" "uuid", "p_tipo" "text", "p_nota" "text", "p_creado_por" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reporte"("p_tipo" "text", "p_desde" "date", "p_hasta" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reporte"("p_tipo" "text", "p_desde" "date", "p_hasta" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_reporte"("p_tipo" "text", "p_desde" "date", "p_hasta" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reporte_modulos"("p_desde" "date", "p_hasta" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reporte_modulos"("p_desde" "date", "p_hasta" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reserva_coincide"("p_reserva_id" "uuid", "p_q" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reserva_coincide"("p_reserva_id" "uuid", "p_q" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reserva_historial"("p_reserva_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reserva_historial"("p_reserva_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_reserva_historial"("p_reserva_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reserva_item_staff"("p_reserva_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reserva_item_staff"("p_reserva_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reserva_resumen"("p_reserva_id" "uuid", "p_detalle" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reserva_resumen"("p_reserva_id" "uuid", "p_detalle" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reservable"("p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reservable"("p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_reservar"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reservar_staff"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_titular" "jsonb", "p_origen" "text", "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reservar_staff"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_titular" "jsonb", "p_origen" "text", "p_comentario" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_reservar_staff"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_modalidad" "text", "p_jugadores" "jsonb", "p_titular" "jsonb", "p_origen" "text", "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_reservas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_cancha_id" "uuid", "p_origen" "text", "p_estado" "text", "p_limit" integer, "p_offset" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_reservas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_cancha_id" "uuid", "p_origen" "text", "p_estado" "text", "p_limit" integer, "p_offset" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_reservas_listar"("p_desde" "date", "p_hasta" "date", "p_q" "text", "p_cancha_id" "uuid", "p_origen" "text", "p_estado" "text", "p_limit" integer, "p_offset" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_resolver_jugador"("p" "jsonb", "p_reserva_id" "uuid", "p_flexible" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_resolver_jugador"("p" "jsonb", "p_reserva_id" "uuid", "p_flexible" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_resolver_persona"("p" "jsonb", "p_es_titular" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_resolver_persona"("p" "jsonb", "p_es_titular" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_socio_activo_por_dni"("p_dni" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_socio_activo_por_dni"("p_dni" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_suspender"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_dias" integer, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_suspender"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_dias" integer, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_suspender"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_dias" integer, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_suspendido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_suspendido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_suspendido"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_suspension_levantar"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_suspension_levantar"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tenis_suspension_levantar"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_tipo_reserva"("p_origen" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_tipo_reserva"("p_origen" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_ts"("p_fecha" "date", "p_hora" time without time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_ts"("p_fecha" "date", "p_hora" time without time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_validar_hueco"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_validar_hueco"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_validar_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date", "p_es_titular" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_validar_persona"("p_socio_id" "uuid", "p_invitado_id" "uuid", "p_fecha" "date", "p_es_titular" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tenis_validar_turno"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tenis_validar_turno"("p_cancha_id" "uuid", "p_inicio" timestamp with time zone, "p_fin" timestamp with time zone) TO "service_role";



GRANT ALL ON FUNCTION "public"."tiene_acceso_deporte"("p_deporte" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."tiene_acceso_deporte"("p_deporte" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tiene_acceso_deporte"("p_deporte" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."tiene_acceso_division"("p_division_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."tiene_acceso_division"("p_division_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tiene_acceso_division"("p_division_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tiene_rol_beneficios"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tiene_rol_beneficios"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tiene_rol_beneficios"() TO "service_role";



GRANT ALL ON FUNCTION "public"."time_dist"(time without time zone, time without time zone) TO "postgres";
GRANT ALL ON FUNCTION "public"."time_dist"(time without time zone, time without time zone) TO "anon";
GRANT ALL ON FUNCTION "public"."time_dist"(time without time zone, time without time zone) TO "authenticated";
GRANT ALL ON FUNCTION "public"."time_dist"(time without time zone, time without time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."trg_socio_servicios_asignar_division"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."trg_socio_servicios_asignar_division"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."trg_socios_asignar_division"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."trg_socios_asignar_division"() TO "service_role";



GRANT ALL ON FUNCTION "public"."ts_dist"(timestamp without time zone, timestamp without time zone) TO "postgres";
GRANT ALL ON FUNCTION "public"."ts_dist"(timestamp without time zone, timestamp without time zone) TO "anon";
GRANT ALL ON FUNCTION "public"."ts_dist"(timestamp without time zone, timestamp without time zone) TO "authenticated";
GRANT ALL ON FUNCTION "public"."ts_dist"(timestamp without time zone, timestamp without time zone) TO "service_role";



GRANT ALL ON FUNCTION "public"."tstz_dist"(timestamp with time zone, timestamp with time zone) TO "postgres";
GRANT ALL ON FUNCTION "public"."tstz_dist"(timestamp with time zone, timestamp with time zone) TO "anon";
GRANT ALL ON FUNCTION "public"."tstz_dist"(timestamp with time zone, timestamp with time zone) TO "authenticated";
GRANT ALL ON FUNCTION "public"."tstz_dist"(timestamp with time zone, timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."tutor_menores_ids"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tutor_menores_ids"() TO "anon";
GRANT ALL ON FUNCTION "public"."tutor_menores_ids"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tutor_menores_ids"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."tutor_verificacion_consumir_intento"("p_id" "uuid", "p_max" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tutor_verificacion_consumir_intento"("p_id" "uuid", "p_max" integer) TO "service_role";



GRANT ALL ON FUNCTION "public"."unaccent"("text") TO "postgres";
GRANT ALL ON FUNCTION "public"."unaccent"("text") TO "anon";
GRANT ALL ON FUNCTION "public"."unaccent"("text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."unaccent"("text") TO "service_role";



GRANT ALL ON FUNCTION "public"."unaccent"("regdictionary", "text") TO "postgres";
GRANT ALL ON FUNCTION "public"."unaccent"("regdictionary", "text") TO "anon";
GRANT ALL ON FUNCTION "public"."unaccent"("regdictionary", "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."unaccent"("regdictionary", "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."unaccent_init"("internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."unaccent_init"("internal") TO "anon";
GRANT ALL ON FUNCTION "public"."unaccent_init"("internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."unaccent_init"("internal") TO "service_role";



GRANT ALL ON FUNCTION "public"."unaccent_lexize"("internal", "internal", "internal", "internal") TO "postgres";
GRANT ALL ON FUNCTION "public"."unaccent_lexize"("internal", "internal", "internal", "internal") TO "anon";
GRANT ALL ON FUNCTION "public"."unaccent_lexize"("internal", "internal", "internal", "internal") TO "authenticated";
GRANT ALL ON FUNCTION "public"."unaccent_lexize"("internal", "internal", "internal", "internal") TO "service_role";


















GRANT ALL ON TABLE "public"."accesos" TO "anon";
GRANT ALL ON TABLE "public"."accesos" TO "authenticated";
GRANT ALL ON TABLE "public"."accesos" TO "service_role";



GRANT ALL ON TABLE "public"."asistencias" TO "anon";
GRANT ALL ON TABLE "public"."asistencias" TO "authenticated";
GRANT ALL ON TABLE "public"."asistencias" TO "service_role";



GRANT ALL ON TABLE "public"."beneficios" TO "anon";
GRANT ALL ON TABLE "public"."beneficios" TO "authenticated";
GRANT ALL ON TABLE "public"."beneficios" TO "service_role";



GRANT ALL ON TABLE "public"."categorias_socio" TO "anon";
GRANT ALL ON TABLE "public"."categorias_socio" TO "authenticated";
GRANT ALL ON TABLE "public"."categorias_socio" TO "service_role";



GRANT ALL ON TABLE "public"."categorias_socio_historial" TO "anon";
GRANT ALL ON TABLE "public"."categorias_socio_historial" TO "authenticated";
GRANT ALL ON TABLE "public"."categorias_socio_historial" TO "service_role";



GRANT ALL ON TABLE "public"."cobranzas" TO "anon";
GRANT ALL ON TABLE "public"."cobranzas" TO "authenticated";
GRANT ALL ON TABLE "public"."cobranzas" TO "service_role";



GRANT ALL ON TABLE "public"."comprobantes_deuda" TO "anon";
GRANT ALL ON TABLE "public"."comprobantes_deuda" TO "authenticated";
GRANT ALL ON TABLE "public"."comprobantes_deuda" TO "service_role";



GRANT ALL ON TABLE "public"."cuotas" TO "anon";
GRANT ALL ON TABLE "public"."cuotas" TO "authenticated";
GRANT ALL ON TABLE "public"."cuotas" TO "service_role";



GRANT ALL ON TABLE "public"."division_automatica_config" TO "anon";
GRANT ALL ON TABLE "public"."division_automatica_config" TO "authenticated";
GRANT ALL ON TABLE "public"."division_automatica_config" TO "service_role";



GRANT ALL ON TABLE "public"."divisiones" TO "anon";
GRANT ALL ON TABLE "public"."divisiones" TO "authenticated";
GRANT ALL ON TABLE "public"."divisiones" TO "service_role";



GRANT ALL ON TABLE "public"."documentos_fichaje" TO "anon";
GRANT ALL ON TABLE "public"."documentos_fichaje" TO "authenticated";
GRANT ALL ON TABLE "public"."documentos_fichaje" TO "service_role";



GRANT ALL ON TABLE "public"."egresos_evento" TO "anon";
GRANT ALL ON TABLE "public"."egresos_evento" TO "authenticated";
GRANT ALL ON TABLE "public"."egresos_evento" TO "service_role";



GRANT ALL ON TABLE "public"."equipos" TO "anon";
GRANT ALL ON TABLE "public"."equipos" TO "authenticated";
GRANT ALL ON TABLE "public"."equipos" TO "service_role";



GRANT ALL ON TABLE "public"."eventos" TO "anon";
GRANT ALL ON TABLE "public"."eventos" TO "authenticated";
GRANT ALL ON TABLE "public"."eventos" TO "service_role";



GRANT ALL ON TABLE "public"."eventos_financieros" TO "anon";
GRANT ALL ON TABLE "public"."eventos_financieros" TO "authenticated";
GRANT ALL ON TABLE "public"."eventos_financieros" TO "service_role";



GRANT ALL ON TABLE "public"."eventos_financieros_divisiones" TO "anon";
GRANT ALL ON TABLE "public"."eventos_financieros_divisiones" TO "authenticated";
GRANT ALL ON TABLE "public"."eventos_financieros_divisiones" TO "service_role";



GRANT ALL ON TABLE "public"."fechas_debito_automatico" TO "anon";
GRANT ALL ON TABLE "public"."fechas_debito_automatico" TO "authenticated";
GRANT ALL ON TABLE "public"."fechas_debito_automatico" TO "service_role";



GRANT ALL ON TABLE "public"."fichajes" TO "anon";
GRANT ALL ON TABLE "public"."fichajes" TO "authenticated";
GRANT ALL ON TABLE "public"."fichajes" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_config" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_config" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_config" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_faltas_eventos" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_faltas_eventos" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_faltas_eventos" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_franjas" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_franjas" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_franjas" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_franjas_excepciones" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_franjas_excepciones" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_franjas_excepciones" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_reservas" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_reservas" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_reservas" TO "service_role";



GRANT ALL ON TABLE "public"."gimnasio_turnos_fijos" TO "anon";
GRANT ALL ON TABLE "public"."gimnasio_turnos_fijos" TO "authenticated";
GRANT ALL ON TABLE "public"."gimnasio_turnos_fijos" TO "service_role";



GRANT ALL ON TABLE "public"."grtp_etapas" TO "anon";
GRANT ALL ON TABLE "public"."grtp_etapas" TO "authenticated";
GRANT ALL ON TABLE "public"."grtp_etapas" TO "service_role";



GRANT ALL ON TABLE "public"."importaciones_deuda" TO "anon";
GRANT ALL ON TABLE "public"."importaciones_deuda" TO "authenticated";
GRANT ALL ON TABLE "public"."importaciones_deuda" TO "service_role";



GRANT ALL ON TABLE "public"."importaciones_servicios" TO "anon";
GRANT ALL ON TABLE "public"."importaciones_servicios" TO "authenticated";
GRANT ALL ON TABLE "public"."importaciones_servicios" TO "service_role";



GRANT ALL ON TABLE "public"."importaciones_socios" TO "anon";
GRANT ALL ON TABLE "public"."importaciones_socios" TO "authenticated";
GRANT ALL ON TABLE "public"."importaciones_socios" TO "service_role";



GRANT ALL ON TABLE "public"."items_pedido" TO "anon";
GRANT ALL ON TABLE "public"."items_pedido" TO "authenticated";
GRANT ALL ON TABLE "public"."items_pedido" TO "service_role";



GRANT ALL ON TABLE "public"."jugadores" TO "anon";
GRANT ALL ON TABLE "public"."jugadores" TO "authenticated";
GRANT ALL ON TABLE "public"."jugadores" TO "service_role";



GRANT ALL ON TABLE "public"."lesiones" TO "anon";
GRANT ALL ON TABLE "public"."lesiones" TO "authenticated";
GRANT ALL ON TABLE "public"."lesiones" TO "service_role";



GRANT ALL ON TABLE "public"."mesa_jugadores" TO "anon";
GRANT ALL ON TABLE "public"."mesa_jugadores" TO "authenticated";
GRANT ALL ON TABLE "public"."mesa_jugadores" TO "service_role";



GRANT ALL ON TABLE "public"."mesas_de_partido" TO "anon";
GRANT ALL ON TABLE "public"."mesas_de_partido" TO "authenticated";
GRANT ALL ON TABLE "public"."mesas_de_partido" TO "service_role";



GRANT ALL ON TABLE "public"."noticias" TO "anon";
GRANT ALL ON TABLE "public"."noticias" TO "authenticated";
GRANT ALL ON TABLE "public"."noticias" TO "service_role";



GRANT ALL ON TABLE "public"."notificaciones" TO "anon";
GRANT ALL ON TABLE "public"."notificaciones" TO "authenticated";
GRANT ALL ON TABLE "public"."notificaciones" TO "service_role";



GRANT ALL ON TABLE "public"."notificaciones_destinatarios" TO "anon";
GRANT ALL ON TABLE "public"."notificaciones_destinatarios" TO "authenticated";
GRANT ALL ON TABLE "public"."notificaciones_destinatarios" TO "service_role";



GRANT ALL ON TABLE "public"."pagos_socios" TO "anon";
GRANT ALL ON TABLE "public"."pagos_socios" TO "authenticated";
GRANT ALL ON TABLE "public"."pagos_socios" TO "service_role";



GRANT ALL ON TABLE "public"."pedidos" TO "anon";
GRANT ALL ON TABLE "public"."pedidos" TO "authenticated";
GRANT ALL ON TABLE "public"."pedidos" TO "service_role";



GRANT ALL ON TABLE "public"."profiles" TO "anon";
GRANT ALL ON TABLE "public"."profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."profiles" TO "service_role";



GRANT ALL ON TABLE "public"."protocolo_alertas" TO "anon";
GRANT ALL ON TABLE "public"."protocolo_alertas" TO "authenticated";
GRANT ALL ON TABLE "public"."protocolo_alertas" TO "service_role";



GRANT ALL ON TABLE "public"."protocolo_pasos" TO "anon";
GRANT ALL ON TABLE "public"."protocolo_pasos" TO "authenticated";
GRANT ALL ON TABLE "public"."protocolo_pasos" TO "service_role";



GRANT ALL ON TABLE "public"."protocolos" TO "anon";
GRANT ALL ON TABLE "public"."protocolos" TO "authenticated";
GRANT ALL ON TABLE "public"."protocolos" TO "service_role";



GRANT ALL ON TABLE "public"."protocolos_lesion" TO "anon";
GRANT ALL ON TABLE "public"."protocolos_lesion" TO "authenticated";
GRANT ALL ON TABLE "public"."protocolos_lesion" TO "service_role";



GRANT ALL ON TABLE "public"."push_tokens" TO "anon";
GRANT ALL ON TABLE "public"."push_tokens" TO "authenticated";
GRANT ALL ON TABLE "public"."push_tokens" TO "service_role";



GRANT ALL ON TABLE "public"."reconciliaciones_socios" TO "anon";
GRANT ALL ON TABLE "public"."reconciliaciones_socios" TO "authenticated";
GRANT ALL ON TABLE "public"."reconciliaciones_socios" TO "service_role";



GRANT ALL ON TABLE "public"."recordatorio_eventos_envios" TO "service_role";



GRANT ALL ON SEQUENCE "public"."recordatorio_eventos_envios_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."recordatorio_eventos_envios_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."recordatorio_eventos_envios_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."recordatorios_deuda_envios" TO "anon";
GRANT ALL ON TABLE "public"."recordatorios_deuda_envios" TO "authenticated";
GRANT ALL ON TABLE "public"."recordatorios_deuda_envios" TO "service_role";



GRANT ALL ON TABLE "public"."recupero_intentos" TO "service_role";



GRANT ALL ON TABLE "public"."resultados" TO "anon";
GRANT ALL ON TABLE "public"."resultados" TO "authenticated";
GRANT ALL ON TABLE "public"."resultados" TO "service_role";



GRANT ALL ON TABLE "public"."servicios_opcionales" TO "anon";
GRANT ALL ON TABLE "public"."servicios_opcionales" TO "authenticated";
GRANT ALL ON TABLE "public"."servicios_opcionales" TO "service_role";



GRANT ALL ON TABLE "public"."socio_servicios" TO "anon";
GRANT ALL ON TABLE "public"."socio_servicios" TO "authenticated";
GRANT ALL ON TABLE "public"."socio_servicios" TO "service_role";



GRANT ALL ON SEQUENCE "public"."socios_numero_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."socios_numero_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."socios_numero_seq" TO "service_role";



GRANT ALL ON TABLE "public"."socios" TO "anon";
GRANT ALL ON TABLE "public"."socios" TO "authenticated";
GRANT ALL ON TABLE "public"."socios" TO "service_role";



GRANT ALL ON TABLE "public"."socios_secrets" TO "anon";
GRANT ALL ON TABLE "public"."socios_secrets" TO "authenticated";
GRANT ALL ON TABLE "public"."socios_secrets" TO "service_role";



GRANT ALL ON TABLE "public"."solicitudes_baja" TO "anon";
GRANT ALL ON TABLE "public"."solicitudes_baja" TO "authenticated";
GRANT ALL ON TABLE "public"."solicitudes_baja" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_avisos_gestores" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_avisos_jugadores" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_bloques" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_canchas" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_cobros_ajustes" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_config" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_horarios" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_infracciones" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_invitados" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_invitados_intentos" TO "service_role";



GRANT ALL ON SEQUENCE "public"."tenis_invitados_intentos_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."tenis_invitados_intentos_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."tenis_invitados_intentos_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_novedades" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_reserva_jugadores" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_reservas" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_reservas_historial" TO "service_role";



GRANT ALL ON TABLE "public"."tenis_suspensiones" TO "service_role";



GRANT ALL ON TABLE "public"."terminos_aceptaciones" TO "anon";
GRANT ALL ON TABLE "public"."terminos_aceptaciones" TO "authenticated";
GRANT ALL ON TABLE "public"."terminos_aceptaciones" TO "service_role";



GRANT ALL ON TABLE "public"."terminos_versiones" TO "anon";
GRANT ALL ON TABLE "public"."terminos_versiones" TO "authenticated";
GRANT ALL ON TABLE "public"."terminos_versiones" TO "service_role";



GRANT ALL ON TABLE "public"."tutor_verificaciones" TO "anon";
GRANT ALL ON TABLE "public"."tutor_verificaciones" TO "authenticated";
GRANT ALL ON TABLE "public"."tutor_verificaciones" TO "service_role";



GRANT ALL ON TABLE "public"."tutores_menores" TO "anon";
GRANT ALL ON TABLE "public"."tutores_menores" TO "authenticated";
GRANT ALL ON TABLE "public"."tutores_menores" TO "service_role";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";

































-- =============================================================================
-- Storage: buckets and storage.objects policies
-- (not part of the default `supabase db dump`, captured from the local DB)
-- Buckets are infrastructure the app needs in every environment, so they are
-- declared here idempotently; seed.sql repeats them for local resets.
-- =============================================================================

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES
  ('beneficios',         'beneficios',         true,  5242880,  ARRAY['image/jpeg','image/png','image/webp']),
  ('comprobantes',       'comprobantes',       false, 5242880,  ARRAY['application/pdf','image/jpeg','image/png']),
  ('fichajes',           'fichajes',           false, 10485760, ARRAY['application/pdf','image/jpeg','image/png','image/webp']),
  ('legales',            'legales',            true,  10485760, ARRAY['application/pdf']),
  ('noticias-imagenes',  'noticias-imagenes',  true,  10485760, ARRAY['image/jpeg','image/png','image/webp']),
  ('protocolos',         'protocolos',         false, 52428800, ARRAY['application/pdf','image/jpeg','image/jpg','image/png','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']),
  ('socios-fotos',       'socios-fotos',       false, 5242880,  ARRAY['image/jpeg','image/png','image/webp']),
  ('tenis-comprobantes', 'tenis-comprobantes', false, 5242880,  ARRAY['image/jpeg','image/png','application/pdf'])
ON CONFLICT (id) DO NOTHING;

CREATE POLICY beneficios_storage_delete_admin ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND (( SELECT public.get_rol() AS get_rol) = 'admin'::text)));

CREATE POLICY beneficios_storage_delete_rol_beneficios ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND ( SELECT public.tiene_rol_beneficios() AS tiene_rol_beneficios)));

CREATE POLICY beneficios_storage_insert_admin ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'beneficios'::text) AND (( SELECT public.get_rol() AS get_rol) = 'admin'::text)));

CREATE POLICY beneficios_storage_insert_rol_beneficios ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'beneficios'::text) AND ( SELECT public.tiene_rol_beneficios() AS tiene_rol_beneficios)));

CREATE POLICY beneficios_storage_select_admin ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND (( SELECT public.get_rol() AS get_rol) = 'admin'::text)));

CREATE POLICY beneficios_storage_select_rol_beneficios ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND ( SELECT public.tiene_rol_beneficios() AS tiene_rol_beneficios)));

CREATE POLICY beneficios_storage_update_admin ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND (( SELECT public.get_rol() AS get_rol) = 'admin'::text)))
  WITH CHECK (((bucket_id = 'beneficios'::text) AND (( SELECT public.get_rol() AS get_rol) = 'admin'::text)));

CREATE POLICY beneficios_storage_update_rol_beneficios ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'beneficios'::text) AND ( SELECT public.tiene_rol_beneficios() AS tiene_rol_beneficios)))
  WITH CHECK (((bucket_id = 'beneficios'::text) AND ( SELECT public.tiene_rol_beneficios() AS tiene_rol_beneficios)));

CREATE POLICY comprobantes_delete_staff ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'admin'::text]))));

CREATE POLICY comprobantes_insert_own ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'socio'::text) AND ((storage.foldername(name))[1] = (( SELECT public.get_socio_id() AS get_socio_id))::text)));

CREATE POLICY comprobantes_select_own ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'socio'::text) AND ((storage.foldername(name))[1] = (( SELECT public.get_socio_id() AS get_socio_id))::text)));

CREATE POLICY comprobantes_select_staff ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'admin'::text]))));

CREATE POLICY comprobantes_select_tutor ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'tutor'::text) AND ((storage.foldername(name))[1] IN ( SELECT (t.t)::text AS t
   FROM public.tutor_menores_ids() t(t)))));

CREATE POLICY comprobantes_update_own ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'comprobantes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'socio'::text) AND ((storage.foldername(name))[1] = (( SELECT public.get_socio_id() AS get_socio_id))::text)));

CREATE POLICY legales_delete_admin ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'legales'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['admin'::text, 'subcomision'::text]))));

CREATE POLICY legales_insert_admin ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'legales'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['admin'::text, 'subcomision'::text]))));

CREATE POLICY noticias_imagenes_delete_buffet ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'noticias-imagenes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'buffet'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

CREATE POLICY noticias_imagenes_delete_staff ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'noticias-imagenes'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'subcomision'::text, 'admin'::text]))));

CREATE POLICY noticias_imagenes_insert_buffet ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'noticias-imagenes'::text) AND (( SELECT public.get_rol() AS get_rol) = 'buffet'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

CREATE POLICY noticias_imagenes_insert_staff ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'noticias-imagenes'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'subcomision'::text, 'admin'::text]))));

CREATE POLICY noticias_imagenes_update_staff ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'noticias-imagenes'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'subcomision'::text, 'admin'::text]))));

CREATE POLICY protocolos_storage_delete ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'protocolos'::text) AND (EXISTS ( SELECT 1
   FROM public.profiles
  WHERE ((profiles.id = auth.uid()) AND (profiles.rol = 'subcomision'::text))))));

CREATE POLICY protocolos_storage_insert ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'protocolos'::text) AND (EXISTS ( SELECT 1
   FROM public.profiles
  WHERE ((profiles.id = auth.uid()) AND (profiles.rol = 'subcomision'::text))))));

CREATE POLICY protocolos_storage_select ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING ((bucket_id = 'protocolos'::text));

CREATE POLICY socios_fotos_delete_staff ON storage.objects AS PERMISSIVE FOR DELETE TO authenticated
  USING (((bucket_id = 'socios-fotos'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'admin'::text]))));

CREATE POLICY socios_fotos_insert_own ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'socios-fotos'::text) AND ((storage.foldername(name))[1] = (( SELECT public.get_socio_id() AS get_socio_id))::text)));

CREATE POLICY socios_fotos_insert_staff ON storage.objects AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (((bucket_id = 'socios-fotos'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'admin'::text]))));

CREATE POLICY socios_fotos_select ON storage.objects AS PERMISSIVE FOR SELECT TO authenticated
  USING ((bucket_id = 'socios-fotos'::text));

CREATE POLICY socios_fotos_update_own ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'socios-fotos'::text) AND ((storage.foldername(name))[1] = (( SELECT public.get_socio_id() AS get_socio_id))::text)));

CREATE POLICY socios_fotos_update_staff ON storage.objects AS PERMISSIVE FOR UPDATE TO authenticated
  USING (((bucket_id = 'socios-fotos'::text) AND (( SELECT public.get_rol() AS get_rol) = ANY (ARRAY['secretaria'::text, 'admin'::text]))));

