-- Check / unique constraints (run as postgres, so RLS does not interfere). 23514 = check, 23505 = unique.
begin;
create extension if not exists pgtap with schema extensions;
select plan(39);

-- profiles (PR-2, TA-3)
select throws_ok($$update public.profiles set display_name = '   ' where display_name = 'Cleo'$$, '23514', null, 'display name not blank');
select throws_ok($$update public.profiles set display_name = repeat('x', 31) where display_name = 'Cleo'$$, '23514', null, 'display name ≤ 30 (PRD ON-5)');
select throws_ok($$update public.profiles set display_name = E'a\nb' where display_name = 'Cleo'$$, '23514', null, 'display name single line');
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 12 where display_name = 'Cleo'$$, '23514', null, 'TA-3: threshold fixed at 36 (12 rejected)');
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 72 where display_name = 'Cleo'$$, '23514', null, 'TA-3: threshold fixed at 36 (72 rejected, migration 20261205000100)');

-- device_tokens
select throws_ok($$insert into public.device_tokens (user_id, device_id, apns_token)
  values ('33333333-3333-4333-8333-333333333333', gen_random_uuid(), 'not-hex')$$, '23514', null, 'apns token must be hex');

-- partnerships (PA-2, PA-6)
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('33333333-3333-4333-8333-333333333333', '33333333-3333-4333-8333-333333333333', 'active', now())$$,
  '23514', null, 'no self pairing');
select throws_ok($$insert into public.partnerships (requester_id, status)
  values ('33333333-3333-4333-8333-333333333333', 'pending')$$, '23514', null, 'pending needs a code hash + expiry');
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', 'active', now())$$,
  '23505', null, 'PA-6: one active partner per user');
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status, accepted_at, mutual)
  values ('33333333-3333-4333-8333-333333333333', '22222222-2222-4222-8222-222222222222', 'ended', now(), true)$$,
  '23514', null, 'ended rows cannot be mutual / need ended_at');

-- unlock_requests (UR-1, UR-4)
create temp table pid as select id from public.partnerships where status = 'active' limit 1;
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 'lockdown', 20, now() + interval '30 min' from pid$$,
  '23514', null, 'minutes only 5/15/30/60');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, module_slot, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 2, 'lockdown', 15, now() + interval '30 min' from pid$$,
  '23514', null, 'slot only for custom');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, module_slot, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'custom', 4, 'lockdown', 15, now() + interval '30 min' from pid$$,
  '23514', null, 'MO-1: Custom slots are 1..3');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, module_slot, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'custom', 0, 'lockdown', 15, now() + interval '30 min' from pid$$,
  '23514', null, 'MO-1: Custom needs a slot 1..3, never 0');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at, status)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 'lockdown', 15, now() + interval '30 min', 'approved' from pid$$,
  '23514', null, 'approved needs granted minutes + responded_at');
select lives_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 'lockdown', 15, now() + interval '30 min' from pid$$,
  'valid pending request');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 'lockdown', 15, now() + interval '30 min' from pid$$,
  '23505', null, 'UR-4: one pending request per module');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'porn', 'lockdown', 15, now() - interval '1 min' from pid$$,
  '23514', null, 'expiry after creation');

-- heartbeats (TA-2)
select throws_ok($$insert into public.heartbeats (user_id, device_id, sent_at, auth_status, shields_expected_count, shields_applied_count, app_version)
  values ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), now(), 'approved', 1, 1, 'Steam 1.0')$$,
  '23514', null, 'app_version is a version number only');
select throws_ok($$insert into public.heartbeats (user_id, device_id, sent_at, auth_status, shields_expected_count, shields_applied_count, app_version)
  values ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), now(), 'approved', -1, 1, '1.0')$$,
  '23514', null, 'counts are non-negative');

-- streak_counts (ST-1)
select throws_ok($$update public.streak_counts set best_streak = 1 where module_kind = 'gambling'$$, '23514', null, 'best ≥ current');
select throws_ok($$update public.streak_counts set current_streak = -1 where module_kind = 'gambling'$$, '23514', null, 'streak non-negative');

-- tamper_events (TA-*)
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change, level_from, level_to)
  values ('11111111-1111-4111-8111-111111111111', 'module_weakened', now(), 'gaming', 0, 'lower_level', 'nudge', 'lockdown')$$,
  '23514', null, 'lower_level must go to a weaker level');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('11111111-1111-4111-8111-111111111111', 'module_weakened', now())$$, '23514', null, 'module_weakened needs a change kind');
select lives_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change)
  values ('11111111-1111-4111-8111-111111111111', 'module_weakened', now(), 'porn', 0, 'web_filter_off')$$, 'TA-4: any weaken_change can be reported');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change, level_from, level_to)
  values ('11111111-1111-4111-8111-111111111111', 'module_weakened', now(), 'porn', 0, 'disable_module', 'lockdown', 'nudge')$$,
  '23514', null, 'levels only for lower_level');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change)
  values ('11111111-1111-4111-8111-111111111111', 'weakening_started', now(), 'porn', 0, 'disable_module')$$,
  '23514', null, 'weakening_started needs effective_at');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, weaken_change, effective_at)
  values ('11111111-1111-4111-8111-111111111111', 'weakening_started', now(), 'remove_targets', now() + interval '24 hours')$$,
  '23514', null, 'weakening kinds always carry a module');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change, effective_at)
  values ('11111111-1111-4111-8111-111111111111', 'weakening_started', now(), 'porn', 0, 'unpair_with_lockdown', now() + interval '24 hours')$$,
  '23514', null, 'PA-5: the retired unpair_with_lockdown is rejected (unpairing is not a weakening)');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, hours_from, hours_to)
  values ('11111111-1111-4111-8111-111111111111', 'threshold_raised', now(), 72, 24)$$, '23514', null, 'threshold_raised (dormant since 2026-12-05) must still raise');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind)
  values ('11111111-1111-4111-8111-111111111111', 'auth_revoked', now(), 'porn')$$, '23514', null, 'other kinds carry no module');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('11111111-1111-4111-8111-111111111111', 'selfcheck_mismatch', now())$$, '23514', null, 'selfcheck needs a count');
select lives_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('11111111-1111-4111-8111-111111111111', 'heartbeat_missing', now())$$, 'open silence episode');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('11111111-1111-4111-8111-111111111111', 'heartbeat_missing', now())$$, '23505', null, 'TA-3: one open episode per user');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, mismatch_count, resolved_at)
  values ('11111111-1111-4111-8111-111111111111', 'selfcheck_mismatch', now(), 1, now())$$, '23514', null, 'only episodes can be resolved');

-- weakening requests (LV-11)
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, request_kind, module_kind, level, requested_minutes, weaken_change, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'weakening', 'social', 'lockdown', 15, 'disable_module', now() + interval '30 min' from pid$$,
  '23514', null, 'weakening requests carry no minutes');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, request_kind, module_kind, level, weaken_change, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'weakening', 'social', 'lockdown', 'lower_level', now() + interval '30 min' from pid$$,
  '23514', null, 'lower_level request needs level_to');
select lives_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, request_kind, module_kind, level, weaken_change, level_to, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'weakening', 'social', 'lockdown', 'lower_level', 'commit', now() + interval '30 min' from pid$$,
  'valid weakening request');

-- module_states (PA-4)
select throws_ok($$insert into public.module_states (user_id, module_kind, module_slot, enabled, level)
  values ('11111111-1111-4111-8111-111111111111', 'gaming', 3, true, 'commit')$$, '23514', null, 'module_states: slot only for custom');

select * from finish();
rollback;
