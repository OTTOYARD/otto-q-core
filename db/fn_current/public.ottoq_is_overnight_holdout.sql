-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (0c0a02ddcab8a51ddc86cf0451224519)
-- md5 at capture: 0c0a02ddcab8a51ddc86cf0451224519
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_is_overnight_holdout'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_is_overnight_holdout(p_vehicle uuid, p_run uuid, p_clock timestamp with time zone, p_pct integer DEFAULT 1)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  SELECT (abs(hashtextextended(
     -- 0052: the SEED selects the holdout set, never the per-run-random
     -- sim_run_id; unknown-run callers keep the old behavior verbatim.
     p_vehicle::text || ':' ||
     COALESCE((SELECT r.random_seed::text FROM public.ottoq_sim_runs r
                WHERE r.sim_run_id = p_run), p_run::text) || ':' ||
     (((p_clock AT TIME ZONE 'America/Chicago') - interval '5 hours')::date)::text, 7)) % 100)
   < GREATEST(1, COALESCE(p_pct,1));
$function$
