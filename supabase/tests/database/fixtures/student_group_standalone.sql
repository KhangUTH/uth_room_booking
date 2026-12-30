-- Disposable PostgreSQL 17 fixture for the booking migrations.
-- Auth, cron and Realtime interfaces are minimal stubs. Run as database owner
-- on an empty local database; never run against a deployed Supabase database.
\set ON_ERROR_STOP on
\ir standalone_auth.sql
create table auth.sessions (
  id uuid primary key,
  user_id uuid references auth.users(id),
  not_after timestamptz
);
create function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb;
$$;
create schema realtime;
create table realtime.messages (
  extension text,
  topic text,
  payload jsonb,
  event text,
  private boolean
);
alter table realtime.messages enable row level security;
create function realtime.topic() returns text language sql stable as $$
  select nullif(current_setting('realtime.topic',true),'');
$$;
create function realtime.send(payload jsonb,event text,topic text,private boolean)
returns void language sql as $$
  insert into realtime.messages values ('broadcast',topic,payload,event,private);
$$;
create schema cron;
create function cron.schedule(text,text,text) returns bigint language sql as $$
  select 1::bigint;
$$;
\ir ../../../migrations/20261116104801_application_baseline.sql
\ir ../../../migrations/20261116104802_split_profile_codes_by_role.sql
\ir ../../../migrations/20261116175250_scope_profile_reads_to_owner.sql
\ir ../../../migrations/20261117023303_update_room_catalog_h507_i001_i101.sql
\ir ../../../migrations/20261117025812_prepare_mobile_bookings_and_teaching_sections.sql
\ir ../../../migrations/20261117025832_expose_busy_booking_slots_without_user_details.sql
\ir ../../../migrations/20261117030457_create_booking_in_app_notifications.sql
\ir ../../../migrations/20261117032340_prevent_overlapping_student_room_bookings.sql
\ir ../../../migrations/20261117075302_limit_lecturer_library_room_bookings.sql
\ir ../../../migrations/20261117163200_restore_admin_catalog_policies.sql
\ir ../../../migrations/20261121120000_connect_admin_booking_review.sql
\ir ../../../migrations/20261122135913_broadcast_admin_booking_changes.sql
\ir ../admin_booking_review.sql
\ir ../../../migrations/20261126041057_single_admin_device_session.sql
\ir ../../../migrations/20261202161435_broadcast_mobile_realtime_refresh.sql
\ir ../../../migrations/20261204054704_scope_mobile_booking_realtime.sql
\ir ../../../migrations/20261221095049_add_collecting_members_status.sql
\ir ../../../migrations/20261221095107_student_group_bookings.sql
\ir ../../../migrations/20261222042023_group_booking_room_capacity.sql
