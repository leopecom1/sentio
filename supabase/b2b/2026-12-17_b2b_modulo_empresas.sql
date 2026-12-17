-- =============================================================================
-- B2Better · Módulo B2B «Empresas» · 2026-12-17
-- Crea el módulo completo de empresas (datos laborales, permisos, señales,
-- puntajes, promedios por grupo con mínimo de personas, alertas, turnos y auditoría).
--
-- Reglas de privacidad que este archivo aplica desde el día uno:
--   · RR. HH. nunca lee tablas de salud: solo recibe promedios (b2b_group_snapshots)
--     y siempre por grupo de 5 o más personas. Los grupos chicos se juntan en «Otros».
--   · Cada persona ve y carga únicamente sus propios datos de salud y permisos.
--   · Las notas privadas de sesión las ve solo el psicólogo de la empresa.
--   · Todo lo que hace RR. HH. o un administrador queda en b2b_audit_log.
--
-- Es idempotente: se puede volver a correr sin romper nada.
-- Reversa: 2026-12-17_b2b_modulo_empresas_rollback.sql
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 0. Tipos
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_company_status') THEN
    CREATE TYPE public.b2b_company_status AS ENUM ('pilot', 'active', 'paused', 'ended');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_member_role') THEN
    CREATE TYPE public.b2b_member_role AS ENUM ('employee', 'manager', 'hr', 'company_admin', 'psychologist');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_consent_type') THEN
    CREATE TYPE public.b2b_consent_type AS ENUM ('wearable', 'aggregates', 'care_contact');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_group_type') THEN
    CREATE TYPE public.b2b_group_type AS ENUM ('area', 'shift', 'level', 'company');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_alert_state') THEN
    CREATE TYPE public.b2b_alert_state AS ENUM ('open', 'actioned', 'closed');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'b2b_appointment_state') THEN
    CREATE TYPE public.b2b_appointment_state AS ENUM ('requested', 'scheduled', 'done', 'cancelled');
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 1. Empresas, áreas, turnos, personas, invitaciones
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.companies (
  id                     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name                   text NOT NULL,
  brand_name             text,
  country                text NOT NULL DEFAULT 'EC',
  size_hint              text,
  status                 public.b2b_company_status NOT NULL DEFAULT 'pilot',
  invite_code            text NOT NULL UNIQUE,
  session_quota_month    integer NOT NULL DEFAULT 0,
  individual_quota_month integer NOT NULL DEFAULT 0,
  dpa_signed             boolean NOT NULL DEFAULT false,
  contract_start         date,
  contract_end           date,
  price_month            numeric(10,2) NOT NULL DEFAULT 0,
  min_group_size         integer NOT NULL DEFAULT 5 CHECK (min_group_size >= 5),
  logo_url               text,
  primary_color          text,
  notes                  text,
  created_by             uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at             timestamptz NOT NULL DEFAULT now(),
  updated_at             timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.company_areas (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name        text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.company_shifts (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name        text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.company_members (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id   uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  user_id      uuid NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  role         public.b2b_member_role NOT NULL DEFAULT 'employee',
  display_name text NOT NULL,
  work_email   text,
  area_id      uuid REFERENCES public.company_areas(id) ON DELETE SET NULL,
  shift_id     uuid REFERENCES public.company_shifts(id) ON DELETE SET NULL,
  job_level    text CHECK (job_level IN ('operativo', 'mando_medio', 'gerencia')),
  status       text NOT NULL DEFAULT 'active' CHECK (status IN ('invited', 'active', 'suspended', 'removed')),
  joined_at    timestamptz,
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS company_members_company_idx ON public.company_members (company_id);

CREATE TABLE IF NOT EXISTS public.company_invites (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  email       text NOT NULL,
  role        public.b2b_member_role NOT NULL DEFAULT 'employee',
  area_id     uuid REFERENCES public.company_areas(id) ON DELETE SET NULL,
  shift_id    uuid REFERENCES public.company_shifts(id) ON DELETE SET NULL,
  job_level   text CHECK (job_level IN ('operativo', 'mando_medio', 'gerencia')),
  status      text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'used', 'cancelled')),
  invited_by  uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  used_by     uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  used_at     timestamptz,
  UNIQUE (company_id, email)
);

-- ---------------------------------------------------------------------------
-- 2. Datos de salud (solo de cada persona; nadie de la empresa los lee por tabla)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.b2b_consents (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  company_id    uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  consent_type  public.b2b_consent_type NOT NULL,
  granted       boolean NOT NULL DEFAULT true,
  granted_at    timestamptz NOT NULL DEFAULT now(),
  revoked_at    timestamptz,
  UNIQUE (user_id, company_id, consent_type)
);

CREATE TABLE IF NOT EXISTS public.b2b_wearable_samples (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  source        text NOT NULL CHECK (source IN ('apple_health', 'health_connect', 'manual')),
  day           date NOT NULL,
  sleep_minutes integer,
  hrv_ms        integer,
  resting_hr    integer,
  steps         integer,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, day, source)
);

CREATE TABLE IF NOT EXISTS public.b2b_daily_scores (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  day        date NOT NULL,
  score      integer NOT NULL CHECK (score BETWEEN 0 AND 100),
  state      text NOT NULL CHECK (state IN ('good', 'fair', 'alert')),
  components jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, day)
);

-- ---------------------------------------------------------------------------
-- 3. Lo que sí ve la empresa: promedios por grupo (mínimo 5), alertas, turnos
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.b2b_group_snapshots (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id     uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  week_start     date NOT NULL,
  group_type     public.b2b_group_type NOT NULL,
  group_id       uuid,
  group_name     text NOT NULL,
  n_total        integer NOT NULL CHECK (n_total >= 5),
  n_scored       integer NOT NULL DEFAULT 0,
  n_good         integer NOT NULL DEFAULT 0,
  n_fair         integer NOT NULL DEFAULT 0,
  n_alert        integer NOT NULL DEFAULT 0,
  n_checkin_week integer NOT NULL DEFAULT 0,
  pct_checkin    numeric(5,2) NOT NULL DEFAULT 0,
  n_wearable     integer NOT NULL DEFAULT 0,
  pct_wearable   numeric(5,2) NOT NULL DEFAULT 0,
  pct_alert      numeric(5,2) NOT NULL DEFAULT 0,
  state          text NOT NULL CHECK (state IN ('good', 'fair', 'alert')),
  computed_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE NULLS NOT DISTINCT (company_id, week_start, group_type, group_id)
);

CREATE TABLE IF NOT EXISTS public.b2b_alerts (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id    uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  week_start    date NOT NULL,
  group_type    public.b2b_group_type NOT NULL,
  group_id      uuid,
  group_name    text NOT NULL,
  kind          text NOT NULL CHECK (kind IN ('zone', 'checkin_drop')),
  detail        text NOT NULL,
  weeks_in_zone integer NOT NULL DEFAULT 1,
  suggested     text NOT NULL DEFAULT '',
  state         public.b2b_alert_state NOT NULL DEFAULT 'open',
  action_taken  text,
  opened_at     timestamptz NOT NULL DEFAULT now(),
  closed_at     timestamptz,
  UNIQUE NULLS NOT DISTINCT (company_id, group_type, group_id, kind)
);

