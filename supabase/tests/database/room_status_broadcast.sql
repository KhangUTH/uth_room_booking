-- Run with psql on an isolated Supabase database after the migration.
-- The test transaction rolls back fixtures and all generated broadcasts.
\set ON_ERROR_STOP on
set plpgsql.check_asserts = on;
do $test$
declare
  test_room uuid:=gen_random_uuid();
  student_id uuid:=gen_random_uuid();
  teacher_id uuid:=gen_random_uuid();
  technician_id uuid:=gen_random_uuid();
  admin_id uuid:=gen_random_uuid();
  inactive_id uuid:=gen_random_uuid();
  admin_session uuid:=gen_random_uuid();
  started timestamptz;
  booking_message uuid;
  technician_message uuid;
  admin_message uuid;
  actor uuid;
  idx integer;
  roles uuid[];
begin
 begin
  insert into auth.users(id,email,raw_app_meta_data) values
    (student_id,'room-status-smoke-'||student_id||'@ut.edu.vn','{"app_role":"student"}'),
    (teacher_id,'room-status-smoke-'||teacher_id||'@ut.edu.vn','{"app_role":"teacher"}'),
    (technician_id,'room-status-smoke-'||technician_id||'@ut.edu.vn','{"app_role":"technician"}'),
    (admin_id,'room-status-smoke-'||admin_id||'@ut.edu.vn','{"app_role":"admin"}'),
    (inactive_id,'room-status-smoke-'||inactive_id||'@ut.edu.vn','{"app_role":"student"}');
  update public.profiles set is_active=false where id=inactive_id;
  insert into auth.sessions(id,user_id) values(admin_session,admin_id);
  insert into private.admin_web_sessions(session_id,user_id,device_id) values(admin_session,admin_id,gen_random_uuid());
  insert into public.rooms(id,name,capacity,is_active) values(test_room,'Temporary room status smoke',32,true);
  started:=clock_timestamp();

  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',admin_id::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_id,'session_id',admin_session)::text,true);
  assert public.uth_admin_profile_read_allowed();
  update public.rooms set is_active=false where id=test_room;
  assert found;
  assert (select not is_active from public.rooms where id=test_room);
  execute 'reset role';
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-bookings' and event='room_status_changed' and private and extension='broadcast' and payload-'id'='{}'::jsonb)=1;
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-technician' and event='changed' and private and extension='broadcast' and payload-'id'='{}'::jsonb)=1;
  assert exists(select 1 from realtime.messages where inserted_at>=started and topic='uth-admin-bookings' and event='admin_data_changed' and payload->>'source'='rooms');

  execute 'set local role authenticated';
  update public.rooms set is_active=false where id=test_room;
  update public.rooms set name='Temporary room status smoke renamed' where id=test_room;
  execute 'reset role';
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-bookings' and event='room_status_changed')=1;
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-technician' and event='changed')=1;

  execute 'set local role authenticated';
  update public.rooms set is_active=true where id=test_room;
  assert found;
  assert (select is_active from public.rooms where id=test_room);
  execute 'reset role';
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-bookings' and event='room_status_changed' and private and extension='broadcast' and payload-'id'='{}'::jsonb)=2;
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-mobile-technician' and event='changed' and private and extension='broadcast' and payload-'id'='{}'::jsonb)=2;
  assert (select count(*) from realtime.messages where inserted_at>=started and topic='uth-admin-bookings' and event='admin_data_changed' and payload->>'source'='rooms')=4;
  select id into booking_message from realtime.messages where inserted_at>=started and topic='uth-mobile-bookings' and event='room_status_changed' order by inserted_at limit 1;
  select id into technician_message from realtime.messages where inserted_at>=started and topic='uth-mobile-technician' and event='changed' order by inserted_at limit 1;
  select id into admin_message from realtime.messages where inserted_at>=started and topic='uth-admin-bookings' and event='admin_data_changed' and payload->>'source'='rooms' order by inserted_at limit 1;

  roles:=array[student_id,teacher_id,technician_id,admin_id,inactive_id];
  execute 'set local role authenticated';
  for idx in 1..5 loop
    actor:=roles[idx];
    perform set_config('request.jwt.claim.sub',actor::text,true);
    perform set_config('request.jwt.claims',case when idx=4 then jsonb_build_object('sub',actor,'session_id',admin_session)::text else jsonb_build_object('sub',actor)::text end,true);
    perform set_config('realtime.topic','uth-mobile-bookings',true);
    assert (exists(select 1 from realtime.messages where id=booking_message))=(idx in (1,2)), 'booking broadcast RLS mismatch';
    perform set_config('realtime.topic','uth-mobile-technician',true);
    assert (exists(select 1 from realtime.messages where id=technician_message))=(idx=3), 'technician broadcast RLS mismatch';
    perform set_config('realtime.topic','uth-admin-bookings',true);
    assert (exists(select 1 from realtime.messages where id=admin_message))=(idx=4), 'admin broadcast RLS mismatch';
  end loop;
  execute 'reset role';
  execute 'set local role anon';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('realtime.topic','uth-mobile-bookings',true);
  assert not exists(select 1 from realtime.messages where id=booking_message);
  perform set_config('realtime.topic','uth-mobile-technician',true);
  assert not exists(select 1 from realtime.messages where id=technician_message);
  execute 'reset role';
  raise sqlstate 'P9876';
 exception when sqlstate 'P9876' then null;
 end;
end $test$;
select 'PASS: active-maintenance-active; two private messages per channel; no-op and name update suppressed; Admin broadcasts retained; role-specific RLS and anon denied; rollback' as result;
