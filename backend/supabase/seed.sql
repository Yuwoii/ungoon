-- Local dev seed (supabase db reset). Three test users; dev data only, never used outside the local stack.
--   alice  11111111-…  protected user; bob is her ACTIVE partner
--   bob    22222222-…  alice's partner
--   cleo   33333333-…  unpaired (the "other user" in tests)
-- Password for all three (local only): ungoon-dev-password
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                        confirmation_token, recovery_token, email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
       extensions.crypt('ungoon-dev-password', extensions.gen_salt('bf')), now(),
       '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), '', '', '', ''
from (values
  ('11111111-1111-4111-8111-111111111111'::uuid, 'alice@ungoon.test'),
  ('22222222-2222-4222-8222-222222222222'::uuid, 'bob@ungoon.test'),
  ('33333333-3333-4333-8333-333333333333'::uuid, 'cleo@ungoon.test')
) as u(id, email);

insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), id, id::text, jsonb_build_object('sub', id::text, 'email', email), 'email', now(), now(), now()
from auth.users where email like '%@ungoon.test';

insert into public.profiles (id, display_name) values
  ('11111111-1111-4111-8111-111111111111', 'Alice'),
  ('22222222-2222-4222-8222-222222222222', 'Bob'),
  ('33333333-3333-4333-8333-333333333333', 'Cleo');
-- PA-8: the default is 'overall'. Alice said yes, so local runs show both sides of the per-module view.
update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111';

insert into public.partnerships (requester_id, partner_id, status, accepted_at)
values ('11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', 'active', now());

insert into public.streak_counts (user_id, module_kind, current_streak, best_streak, as_of_date) values
  ('11111111-1111-4111-8111-111111111111', 'gambling', 12, 30, current_date),
  ('11111111-1111-4111-8111-111111111111', 'porn', 3, 9, current_date);

-- TA-3 cron target as seen from the database container (local stack only; see migration 20261203000400).
select vault.create_secret('http://supabase_kong_ungoon:8000/functions/v1', 'ungoon_functions_url',
                           'Edge Functions base URL for pg_net (local dev)');