CREATE TABLE IF NOT EXISTS public.b2b_appointments (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id     uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  user_id        uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  kind           text NOT NULL CHECK (kind IN ('individual', 'group')),
  group_name     text,
  requested_slots text,
  scheduled_at   timestamptz,
  duration_min   integer NOT NULL DEFAULT 50,
  state          public.b2b_appointment_state NOT NULL DEFAULT 'requested',
  session_done_at timestamptz,
  notes_private  text,
  created_by     uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS b2b_appointments_company_idx ON public.b2b_appointments (company_id, scheduled_at);

CREATE TABLE IF NOT EXISTS public.b2b_audit_log (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id    uuid,
  company_id  uuid REFERENCES public.companies(id) ON DELETE CASCADE,
  action      text NOT NULL,
  target      text,
  meta        jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS b2b_audit_log_company_idx ON public.b2b_audit_log (company_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- 4. Funciones de apoyo (identidad y permisos)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_is_kodevant_admin()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND is_admin = true);
$$;

CREATE OR REPLACE FUNCTION public.b2b_company_role(p_company_id uuid DEFAULT NULL)
RETURNS public.b2b_member_role LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT m.role FROM public.company_members m
  WHERE m.user_id = auth.uid() AND m.status = 'active'
    AND (p_company_id IS NULL OR m.company_id = p_company_id)
  ORDER BY m.created_at DESC LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.b2b_my_company_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT m.company_id FROM public.company_members m
  WHERE m.user_id = auth.uid() AND m.status <> 'removed'
  ORDER BY m.created_at DESC LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.b2b_is_company_admin(p_company_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT public.b2b_is_kodevant_admin()
      OR public.b2b_company_role(p_company_id) IN ('company_admin', 'hr');
$$;

CREATE OR REPLACE FUNCTION public.b2b_is_company_hr(p_company_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT public.b2b_is_kodevant_admin()
      OR public.b2b_company_role(p_company_id) IN ('company_admin', 'hr');
$$;

CREATE OR REPLACE FUNCTION public.b2b_is_company_psychologist(p_company_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT public.b2b_is_kodevant_admin()
      OR public.b2b_company_role(p_company_id) = 'psychologist';
$$;

CREATE OR REPLACE FUNCTION public.b2b_audit(p_action text, p_target text DEFAULT NULL, p_meta jsonb DEFAULT '{}')
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
BEGIN
  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), public.b2b_my_company_id(), p_action, p_target, p_meta);
END $$;

CREATE OR REPLACE FUNCTION public.b2b_new_invite_code()
RETURNS text LANGUAGE plpgsql VOLATILE SET search_path TO public AS $$
DECLARE v text; i int := 0;
BEGIN
  LOOP
    v := upper(substring(md5(random()::text || clock_timestamp()::text) from 1 for 8));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.companies WHERE upper(invite_code) = v);
    i := i + 1;
    IF i > 20 THEN RAISE EXCEPTION 'No se pudo generar un código de invitación'; END IF;
  END LOOP;
  RETURN v;
END $$;

-- ---------------------------------------------------------------------------
-- 5. App: unirse a la empresa, permisos, mi estado, turnos
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_join_company(p_code text, p_display_name text DEFAULT NULL)
RETURNS public.company_members LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE
  v_code   text := upper(trim(p_code));
  v_company public.companies;
  v_email  text;
  v_invite public.company_invites;
  v_name   text;
  v_member public.company_members;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Tenés que iniciar sesión'; END IF;
  IF v_code IS NULL OR v_code = '' THEN RAISE EXCEPTION 'Ingresá el código de tu empresa'; END IF;

  SELECT * INTO v_company FROM public.companies WHERE upper(invite_code) = v_code;
  IF NOT FOUND THEN RAISE EXCEPTION 'El código no corresponde a ninguna empresa'; END IF;
  IF v_company.status NOT IN ('pilot', 'active') THEN RAISE EXCEPTION 'El programa de esta empresa está pausado'; END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = auth.uid();
  SELECT * INTO v_invite FROM public.company_invites
   WHERE company_id = v_company.id AND lower(email) = lower(v_email) AND status = 'pending';

  v_name := COALESCE(nullif(trim(p_display_name), ''),
                     (SELECT full_name FROM public.profiles WHERE id = auth.uid()),
                     split_part(v_email, '@', 1));

  INSERT INTO public.company_members (company_id, user_id, role, display_name, work_email, area_id, shift_id, job_level, status, joined_at)
  VALUES (v_company.id, auth.uid(),
          COALESCE(v_invite.role, 'employee'), v_name, v_email,
          v_invite.area_id, v_invite.shift_id, v_invite.job_level, 'active', now())
  ON CONFLICT (user_id) DO UPDATE SET
    status = 'active', joined_at = now(), updated_at = now(),
    role = CASE WHEN company_members.status = 'removed' THEN EXCLUDED.role ELSE company_members.role END,
    area_id = COALESCE(company_members.area_id, EXCLUDED.area_id),
    shift_id = COALESCE(company_members.shift_id, EXCLUDED.shift_id),
    display_name = COALESCE(nullif(trim(p_display_name), ''), company_members.display_name)
  RETURNING * INTO v_member;

  UPDATE public.company_invites SET status = 'used', used_by = auth.uid(), used_at = now()
   WHERE company_id = v_company.id AND lower(email) = lower(v_email) AND status = 'pending';

  UPDATE public.profiles SET onboarding_completed = true, full_name = COALESCE(nullif(trim(p_display_name), ''), full_name)
   WHERE id = auth.uid();

  PERFORM public.b2b_audit('member_joined', v_company.id::text, jsonb_build_object('company', v_company.name));
  RETURN v_member;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_my_company()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_member public.company_members; v_company public.companies;
BEGIN
  SELECT * INTO v_member FROM public.company_members WHERE user_id = auth.uid() AND status <> 'removed'
   ORDER BY created_at DESC LIMIT 1;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO v_company FROM public.companies WHERE id = v_member.company_id;
  RETURN jsonb_build_object(
    'company', to_jsonb(v_company) - 'notes',
    'membership', to_jsonb(v_member),
    'area', (SELECT to_jsonb(a) - 'company_id' FROM public.company_areas a WHERE a.id = v_member.area_id),
    'shift', (SELECT to_jsonb(s) - 'company_id' FROM public.company_shifts s WHERE s.id = v_member.shift_id),
    'consents', (SELECT coalesce(jsonb_agg(jsonb_build_object('type', c.consent_type, 'granted', c.granted, 'at', c.granted_at)), '[]')
                   FROM public.b2b_consents c WHERE c.user_id = auth.uid() AND c.company_id = v_member.company_id AND c.granted)
  );
END $$;

CREATE OR REPLACE FUNCTION public.b2b_set_consent(p_type public.b2b_consent_type, p_granted boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_company uuid := public.b2b_my_company_id();
BEGIN
  IF v_company IS NULL THEN RAISE EXCEPTION 'No pertenecés a ninguna empresa'; END IF;
  INSERT INTO public.b2b_consents (user_id, company_id, consent_type, granted, granted_at, revoked_at)
  VALUES (auth.uid(), v_company, p_type, p_granted, CASE WHEN p_granted THEN now() ELSE NULL END, CASE WHEN p_granted THEN NULL ELSE now() END)
  ON CONFLICT (user_id, company_id, consent_type) DO UPDATE SET
    granted = EXCLUDED.granted, granted_at = EXCLUDED.granted_at, revoked_at = EXCLUDED.revoked_at;
  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), v_company, 'consent_changed', p_type::text, jsonb_build_object('granted', p_granted));
END $$;

CREATE OR REPLACE FUNCTION public.b2b_my_status()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_uid uuid := auth.uid(); v_day date;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Tenés que iniciar sesión'; END IF;
  v_day := (now() AT TIME ZONE COALESCE((SELECT timezone FROM public.profiles WHERE id = v_uid), 'America/Guayaquil'))::date;
  RETURN jsonb_build_object(
    'today', v_day,
    'today_checkin', EXISTS (SELECT 1 FROM public.checkins WHERE user_id = v_uid AND (created_at AT TIME ZONE 'America/Guayaquil')::date = v_day),
    'today_score', (SELECT to_jsonb(s) FROM public.b2b_daily_scores s WHERE s.user_id = v_uid AND s.day = v_day),
    'latest_score', (SELECT to_jsonb(s) FROM public.b2b_daily_scores s WHERE s.user_id = v_uid ORDER BY s.day DESC LIMIT 1),
    'trend', COALESCE((SELECT jsonb_agg(jsonb_build_object('day', s.day, 'score', s.score, 'state', s.state) ORDER BY s.day)
                        FROM public.b2b_daily_scores s WHERE s.user_id = v_uid AND s.day >= v_day - 13), '[]'),
    'checkin_week', (SELECT count(DISTINCT (c.created_at AT TIME ZONE 'America/Guayaquil')::date) FROM public.checkins c
                      WHERE c.user_id = v_uid AND c.created_at >= now() - interval '7 days'),
    'wearable', (SELECT to_jsonb(w) - 'user_id' - 'id' FROM public.b2b_wearable_samples w
                  WHERE w.user_id = v_uid AND w.day = v_day),
    'wearable_week_avg_sleep_min', (SELECT avg(sleep_minutes)::int FROM public.b2b_wearable_samples w
                                     WHERE w.user_id = v_uid AND w.day BETWEEN v_day - 6 AND v_day AND w.sleep_minutes IS NOT NULL)
  );
END $$;

CREATE OR REPLACE FUNCTION public.b2b_request_appointment(p_kind text, p_slots text, p_group_name text DEFAULT NULL)
RETURNS public.b2b_appointments LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_company uuid := public.b2b_my_company_id(); v_row public.b2b_appointments;
BEGIN
  IF v_company IS NULL THEN RAISE EXCEPTION 'No pertenecés a ninguna empresa'; END IF;
  INSERT INTO public.b2b_appointments (company_id, user_id, kind, group_name, requested_slots, created_by)
  VALUES (v_company, auth.uid(), p_kind, p_group_name, p_slots, auth.uid())
  RETURNING * INTO v_row;
  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), v_company, 'appointment_requested', v_row.id::text, jsonb_build_object('kind', p_kind));
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_my_appointments()
RETURNS SETOF public.b2b_appointments LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT * FROM public.b2b_appointments WHERE user_id = auth.uid() ORDER BY coalesce(scheduled_at, created_at) DESC;
$$;

