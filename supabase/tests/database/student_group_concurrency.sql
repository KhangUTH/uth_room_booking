-- PostgreSQL disposable database only. Uses dblink to open two real connections
-- to the same local database; execute as the owner with local socket access.
\set ON_ERROR_STOP on
create extension if not exists dblink;
begin;
insert into auth.users(id,email,raw_app_meta_data)
select ('a1000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid,
  'group-concurrency-' || i || '@ut.edu.vn','{"app_role":"student"}'::jsonb
from generate_series(1,3) i;
insert into public.rooms(id,name,capacity,ready_pcs) values
  ('a2000000-0000-0000-0000-000000000001','Concurrent group room',32,10),
  ('a2000000-0000-0000-0000-000000000002','Second concurrent group room',32,10);
create table public.group_concurrency_test_config as select * from public.booking_settings;
update public.booking_settings set minimum_students = 2;
commit;

select dblink_connect('group_first','dbname=' || current_database());
select dblink_connect('group_second','dbname=' || current_database());

do $$
declare
  room constant uuid := 'a2000000-0000-0000-0000-000000000001';
  other_room constant uuid := 'a2000000-0000-0000-0000-000000000002';
  booking uuid;
  invite text;
  other_invite text;
  query text;
  result uuid;
  first_actor constant text := 'a1000000-0000-0000-0000-000000000001';
  second_actor constant text := 'a1000000-0000-0000-0000-000000000002';
  third_actor constant text := 'a1000000-0000-0000-0000-000000000003';
begin
  perform dblink_exec('group_first','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(first_actor));
  perform dblink_exec('group_second','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(second_actor));
  query := format('select id from public.create_student_group_booking(%L,%L,%L,2)',
    room,'2099-12-22 07:00+07','2099-12-22 09:00+07');
  select id into booking from dblink('group_first',query) as t(id uuid);
  perform dblink_send_query('group_second',query);
  perform pg_sleep(0.2);
  assert dblink_is_busy('group_second') = 1;
  perform dblink_exec('group_first','commit');
  select id into result from dblink_get_result('group_second',false) as t(id uuid);
  assert result is null;
  assert dblink_error_message('group_second') like '%no_room_overlap%';
  perform id from dblink_get_result('group_second',false) as t(id uuid);
  perform dblink_exec('group_second','rollback');

  select invite_code into invite from public.bookings where id = booking;
  assert invite is not null;
  perform dblink_exec('group_first','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(second_actor));
  perform dblink_exec('group_second','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(third_actor));
  query := format('select id from public.join_student_group_booking(%L)',invite);
  select id into result from dblink('group_first',query) as t(id uuid);
  assert result = booking;
  perform dblink_send_query('group_second',query);
  perform pg_sleep(0.2);
  assert dblink_is_busy('group_second') = 1;
  perform dblink_exec('group_first','commit');
  select id into result from dblink_get_result('group_second',false) as t(id uuid);
  assert result is null;
  assert dblink_error_message('group_second') like '%group_unavailable%';
  perform id from dblink_get_result('group_second',false) as t(id uuid);
  perform dblink_exec('group_second','rollback');
  assert (select joined_count from public.bookings where id = booking) = 2;
  assert (select status from public.bookings where id = booking) = 'pending';
  assert (select count(*) from public.booking_members where booking_id = booking) = 2;

  -- One student cannot claim two different groups at the same time.
  perform dblink_exec('group_first','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(first_actor));
  perform dblink_exec('group_second','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(second_actor));
  select code into invite from dblink('group_first',format(
    'select invite_code from public.create_student_group_booking(%L,%L,%L,2)',
    room,'2099-12-22 09:30+07','2099-12-22 11:30+07')) as t(code text);
  perform dblink_exec('group_first','commit');
  select code into other_invite from dblink('group_second',format(
    'select invite_code from public.create_student_group_booking(%L,%L,%L,2)',
    other_room,'2099-12-22 09:30+07','2099-12-22 11:30+07')) as t(code text);
  perform dblink_exec('group_second','commit');
  perform dblink_exec('group_first','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(third_actor));
  perform dblink_exec('group_second','begin; set local role authenticated; set local request.jwt.claim.sub = ' || quote_literal(third_actor));
  select id into booking from dblink('group_first',format(
    'select id from public.join_student_group_booking(%L)',invite)) as t(id uuid);
  perform dblink_send_query('group_second',format('select id from public.join_student_group_booking(%L)',other_invite));
  perform pg_sleep(0.2);
  assert dblink_is_busy('group_second') = 1;
  perform dblink_exec('group_first','commit');
  select id into result from dblink_get_result('group_second',false) as t(id uuid);
  assert result is null;
  assert dblink_error_message('group_second') like '%student_room_slot_conflict%';
  perform id from dblink_get_result('group_second',false) as t(id uuid);
  perform dblink_exec('group_second','rollback');
  assert (select count(*) from public.booking_members m join public.bookings b on b.id = m.booking_id
    where m.student_id = third_actor::uuid and b.start_time = '2099-12-22 09:30+07') = 1;
end $$;

select dblink_disconnect('group_first');
select dblink_disconnect('group_second');

begin;
delete from public.bookings where room_id in ('a2000000-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000002');
delete from public.rooms where id in ('a2000000-0000-0000-0000-000000000001','a2000000-0000-0000-0000-000000000002');
delete from auth.users where id::text like 'a1000000-0000-0000-0000-%';
update public.booking_settings s
set minimum_students = c.minimum_students, equipment_policy = c.equipment_policy
from public.group_concurrency_test_config c;
drop table public.group_concurrency_test_config;
commit;
