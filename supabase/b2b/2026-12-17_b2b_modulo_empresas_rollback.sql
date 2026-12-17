-- Reversa del módulo B2B «Empresas» (2026-12-17). Borra TODO lo que ese módulo creó:
-- tablas (con sus datos), tipos, funciones, tareas programadas y políticas.
-- No toca ninguna tabla anterior de la app (profiles, checkins, etc.).
SELECT cron.unschedule('b2b_daily_scores') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_daily_scores');
SELECT cron.unschedule('b2b_today_scores') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_today_scores');
SELECT cron.unschedule('b2b_weekly_snapshots') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'b2b_weekly_snapshots');

DROP TABLE IF EXISTS public.b2b_audit_log CASCADE;
DROP TABLE IF EXISTS public.b2b_appointments CASCADE;
DROP TABLE IF EXISTS public.b2b_alerts CASCADE;
DROP TABLE IF EXISTS public.b2b_group_snapshots CASCADE;
DROP TABLE IF EXISTS public.b2b_daily_scores CASCADE;
DROP TABLE IF EXISTS public.b2b_wearable_samples CASCADE;
DROP TABLE IF EXISTS public.b2b_consents CASCADE;
DROP TABLE IF EXISTS public.company_invites CASCADE;
DROP TABLE IF EXISTS public.company_members CASCADE;
DROP TABLE IF EXISTS public.company_shifts CASCADE;
DROP TABLE IF EXISTS public.company_areas CASCADE;
DROP TABLE IF EXISTS public.companies CASCADE;

DO $$
DECLARE f record;
BEGIN
  FOR f IN SELECT p.oid::regprocedure AS sig FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
           WHERE n.nspname = 'public' AND p.proname LIKE 'b2b_%' LOOP
    EXECUTE format('DROP FUNCTION IF EXISTS %s CASCADE', f.sig);
  END LOOP;
END $$;

DROP TYPE IF EXISTS public.b2b_appointment_state CASCADE;
DROP TYPE IF EXISTS public.b2b_alert_state CASCADE;
DROP TYPE IF EXISTS public.b2b_group_type CASCADE;
DROP TYPE IF EXISTS public.b2b_consent_type CASCADE;
DROP TYPE IF EXISTS public.b2b_member_role CASCADE;
DROP TYPE IF EXISTS public.b2b_company_status CASCADE;