CREATE OR REPLACE FUNCTION public.b2b_psychologist_appointments()
RETURNS SETOF jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT jsonb_build_object(
    'id', a.id, 'kind', a.kind, 'group_name', a.group_name, 'requested_slots', a.requested_slots,
    'scheduled_at', a.scheduled_at, 'duration_min', a.duration_min, 'state', a.state, 'notes_private', a.notes_private,
    'person', CASE WHEN public.b2b_is_kodevant_admin() THEN NULL ELSE m.display_name END,
    'area', ar.name, 'shift', sh.name)
  FROM public.b2b_appointments a
  JOIN public.companies c ON c.id = a.company_id
  LEFT JOIN public.company_members m ON m.user_id = a.user_id
  LEFT JOIN public.company_areas ar ON ar.id = m.area_id
  LEFT JOIN public.company_shifts sh ON sh.id = m.shift_id
  WHERE public.b2b_is_company_psychologist(a.company_id)
    AND (a.user_id IS NULL OR EXISTS (
      SELECT 1 FROM public.b2b_consents k WHERE k.user_id = a.user_id AND k.company_id = a.company_id
        AND k.consent_type = 'care_contact' AND k.granted))
  ORDER BY coalesce(a.scheduled_at, a.created_at);
$$;

CREATE OR REPLACE FUNCTION public.b2b_set_appointment(p_id uuid, p_state public.b2b_appointment_state DEFAULT NULL,
  p_scheduled_at timestamptz DEFAULT NULL, p_notes text DEFAULT NULL, p_duration int DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_app public.b2b_appointments; v_is_psic boolean;
BEGIN
  SELECT * INTO v_app FROM public.b2b_appointments WHERE id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Turno inexistente'; END IF;
  v_is_psic := public.b2b_is_company_psychologist(v_app.company_id);
  IF NOT v_is_psic AND v_app.user_id <> auth.uid() THEN RAISE EXCEPTION 'Sin permiso sobre este turno'; END IF;

  IF v_is_psic THEN
    UPDATE public.b2b_appointments SET
      state = COALESCE(p_state, state), scheduled_at = COALESCE(p_scheduled_at, scheduled_at),
      duration_min = COALESCE(p_duration, duration_min),
      notes_private = CASE WHEN p_notes IS NULL THEN notes_private ELSE p_notes END,
      session_done_at = CASE WHEN p_state = 'done' THEN coalesce(session_done_at, now()) ELSE session_done_at END,
      updated_at = now()
    WHERE id = p_id;
    PERFORM public.b2b_audit('appointment_updated', p_id::text, jsonb_build_object('state', COALESCE(p_state::text, v_app.state::text)));
  ELSE
    -- La persona solo puede cancelar su propio turno
    UPDATE public.b2b_appointments SET state = 'cancelled', updated_at = now()
    WHERE id = p_id AND state IN ('requested', 'scheduled');
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 6. Administración (Kodevant y administradores de empresa)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_admin_create_company(p_name text, p_brand text DEFAULT NULL, p_country text DEFAULT 'EC',
  p_status public.b2b_company_status DEFAULT 'pilot', p_quota int DEFAULT 0, p_ind_quota int DEFAULT 0,
  p_dpa boolean DEFAULT false, p_start date DEFAULT NULL, p_end date DEFAULT NULL, p_price numeric DEFAULT 0,
  p_size text DEFAULT NULL, p_notes text DEFAULT NULL, p_color text DEFAULT NULL)
RETURNS public.companies LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_row public.companies;
BEGIN
  IF NOT public.b2b_is_kodevant_admin() THEN RAISE EXCEPTION 'Solo Kodevant'; END IF;
  INSERT INTO public.companies (name, brand_name, country, status, invite_code, session_quota_month, individual_quota_month,
    dpa_signed, contract_start, contract_end, price_month, size_hint, notes, primary_color, created_by)
  VALUES (trim(p_name), nullif(trim(p_brand), ''), p_country, p_status, public.b2b_new_invite_code(), p_quota, p_ind_quota,
    p_dpa, p_start, p_end, p_price, p_size, p_notes, p_color, auth.uid())
  RETURNING * INTO v_row;
  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), v_row.id, 'company_created', v_row.id::text, jsonb_build_object('name', v_row.name));
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_update_company(p_id uuid, p_name text DEFAULT NULL, p_brand text DEFAULT NULL,
  p_status public.b2b_company_status DEFAULT NULL, p_quota int DEFAULT NULL, p_ind_quota int DEFAULT NULL,
  p_dpa boolean DEFAULT NULL, p_start date DEFAULT NULL, p_end date DEFAULT NULL, p_price numeric DEFAULT NULL,
  p_size text DEFAULT NULL, p_notes text DEFAULT NULL, p_color text DEFAULT NULL, p_logo text DEFAULT NULL,
  p_new_code boolean DEFAULT false)
