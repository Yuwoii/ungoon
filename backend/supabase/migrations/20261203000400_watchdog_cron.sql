-- TA-3 / UR-4: run the tamper-watchdog Edge Function every 15 minutes with pg_cron + pg_net.
--
-- Nothing secret is committed:
--  * `ungoon_cron_secret` is generated randomly INSIDE the database (Supabase Vault) by this migration. The
--    tamper-watchdog function never sees it in env; it asks the database (public.verify_cron_secret, service role)
--    whether the presented header matches.
--  * `ungoon_functions_url` (the Edge Functions base URL as seen FROM the database container) is environment
--    specific. Local dev: seed.sql sets it. Hosted (later, owner): set it once with
--      select vault.create_secret('https://<ref>.supabase.co/functions/v1', 'ungoon_functions_url');
--    Until it exists the cron job is a no-op (ungoon_private.invoke_watchdog returns null).
create extension if not exists pg_cron;
create extension if not exists pg_net;

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'ungoon_cron_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'ungoon_cron_secret',
                                'Shared secret for the tamper-watchdog cron call (TA-3)');
  end if;
end $$;

create function ungoon_private.invoke_watchdog() returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  v_base text;
  v_secret text;
begin
  select decrypted_secret into v_base from vault.decrypted_secrets where name = 'ungoon_functions_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'ungoon_cron_secret';
  if v_base is null or v_secret is null then
    return null;
  end if;
  return net.http_post(
    url := rtrim(v_base, '/') || '/tamper-watchdog', -- privacy-ok: Edge Functions base URL (infrastructure)
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-ungoon-cron-secret', v_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000);
end $$;
revoke all on function ungoon_private.invoke_watchdog() from public, anon, authenticated;

-- Called by tamper-watchdog (service role) to authenticate the cron caller. Constant-time-ish comparison of
-- SHA-256 digests; returns false when the secret is missing.
create function public.verify_cron_secret(p_secret text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select sha256(convert_to(s.decrypted_secret, 'UTF8')) = sha256(convert_to(coalesce(p_secret, ''), 'UTF8'))
      from vault.decrypted_secrets s where s.name = 'ungoon_cron_secret'), false);
$$;
revoke all on function public.verify_cron_secret(text) from public, anon, authenticated;
grant execute on function public.verify_cron_secret(text) to service_role;

select cron.schedule('ungoon-tamper-watchdog', '*/15 * * * *', $$select ungoon_private.invoke_watchdog()$$);