RETURNS public.companies LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_row public.companies;
BEGIN
  SELECT * INTO v_row FROM public.companies WHERE id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Empresa inexistente'; END IF;
  IF NOT (public.b2b_is_kodevant_admin() OR public.b2b_company_role(p_id) = 'company_admin') THEN
    RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  IF NOT public.b2b_is_kodevant_admin() THEN
    -- El administrador de la empresa solo cambia su marca; el resto es de Kodevant
    UPDATE public.companies SET brand_name = COALESCE(p_brand, brand_name), logo_url = CASE WHEN p_logo IS NULL THEN logo_url ELSE p_logo END,
      primary_color = COALESCE(p_color, primary_color), updated_at = now() WHERE id = p_id RETURNING * INTO v_row;
  ELSE
    UPDATE public.companies SET
      name = COALESCE(p_name, name), brand_name = CASE WHEN p_brand IS NULL THEN brand_name ELSE nullif(trim(p_brand), '') END,
      status = COALESCE(p_status, status), session_quota_month = COALESCE(p_quota, session_quota_month),
      individual_quota_month = COALESCE(p_ind_quota, individual_quota_month), dpa_signed = COALESCE(p_dpa, dpa_signed),
      contract_start = CASE WHEN p_start IS NULL THEN contract_start ELSE p_start END,
      contract_end = CASE WHEN p_end IS NULL THEN contract_end ELSE p_end END,
      price_month = COALESCE(p_price, price_month), size_hint = COALESCE(p_size, size_hint), notes = COALESCE(p_notes, notes),
      primary_color = COALESCE(p_color, primary_color), logo_url = CASE WHEN p_logo IS NULL THEN logo_url ELSE p_logo END,
      invite_code = CASE WHEN p_new_code THEN public.b2b_new_invite_code() ELSE invite_code END,
      updated_at = now()
    WHERE id = p_id RETURNING * INTO v_row;
  END IF;
  PERFORM public.b2b_audit('company_updated', p_id::text, jsonb_build_object('by_kodevant', public.b2b_is_kodevant_admin()));
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_create_group(p_company_id uuid, p_kind text, p_name text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_id uuid;
BEGIN
  IF NOT public.b2b_is_company_admin(p_company_id) THEN RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  IF p_kind = 'area' THEN
    INSERT INTO public.company_areas (company_id, name) VALUES (p_company_id, trim(p_name)) ON CONFLICT (company_id, name) DO UPDATE SET name = EXCLUDED.name RETURNING id INTO v_id;
  ELSIF p_kind = 'shift' THEN
    INSERT INTO public.company_shifts (company_id, name) VALUES (p_company_id, trim(p_name)) ON CONFLICT (company_id, name) DO UPDATE SET name = EXCLUDED.name RETURNING id INTO v_id;
  ELSE RAISE EXCEPTION 'Tipo de grupo inválido'; END IF;
  PERFORM public.b2b_audit('group_created', v_id::text, jsonb_build_object('kind', p_kind, 'name', p_name));
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_delete_group(p_company_id uuid, p_kind text, p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
BEGIN
  IF NOT public.b2b_is_company_admin(p_company_id) THEN RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  IF p_kind = 'area' THEN DELETE FROM public.company_areas WHERE id = p_id AND company_id = p_company_id;
  ELSIF p_kind = 'shift' THEN DELETE FROM public.company_shifts WHERE id = p_id AND company_id = p_company_id;
  ELSE RAISE EXCEPTION 'Tipo de grupo inválido'; END IF;
  PERFORM public.b2b_audit('group_deleted', p_id::text, jsonb_build_object('kind', p_kind));
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_invite(p_company_id uuid, p_email text, p_role public.b2b_member_role DEFAULT 'employee',
  p_area_id uuid DEFAULT NULL, p_shift_id uuid DEFAULT NULL, p_job_level text DEFAULT NULL, p_name text DEFAULT NULL)
RETURNS public.company_invites LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_row public.company_invites;
BEGIN
  IF NOT public.b2b_is_company_admin(p_company_id) THEN RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  IF p_role IN ('company_admin') AND NOT public.b2b_is_kodevant_admin() THEN RAISE EXCEPTION 'Solo Kodevant nombra administradores'; END IF;
  INSERT INTO public.company_invites (company_id, email, role, area_id, shift_id, job_level, invited_by)
  VALUES (p_company_id, lower(trim(p_email)), p_role, p_area_id, p_shift_id, p_job_level, auth.uid())
  ON CONFLICT (company_id, email) DO UPDATE SET status = 'pending', role = EXCLUDED.role, area_id = EXCLUDED.area_id,
    shift_id = EXCLUDED.shift_id, job_level = EXCLUDED.job_level, used_at = NULL, used_by = NULL
  RETURNING * INTO v_row;
  PERFORM public.b2b_audit('invite_created', v_row.id::text, jsonb_build_object('role', p_role::text, 'named', p_name IS NOT NULL));
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_list_members(p_company_id uuid)
RETURNS SETOF public.company_members LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT m.* FROM public.company_members m
  WHERE m.company_id = p_company_id AND public.b2b_is_company_admin(p_company_id)
  ORDER BY m.status, m.display_name;
$$;

CREATE OR REPLACE FUNCTION public.b2b_admin_list_invites(p_company_id uuid)
RETURNS SETOF public.company_invites LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT i.* FROM public.company_invites i
  WHERE i.company_id = p_company_id AND public.b2b_is_company_admin(p_company_id)
  ORDER BY i.status, i.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.b2b_admin_set_member(p_company_id uuid, p_member_id uuid,
  p_area_id uuid DEFAULT NULL, p_shift_id uuid DEFAULT NULL, p_job_level text DEFAULT NULL,
  p_role public.b2b_member_role DEFAULT NULL, p_status text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_member public.company_members;
BEGIN
  SELECT * INTO v_member FROM public.company_members WHERE id = p_member_id AND company_id = p_company_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Persona inexistente'; END IF;
  IF NOT public.b2b_is_company_admin(p_company_id) THEN RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  IF p_role IS NOT NULL AND NOT public.b2b_is_kodevant_admin() AND p_role <> v_member.role THEN
    RAISE EXCEPTION 'Solo Kodevant cambia roles'; END IF;
  UPDATE public.company_members SET
    area_id = CASE WHEN p_area_id IS NULL THEN area_id ELSE p_area_id END,
    shift_id = CASE WHEN p_shift_id IS NULL THEN shift_id ELSE p_shift_id END,
    job_level = COALESCE(p_job_level, job_level),
    role = COALESCE(p_role, role),
    status = COALESCE(p_status, status),
    updated_at = now()
  WHERE id = p_member_id;
  PERFORM public.b2b_audit('member_updated', p_member_id::text,
    jsonb_build_object('status', p_status, 'role', p_role::text, 'area', p_area_id, 'shift', p_shift_id));
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_list_companies()
RETURNS SETOF public.companies LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT * FROM public.companies WHERE public.b2b_is_kodevant_admin() ORDER BY created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.b2b_admin_company_detail(p_company_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_company public.companies; v_counts jsonb;
BEGIN
  SELECT * INTO v_company FROM public.companies WHERE id = p_company_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Empresa inexistente'; END IF;
  IF NOT public.b2b_is_company_admin(p_company_id) THEN RAISE EXCEPTION 'Sin permiso sobre esta empresa'; END IF;
  SELECT jsonb_build_object(
    'members_total', count(*),
    'members_active', count(*) FILTER (WHERE status = 'active'),
    'with_area', count(*) FILTER (WHERE status = 'active' AND area_id IS NOT NULL),
    'with_shift', count(*) FILTER (WHERE status = 'active' AND shift_id IS NOT NULL),
    'hr_users', count(*) FILTER (WHERE role IN ('hr', 'company_admin')),
    'psychologists', count(*) FILTER (WHERE role = 'psychologist'),
    'consent_wearable', (SELECT count(*) FROM public.b2b_consents k WHERE k.company_id = p_company_id AND k.consent_type = 'wearable' AND k.granted),
    'consent_care', (SELECT count(*) FROM public.b2b_consents k WHERE k.company_id = p_company_id AND k.consent_type = 'care_contact' AND k.granted)
  ) INTO v_counts FROM public.company_members WHERE company_id = p_company_id;
  RETURN jsonb_build_object(
    'company', to_jsonb(v_company),
    'counts', v_counts,
    'areas', (SELECT coalesce(jsonb_agg(to_jsonb(a) - 'company_id' ORDER BY a.name), '[]') FROM public.company_areas a WHERE a.company_id = p_company_id),
    'shifts', (SELECT coalesce(jsonb_agg(to_jsonb(s) - 'company_id' ORDER BY s.name), '[]') FROM public.company_shifts s WHERE s.company_id = p_company_id)
  );
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_panel_access()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_uid uuid := auth.uid(); v_admin boolean; v_member public.company_members;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('kodevant', false, 'role', NULL, 'company_id', NULL); END IF;
  v_admin := public.b2b_is_kodevant_admin();
  SELECT * INTO v_member FROM public.company_members WHERE user_id = v_uid AND status = 'active' ORDER BY created_at DESC LIMIT 1;
  IF v_admin THEN
    RETURN jsonb_build_object('kodevant', true, 'role', 'kodevant', 'company_id', v_member.company_id, 'company_name',
      (SELECT name FROM public.companies WHERE id = v_member.company_id));
  END IF;
  IF NOT FOUND OR v_member.role NOT IN ('hr', 'company_admin', 'psychologist') THEN
    RETURN jsonb_build_object('kodevant', false, 'role', NULL, 'company_id', NULL);
  END IF;
  RETURN jsonb_build_object('kodevant', false, 'role', v_member.role, 'company_id', v_member.company_id,
    'company_name', (SELECT name FROM public.companies WHERE id = v_member.company_id));
END $$;

-- ---------------------------------------------------------------------------
-- 7. Cálculo nocturno: puntaje por persona (regla escrita) y promedios por grupo
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_compute_daily_scores(p_day date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE
  v_day date := COALESCE(p_day, (now() AT TIME ZONE 'America/Guayaquil')::date - 1);
  v_n integer := 0;
  r record;
  v_score numeric; v_state text; v_comp jsonb;
  v_sleep int; v_hrv int; v_rhr int; v_hrv_base numeric; v_rhr_base numeric;
BEGIN
  -- Regla escrita (no es un modelo opaco): base 50; energía ±8 por punto; estrés ∓10 por punto;
  -- claridad y motivación ±4; el reloj solo ajusta (sueño corto −6/−3, HRV bajo −4, ritmo en reposo alto −3).
  FOR r IN
    SELECT m.user_id, c.energy_level, c.stress_level, c.mental_clarity, c.motivation_level,
           w.sleep_minutes, w.hrv_ms, w.resting_hr
    FROM public.company_members m
    LEFT JOIN LATERAL (
      SELECT energy_level, stress_level, mental_clarity, motivation_level FROM public.checkins k
      WHERE k.user_id = m.user_id AND (k.created_at AT TIME ZONE 'America/Guayaquil')::date = v_day
      ORDER BY k.created_at DESC LIMIT 1) c ON true
    LEFT JOIN LATERAL (
      SELECT sleep_minutes, hrv_ms, resting_hr FROM public.b2b_wearable_samples w
      WHERE w.user_id = m.user_id AND w.day = v_day AND w.source <> 'manual' LIMIT 1) w ON true
    WHERE m.status = 'active'
  LOOP
    IF r.energy_level IS NULL THEN CONTINUE; END IF;  -- sin check-in no hay puntaje del día
    v_score := 50 + (r.energy_level - 3) * 8 - (r.stress_level - 3) * 10;
    v_comp := jsonb_build_object('base', 50, 'energy', (r.energy_level - 3) * 8, 'stress', -(r.stress_level - 3) * 10);
    IF r.mental_clarity IS NOT NULL THEN v_score := v_score + (r.mental_clarity - 3) * 4; v_comp := v_comp || jsonb_build_object('clarity', (r.mental_clarity - 3) * 4); END IF;
    IF r.motivation_level IS NOT NULL THEN v_score := v_score + (r.motivation_level - 3) * 4; v_comp := v_comp || jsonb_build_object('motivation', (r.motivation_level - 3) * 4); END IF;
    IF r.sleep_minutes IS NOT NULL OR r.hrv_ms IS NOT NULL OR r.resting_hr IS NOT NULL THEN
      v_sleep := r.sleep_minutes; v_hrv := r.hrv_ms; v_rhr := r.resting_hr;
      v_hrv_base := (SELECT avg(hrv_ms) FROM public.b2b_wearable_samples x WHERE x.user_id = r.user_id AND x.day BETWEEN v_day - 30 AND v_day - 1 AND x.hrv_ms IS NOT NULL AND x.day <> v_day);
      v_rhr_base := (SELECT avg(resting_hr) FROM public.b2b_wearable_samples x WHERE x.user_id = r.user_id AND x.day BETWEEN v_day - 30 AND v_day - 1 AND x.resting_hr IS NOT NULL AND x.day <> v_day);
      IF v_sleep IS NOT NULL THEN
        v_comp := v_comp || jsonb_build_object('sleep', CASE WHEN v_sleep < 360 THEN -6 WHEN v_sleep < 420 THEN -3 ELSE 0 END);
        v_score := v_score + CASE WHEN v_sleep < 360 THEN -6 WHEN v_sleep < 420 THEN -3 ELSE 0 END;
      END IF;
      IF v_hrv IS NOT NULL AND v_hrv_base IS NOT NULL AND v_hrv < v_hrv_base * 0.8 THEN
        v_score := v_score - 4; v_comp := v_comp || jsonb_build_object('hrv', -4);
      END IF;
      IF v_rhr IS NOT NULL AND v_rhr_base IS NOT NULL AND v_rhr > v_rhr_base * 1.1 THEN
        v_score := v_score - 3; v_comp := v_comp || jsonb_build_object('resting_hr', -3);
      END IF;
    END IF;
    v_score := greatest(0, least(100, round(v_score)));
    v_state := CASE WHEN v_score >= 67 THEN 'good' WHEN v_score >= 45 THEN 'fair' ELSE 'alert' END;
    INSERT INTO public.b2b_daily_scores (user_id, day, score, state, components)
    VALUES (r.user_id, v_day, v_score::int, v_state, v_comp)
    ON CONFLICT (user_id, day) DO UPDATE SET score = EXCLUDED.score, state = EXCLUDED.state, components = EXCLUDED.components;
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_compute_snapshots(p_week_start date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE
  v_week date := COALESCE(p_week_start, date_trunc('week', (now() AT TIME ZONE 'America/Guayaquil')::date)::date - 7);
  v_min integer; v_n integer := 0;
  v_company record;
  v_members jsonb; v_row record;
  v_total int; v_scored int; v_good int; v_fair int; v_alert int; v_chk int; v_wear int;
  v_pct_alert numeric; v_state text; v_prev numeric; v_pct_chk numeric;
BEGIN
  FOR v_company IN SELECT * FROM public.companies WHERE status <> 'ended' LOOP
    v_min := v_company.min_group_size;
    IF v_company.status = 'paused' THEN CONTINUE; END IF;

    -- Estado semanal por persona (promedio de sus días con puntaje)
    CREATE TEMP TABLE IF NOT EXISTS b2b_tmp_week (
      member_id uuid, user_id uuid, area_id uuid, shift_id uuid, job_level text, status text, company_id uuid,
      week_score numeric, checkins int, samples int, consent_wearable boolean);
    TRUNCATE b2b_tmp_week;
    INSERT INTO b2b_tmp_week
    SELECT m.id AS member_id, m.user_id, m.area_id, m.shift_id, m.job_level, m.status, m.company_id,
      (SELECT round(avg(s.score)) FROM public.b2b_daily_scores s WHERE s.user_id = m.user_id AND s.day BETWEEN v_week AND v_week + 6) AS week_score,
      (SELECT count(DISTINCT (c.created_at AT TIME ZONE 'America/Guayaquil')::date) FROM public.checkins c
         WHERE c.user_id = m.user_id AND (c.created_at AT TIME ZONE 'America/Guayaquil')::date BETWEEN v_week AND v_week + 6) AS checkins,
      (SELECT count(*) FROM public.b2b_wearable_samples w WHERE w.user_id = m.user_id AND w.day BETWEEN v_week AND v_week + 6 AND w.source <> 'manual') AS samples,
      EXISTS (SELECT 1 FROM public.b2b_consents k WHERE k.user_id = m.user_id AND k.company_id = m.company_id AND k.consent_type = 'wearable' AND k.granted) AS consent_wearable
    FROM public.company_members m WHERE m.company_id = v_company.id AND m.status = 'active';


    -- Un «grupo» por cada tipo; los chicos se juntan en «Otros»
    FOR v_row IN
      SELECT g.gtype, g.gid, g.gname FROM (
        SELECT 'area'::public.b2b_group_type AS gtype, a.id AS gid, a.name AS gname FROM public.company_areas a WHERE a.company_id = v_company.id
        UNION ALL SELECT 'shift', s.id, s.name FROM public.company_shifts s WHERE s.company_id = v_company.id
        UNION ALL SELECT 'level', md5(l)::uuid, l FROM unnest(ARRAY['operativo', 'mando_medio', 'gerencia']) AS l
      ) g
    LOOP
      -- Grupos nombrados con 5 o más
      FOR v_members IN
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'mid', t.member_id, 'score', t.week_score, 'chk', t.checkins, 'wear', (t.samples > 0 AND t.consent_wearable))), '[]')
        FROM b2b_tmp_week t
        WHERE (v_row.gtype = 'area' AND t.area_id = v_row.gid) OR (v_row.gtype = 'shift' AND t.shift_id = v_row.gid)
           OR (v_row.gtype = 'level' AND t.job_level = v_row.gname)
      LOOP
        PERFORM public.b2b_store_group_snapshot(v_company.id, v_week, v_row.gtype, v_row.gid, v_row.gname, v_members, v_min);
      END LOOP;
    END LOOP;

    -- «Otros»: área/turno sin asignar o grupos chicos (juntos), solo si suman 5 o más
    FOR v_row IN SELECT unnest(ARRAY['area', 'shift', 'level']::public.b2b_group_type[]) AS gtype LOOP
      FOR v_members IN
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'mid', t.member_id, 'score', t.week_score, 'chk', t.checkins, 'wear', (t.samples > 0 AND t.consent_wearable))), '[]')
        FROM b2b_tmp_week t
        WHERE (v_row.gtype = 'area' AND t.area_id IS NULL) OR (v_row.gtype = 'shift' AND t.shift_id IS NULL) OR (v_row.gtype = 'level' AND t.job_level IS NULL)
      LOOP
        PERFORM public.b2b_store_group_snapshot(v_company.id, v_week, v_row.gtype, NULL, 'Otros', v_members, v_min);
      END LOOP;
    END LOOP;

    -- Empresa completa
    FOR v_members IN
      SELECT coalesce(jsonb_agg(jsonb_build_object(
        'mid', t.member_id, 'score', t.week_score, 'chk', t.checkins, 'wear', (t.samples > 0 AND t.consent_wearable))), '[]')
      FROM b2b_tmp_week t
    LOOP
      PERFORM public.b2b_store_group_snapshot(v_company.id, v_week, 'company', NULL, v_company.name, v_members, v_min);
    END LOOP;
    v_n := v_n + 1;
  END LOOP;
  DROP TABLE IF EXISTS b2b_tmp_week;
  RETURN v_n;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_store_group_snapshot(p_company uuid, p_week date, p_gtype public.b2b_group_type,
  p_gid uuid, p_gname text, p_members jsonb, p_min int)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE
  v_total int := jsonb_array_length(p_members);
  v_scored int; v_good int; v_fair int; v_alert int; v_chk int; v_wear int;
  v_pct_alert numeric; v_pct_chk numeric; v_pct_wear numeric; v_state text;
  v_prev numeric; v_open public.b2b_alerts; v_open2 public.b2b_alerts;
BEGIN
  IF v_total < p_min THEN RETURN; END IF;  -- regla dura: nunca menos de 5
  SELECT count(*) FILTER (WHERE (e->>'score')::int IS NOT NULL),
         count(*) FILTER (WHERE (e->>'score')::int >= 67),
         count(*) FILTER (WHERE (e->>'score')::int >= 45 AND (e->>'score')::int < 67),
         count(*) FILTER (WHERE (e->>'score')::int < 45),
         count(*) FILTER (WHERE (e->>'chk')::int > 0),
         count(*) FILTER (WHERE (e->>'wear')::boolean)
    INTO v_scored, v_good, v_fair, v_alert, v_chk, v_wear
  FROM jsonb_array_elements(p_members) e;
  v_pct_alert := round(100.0 * v_alert / v_total, 2);
  v_pct_chk := round(100.0 * v_chk / v_total, 2);
  v_pct_wear := round(100.0 * v_wear / v_total, 2);
  v_state := CASE WHEN v_pct_alert >= 35 THEN 'alert' WHEN v_pct_alert >= 20 THEN 'fair' ELSE 'good' END;

  INSERT INTO public.b2b_group_snapshots (company_id, week_start, group_type, group_id, group_name, n_total, n_scored,
    n_good, n_fair, n_alert, n_checkin_week, pct_checkin, n_wearable, pct_wearable, pct_alert, state)
  VALUES (p_company, p_week, p_gtype, p_gid, p_gname, v_total, v_scored, v_good, v_fair, v_alert, v_chk, v_pct_chk, v_wear, v_pct_wear, v_pct_alert, v_state)
  ON CONFLICT (company_id, week_start, group_type, group_id) DO UPDATE SET
    group_name = EXCLUDED.group_name, n_total = EXCLUDED.n_total, n_scored = EXCLUDED.n_scored, n_good = EXCLUDED.n_good, n_fair = EXCLUDED.n_fair,
    n_alert = EXCLUDED.n_alert, n_checkin_week = EXCLUDED.n_checkin_week, pct_checkin = EXCLUDED.pct_checkin,
    n_wearable = EXCLUDED.n_wearable, pct_wearable = EXCLUDED.pct_wearable, pct_alert = EXCLUDED.pct_alert,
    state = EXCLUDED.state, computed_at = now();

  -- Alertas colectivas (nunca por persona)
  IF v_pct_alert >= 35 THEN
    SELECT * INTO v_open FROM public.b2b_alerts a
     WHERE a.company_id = p_company AND a.group_type = p_gtype AND a.group_id IS NOT DISTINCT FROM p_gid AND a.kind = 'zone' AND a.state <> 'closed';
    INSERT INTO public.b2b_alerts (company_id, week_start, group_type, group_id, group_name, kind, detail, weeks_in_zone, suggested)
    VALUES (p_company, p_week, p_gtype, p_gid, p_gname, 'zone',
            format('%s %% de su gente en zona de alerta esta semana.', v_pct_alert),
            CASE WHEN v_open.week_start = p_week THEN v_open.weeks_in_zone ELSE COALESCE(v_open.weeks_in_zone, 0) + 1 END,
            CASE WHEN p_gtype = 'company' THEN 'Revisar el plan de sesiones grupales con el psicólogo.' ELSE 'Proponer una sesión grupal para este grupo.' END)
    ON CONFLICT (company_id, group_type, group_id, kind) DO UPDATE SET
      week_start = EXCLUDED.week_start, detail = EXCLUDED.detail, weeks_in_zone = EXCLUDED.weeks_in_zone,
      state = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN 'open' ELSE public.b2b_alerts.state END,
      opened_at = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN now() ELSE public.b2b_alerts.opened_at END,
      closed_at = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN NULL ELSE public.b2b_alerts.closed_at END;
  END IF;

  SELECT pct_checkin INTO v_prev FROM public.b2b_group_snapshots s
   WHERE s.company_id = p_company AND s.week_start = p_week - 7 AND s.group_type = p_gtype AND s.group_id IS NOT DISTINCT FROM p_gid;
  IF v_prev IS NOT NULL AND v_pct_chk <= v_prev - 20 AND v_pct_chk < 60 THEN
    SELECT * INTO v_open2 FROM public.b2b_alerts a
     WHERE a.company_id = p_company AND a.group_type = p_gtype AND a.group_id IS NOT DISTINCT FROM p_gid AND a.kind = 'checkin_drop' AND a.state <> 'closed';
    INSERT INTO public.b2b_alerts (company_id, week_start, group_type, group_id, group_name, kind, detail, weeks_in_zone, suggested)
    VALUES (p_company, p_week, p_gtype, p_gid, p_gname, 'checkin_drop',
            format('El check-in bajó de %s %% a %s %% en una semana.', v_prev, v_pct_chk),
            CASE WHEN v_open2.week_start = p_week THEN v_open2.weeks_in_zone ELSE COALESCE(v_open2.weeks_in_zone, 0) + 1 END, 'Enviar un recordatorio amable al grupo.')
    ON CONFLICT (company_id, group_type, group_id, kind) DO UPDATE SET
      week_start = EXCLUDED.week_start, detail = EXCLUDED.detail, weeks_in_zone = EXCLUDED.weeks_in_zone,
      state = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN 'open' ELSE public.b2b_alerts.state END,
      opened_at = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN now() ELSE public.b2b_alerts.opened_at END,
      closed_at = CASE WHEN public.b2b_alerts.state = 'closed' AND public.b2b_alerts.week_start <> EXCLUDED.week_start THEN NULL ELSE public.b2b_alerts.closed_at END;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 8. Lo que consulta RR. HH. (solo promedios; nunca personas)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_hr_overview(p_company_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_company uuid := COALESCE(p_company_id, public.b2b_my_company_id());
  v_latest date; v_company_row public.companies; v_comp public.b2b_group_snapshots;
BEGIN
  IF v_company IS NULL OR NOT public.b2b_is_company_hr(v_company) THEN
    RAISE EXCEPTION 'No tenés permisos de RR. HH. sobre esta empresa'; END IF;
  SELECT * INTO v_company_row FROM public.companies WHERE id = v_company;
  SELECT max(week_start) INTO v_latest FROM public.b2b_group_snapshots WHERE company_id = v_company;
  SELECT * INTO v_comp FROM public.b2b_group_snapshots WHERE company_id = v_company AND week_start = v_latest AND group_type = 'company';

  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), v_company, 'hr_overview_viewed', v_latest::text, '{}'::jsonb);

  RETURN jsonb_build_object(
    'company', jsonb_build_object('id', v_company_row.id, 'name', v_company_row.name, 'brand_name', v_company_row.brand_name,
       'status', v_company_row.status, 'primary_color', v_company_row.primary_color, 'logo_url', v_company_row.logo_url,
       'min_group_size', v_company_row.min_group_size, 'session_quota_month', v_company_row.session_quota_month,
       'individual_quota_month', v_company_row.individual_quota_month, 'dpa_signed', v_company_row.dpa_signed,
       'contract_end', v_company_row.contract_end),
    'week_start', v_latest,
    'people', (SELECT count(*) FROM public.company_members WHERE company_id = v_company AND status = 'active'),
    'invited_pending', (SELECT count(*) FROM public.company_invites WHERE company_id = v_company AND status = 'pending'),
    'company_snapshot', CASE WHEN v_comp.id IS NULL THEN 'null'::jsonb ELSE to_jsonb(v_comp) END,
    'groups', (SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY s.group_type, s.group_name), '[]') FROM public.b2b_group_snapshots s
                WHERE s.company_id = v_company AND s.week_start = v_latest AND s.group_type <> 'company'),
    'trend', (SELECT coalesce(jsonb_agg(jsonb_build_object('week_start', s.week_start, 'pct_alert', s.pct_alert, 'pct_checkin', s.pct_checkin,
                   'pct_wearable', s.pct_wearable, 'state', s.state, 'n_total', s.n_total) ORDER BY s.week_start), '[]')
               FROM (SELECT * FROM public.b2b_group_snapshots c WHERE c.company_id = v_company AND c.group_type = 'company'
                     ORDER BY c.week_start DESC LIMIT 8) s),
    'alerts_open', (SELECT coalesce(jsonb_agg(to_jsonb(a) - 'company_id' ORDER BY a.opened_at DESC), '[]') FROM public.b2b_alerts a
                     WHERE a.company_id = v_company AND a.state <> 'closed'),
    'alerts_closed_count', (SELECT count(*) FROM public.b2b_alerts a WHERE a.company_id = v_company AND a.state = 'closed'),
    'care', jsonb_build_object(
       'individual_used', (SELECT count(*) FROM public.b2b_appointments WHERE company_id = v_company AND kind = 'individual' AND state IN ('scheduled', 'done')
                            AND scheduled_at >= date_trunc('month', now())),
       'group_used', (SELECT count(*) FROM public.b2b_appointments WHERE company_id = v_company AND kind = 'group' AND state IN ('scheduled', 'done')
                            AND scheduled_at >= date_trunc('month', now())),
       'next_group', (SELECT jsonb_build_object('at', scheduled_at, 'group', group_name) FROM public.b2b_appointments
                        WHERE company_id = v_company AND kind = 'group' AND state = 'scheduled' AND scheduled_at >= now()
                        ORDER BY scheduled_at LIMIT 1),
       'sessions_done_total', (SELECT count(*) FROM public.b2b_appointments WHERE company_id = v_company AND state = 'done'))
  );
END $$;

CREATE OR REPLACE FUNCTION public.b2b_hr_set_alert(p_alert_id uuid, p_state public.b2b_alert_state, p_action text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_alert public.b2b_alerts;
BEGIN
  SELECT * INTO v_alert FROM public.b2b_alerts WHERE id = p_alert_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Alerta inexistente'; END IF;
  IF NOT public.b2b_is_company_hr(v_alert.company_id) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  UPDATE public.b2b_alerts SET state = p_state, action_taken = COALESCE(p_action, action_taken),
    closed_at = CASE WHEN p_state = 'closed' THEN now() ELSE closed_at END
  WHERE id = p_alert_id;
  PERFORM public.b2b_audit('alert_updated', p_alert_id::text, jsonb_build_object('state', p_state::text, 'action', p_action));
END $$;

CREATE OR REPLACE FUNCTION public.b2b_hr_propose_group_session(p_group_type text, p_group_name text, p_when timestamptz)
RETURNS public.b2b_appointments LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_company uuid := public.b2b_my_company_id(); v_row public.b2b_appointments;
BEGIN
  IF v_company IS NULL OR NOT public.b2b_is_company_hr(v_company) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  INSERT INTO public.b2b_appointments (company_id, kind, group_name, scheduled_at, state, created_by, duration_min)
  VALUES (v_company, 'group', p_group_name, p_when, 'scheduled', auth.uid(), 60) RETURNING * INTO v_row;
  PERFORM public.b2b_audit('group_session_proposed', v_row.id::text, jsonb_build_object('group', p_group_name, 'at', p_when));
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_recompute(p_week date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_d int; v_s int;
BEGIN
  IF NOT public.b2b_is_kodevant_admin() THEN RAISE EXCEPTION 'Solo Kodevant'; END IF;
  v_d := public.b2b_compute_daily_scores((now() AT TIME ZONE 'America/Guayaquil')::date - 1);
  v_s := public.b2b_compute_snapshots(p_week);
  PERFORM public.b2b_audit('recompute_run', NULL, jsonb_build_object('scores', v_d, 'companies', v_s));
  RETURN jsonb_build_object('scores', v_d, 'companies', v_s);
END $$;

CREATE OR REPLACE FUNCTION public.b2b_admin_audit(p_company_id uuid DEFAULT NULL, p_limit int DEFAULT 200)
RETURNS SETOF public.b2b_audit_log LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO public AS $$
  SELECT * FROM public.b2b_audit_log
  WHERE public.b2b_is_kodevant_admin() AND (p_company_id IS NULL OR company_id = p_company_id)
  ORDER BY created_at DESC LIMIT least(p_limit, 1000);
$$;

-- ---------------------------------------------------------------------------
-- 9. Permisos por tabla (RLS): nadie de la empresa lee datos de salud por tabla
-- ---------------------------------------------------------------------------
ALTER TABLE public.companies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_areas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_wearable_samples ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_daily_scores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_group_snapshots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_appointments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.b2b_audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "b2b_companies_read" ON public.companies;
CREATE POLICY "b2b_companies_read" ON public.companies FOR SELECT TO authenticated
  USING (public.b2b_is_kodevant_admin() OR EXISTS (SELECT 1 FROM public.company_members m WHERE m.company_id = companies.id AND m.user_id = auth.uid() AND m.status <> 'removed'));
DROP POLICY IF EXISTS "b2b_companies_admin" ON public.companies;
CREATE POLICY "b2b_companies_admin" ON public.companies FOR ALL TO authenticated
  USING (public.b2b_is_kodevant_admin()) WITH CHECK (public.b2b_is_kodevant_admin());

DROP POLICY IF EXISTS "b2b_areas_read" ON public.company_areas;
CREATE POLICY "b2b_areas_read" ON public.company_areas FOR SELECT TO authenticated
  USING (public.b2b_is_kodevant_admin() OR public.b2b_my_company_id() = company_areas.company_id);
DROP POLICY IF EXISTS "b2b_areas_admin" ON public.company_areas;
CREATE POLICY "b2b_areas_admin" ON public.company_areas FOR ALL TO authenticated
  USING (public.b2b_is_company_admin(company_id)) WITH CHECK (public.b2b_is_company_admin(company_id));

DROP POLICY IF EXISTS "b2b_shifts_read" ON public.company_shifts;
CREATE POLICY "b2b_shifts_read" ON public.company_shifts FOR SELECT TO authenticated
  USING (public.b2b_is_kodevant_admin() OR public.b2b_my_company_id() = company_shifts.company_id);
DROP POLICY IF EXISTS "b2b_shifts_admin" ON public.company_shifts;
CREATE POLICY "b2b_shifts_admin" ON public.company_shifts FOR ALL TO authenticated
  USING (public.b2b_is_company_admin(company_id)) WITH CHECK (public.b2b_is_company_admin(company_id));

-- Personas: cada una ve la suya; RR. HH. y administradores ven los datos laborales de su empresa
DROP POLICY IF EXISTS "b2b_members_self" ON public.company_members;
CREATE POLICY "b2b_members_self" ON public.company_members FOR SELECT TO authenticated USING (user_id = auth.uid());
DROP POLICY IF EXISTS "b2b_members_hr" ON public.company_members;
CREATE POLICY "b2b_members_hr" ON public.company_members FOR SELECT TO authenticated
  USING (public.b2b_is_company_admin(company_id));
DROP POLICY IF EXISTS "b2b_members_psic" ON public.company_members;
CREATE POLICY "b2b_members_psic" ON public.company_members FOR SELECT TO authenticated
  USING (public.b2b_is_company_psychologist(company_id));
DROP POLICY IF EXISTS "b2b_members_admin" ON public.company_members;
CREATE POLICY "b2b_members_admin" ON public.company_members FOR ALL TO authenticated
  USING (public.b2b_is_kodevant_admin()) WITH CHECK (public.b2b_is_kodevant_admin());

DROP POLICY IF EXISTS "b2b_invites_read" ON public.company_invites;
CREATE POLICY "b2b_invites_read" ON public.company_invites FOR SELECT TO authenticated
  USING (public.b2b_is_company_admin(company_id));
DROP POLICY IF EXISTS "b2b_invites_admin" ON public.company_invites;
CREATE POLICY "b2b_invites_admin" ON public.company_invites FOR ALL TO authenticated
  USING (public.b2b_is_company_admin(company_id)) WITH CHECK (public.b2b_is_company_admin(company_id));

-- Datos de salud: solo la propia persona (ninguna política para la empresa)
DROP POLICY IF EXISTS "b2b_consents_self" ON public.b2b_consents;
CREATE POLICY "b2b_consents_self" ON public.b2b_consents FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "b2b_wearable_self" ON public.b2b_wearable_samples;
CREATE POLICY "b2b_wearable_self" ON public.b2b_wearable_samples FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "b2b_scores_self" ON public.b2b_daily_scores;
CREATE POLICY "b2b_scores_self" ON public.b2b_daily_scores FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Promedios y alertas: RR. HH. y administradores de la empresa; nadie más
DROP POLICY IF EXISTS "b2b_snapshots_hr" ON public.b2b_group_snapshots;
CREATE POLICY "b2b_snapshots_hr" ON public.b2b_group_snapshots FOR SELECT TO authenticated
  USING (public.b2b_is_company_hr(company_id));
DROP POLICY IF EXISTS "b2b_alerts_hr_read" ON public.b2b_alerts;
CREATE POLICY "b2b_alerts_hr_read" ON public.b2b_alerts FOR SELECT TO authenticated
  USING (public.b2b_is_company_hr(company_id));
DROP POLICY IF EXISTS "b2b_alerts_hr_write" ON public.b2b_alerts;
CREATE POLICY "b2b_alerts_hr_write" ON public.b2b_alerts FOR UPDATE TO authenticated
  USING (public.b2b_is_company_hr(company_id)) WITH CHECK (public.b2b_is_company_hr(company_id));

-- Turnos: la propia persona y el psicólogo de la empresa (solo con permiso de cuidado)
DROP POLICY IF EXISTS "b2b_appts_self" ON public.b2b_appointments;
CREATE POLICY "b2b_appts_self" ON public.b2b_appointments FOR SELECT TO authenticated USING (user_id = auth.uid());
DROP POLICY IF EXISTS "b2b_appts_psic" ON public.b2b_appointments;
CREATE POLICY "b2b_appts_psic" ON public.b2b_appointments FOR SELECT TO authenticated
  USING (public.b2b_is_company_psychologist(company_id) AND (
    user_id IS NULL OR EXISTS (SELECT 1 FROM public.b2b_consents k WHERE k.user_id = b2b_appointments.user_id
      AND k.company_id = b2b_appointments.company_id AND k.consent_type = 'care_contact' AND k.granted)));
DROP POLICY IF EXISTS "b2b_appts_psic_write" ON public.b2b_appointments;
CREATE POLICY "b2b_appts_psic_write" ON public.b2b_appointments FOR UPDATE TO authenticated
  USING (public.b2b_is_company_psychologist(company_id)) WITH CHECK (public.b2b_is_company_psychologist(company_id));

-- Auditoría: solo Kodevant lee; todos escriben a través de funciones
DROP POLICY IF EXISTS "b2b_audit_kodevant" ON public.b2b_audit_log;
CREATE POLICY "b2b_audit_kodevant" ON public.b2b_audit_log FOR SELECT TO authenticated
  USING (public.b2b_is_kodevant_admin());
DROP POLICY IF EXISTS "b2b_audit_admin" ON public.b2b_audit_log;
CREATE POLICY "b2b_audit_admin" ON public.b2b_audit_log FOR ALL TO authenticated
  USING (public.b2b_is_kodevant_admin()) WITH CHECK (public.b2b_is_kodevant_admin());

-- ---------------------------------------------------------------------------
-- 10. Cálculo automático nocturno (pg_cron)
-- ---------------------------------------------------------------------------
SELECT cron.unschedule('b2b_daily_scores') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_daily_scores');
SELECT cron.unschedule('b2b_weekly_snapshots') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_weekly_snapshots');
SELECT cron.schedule('b2b_daily_scores', '15 8 * * *', $$SELECT public.b2b_compute_daily_scores(NULL)$$);
SELECT cron.unschedule('b2b_today_scores') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_today_scores');
SELECT cron.schedule('b2b_today_scores', '5 * * * *', $$SELECT public.b2b_compute_daily_scores((now() AT TIME ZONE 'America/Guayaquil')::date)$$);
SELECT cron.schedule('b2b_weekly_snapshots', '15 9 * * 1', $$SELECT public.b2b_compute_snapshots(NULL)$$);

-- ---------------------------------------------------------------------------
-- 11. Grant a los roles de la API
-- ---------------------------------------------------------------------------
GRANT USAGE ON TYPE public.b2b_company_status TO authenticated, anon;
GRANT USAGE ON TYPE public.b2b_member_role TO authenticated, anon;
GRANT USAGE ON TYPE public.b2b_consent_type TO authenticated, anon;
GRANT USAGE ON TYPE public.b2b_group_type TO authenticated, anon;
GRANT USAGE ON TYPE public.b2b_alert_state TO authenticated, anon;
GRANT USAGE ON TYPE public.b2b_appointment_state TO authenticated, anon;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['companies', 'company_areas', 'company_shifts', 'company_members', 'company_invites',
    'b2b_consents', 'b2b_wearable_samples', 'b2b_daily_scores', 'b2b_group_snapshots', 'b2b_alerts',
    'b2b_appointments', 'b2b_audit_log'] LOOP
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.%I TO authenticated', t);
    EXECUTE format('GRANT ALL ON TABLE public.%I TO service_role', t);
  END LOOP;
END $$;
DO $$
DECLARE f record;
BEGIN
  FOR f IN SELECT p.oid::regprocedure AS sig FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
           WHERE n.nspname = 'public' AND p.proname LIKE 'b2b_%' AND p.proname NOT IN ('b2b_audit', 'b2b_store_group_snapshot', 'b2b_compute_daily_scores', 'b2b_compute_snapshots') LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f.sig);
  END LOOP;
END $$;
REVOKE EXECUTE ON FUNCTION public.b2b_admin_create_company(text, text, text, public.b2b_company_status, int, int, boolean, date, date, numeric, text, text, text) FROM anon;
REVOKE EXECUTE ON FUNCTION public.b2b_admin_update_company(uuid, text, text, public.b2b_company_status, int, int, boolean, date, date, numeric, text, text, text, text, boolean) FROM anon;
REVOKE EXECUTE ON FUNCTION public.b2b_admin_list_companies() FROM anon;
REVOKE EXECUTE ON FUNCTION public.b2b_admin_audit(uuid, int) FROM anon;
REVOKE EXECUTE ON FUNCTION public.b2b_admin_recompute(date) FROM anon;
REVOKE EXECUTE ON FUNCTION public.b2b_psychologist_appointments() FROM anon;

-- Ninguna función del módulo se puede llamar sin sesión: quita el acceso por defecto (PUBLIC)
-- y lo devuelve solo a usuarios con sesión y al servidor.
DO $$
DECLARE f record;
BEGIN
  FOR f IN SELECT p.oid::regprocedure AS sig, p.proname AS name FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
           WHERE n.nspname = 'public' AND p.proname LIKE 'b2b_%' LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f.sig);
    IF f.name NOT IN ('b2b_audit', 'b2b_store_group_snapshot', 'b2b_compute_daily_scores', 'b2b_compute_snapshots') THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', f.sig);
    ELSE
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', f.sig);
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- 12. Salir del programa: borra los datos de salud del módulo y anonimiza la ficha
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.b2b_leave_company()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $$
DECLARE v_member public.company_members;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Tenés que iniciar sesión'; END IF;
  SELECT * INTO v_member FROM public.company_members WHERE user_id = auth.uid() AND status <> 'removed'
   ORDER BY created_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'No pertenecés a ningún programa'; END IF;

  INSERT INTO public.b2b_audit_log (actor_id, company_id, action, target, meta)
  VALUES (auth.uid(), v_member.company_id, 'member_left', v_member.id::text, '{}'::jsonb);

  DELETE FROM public.b2b_daily_scores WHERE user_id = auth.uid();
  DELETE FROM public.b2b_wearable_samples WHERE user_id = auth.uid();
  DELETE FROM public.b2b_consents WHERE user_id = auth.uid();
  UPDATE public.b2b_appointments SET user_id = NULL, state = CASE WHEN state IN ('requested', 'scheduled') THEN 'cancelled' ELSE state END, updated_at = now()
   WHERE user_id = auth.uid();
  UPDATE public.company_members SET status = 'removed', display_name = 'Persona que salió del programa', work_email = NULL,
    area_id = NULL, shift_id = NULL, job_level = NULL, updated_at = now()
  WHERE id = v_member.id;
  UPDATE public.profiles SET onboarding_completed = false WHERE id = auth.uid();
END $$;
GRANT EXECUTE ON FUNCTION public.b2b_leave_company() TO authenticated, service_role;
