-- Run on a disposable database after all migrations (psql -v ON_ERROR_STOP=1).
\set ON_ERROR_STOP on
begin;

insert into auth.users(id,email,raw_app_meta_data)
select ('91000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid,
  'group-test-' || i || '@ut.edu.vn',
  jsonb_build_object('app_role', case when i = 6 then 'teacher' when i = 7 then 'admin' else 'student' end)
from generate_series(1,7) i;
insert into auth.sessions(id,user_id) values
  ('91000000-0000-0000-0001-000000000007','91000000-0000-0000-0000-000000000007');
insert into private.admin_web_sessions(session_id,user_id,device_id) values
  ('91000000-0000-0000-0001-000000000007','91000000-0000-0000-0000-000000000007',
   '91000000-0000-0000-0002-000000000007');
insert into public.rooms(id,name,capacity,ready_pcs) values
  ('92000000-0000-0000-0000-000000000001','Group room',4,2),
  ('92000000-0000-0000-0000-000000000002','Other group room',32,8);
insert into public.equipment(id,name) values
  ('93000000-0000-0000-0000-000000000001','Group device');
insert into public.teaching_sections(id,lecturer_id,code,name) values
  ('94000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000006','GR-01','Group test class');
update public.booking_settings set minimum_students = 4;

-- Fixture for a student booking written by the pre-group application. The
-- current insert validation is bypassed only while constructing this old row.
alter table public.bookings disable trigger validate_mobile_booking;
insert into public.bookings(user_id,room_id,start_time,end_time,student_count) values
  ('91000000-0000-0000-0000-000000000005','92000000-0000-0000-0000-000000000002',
   '2099-12-21 13:00+07','2099-12-21 15:00+07',10);
alter table public.bookings enable trigger validate_mobile_booking;

set local role authenticated;
do $$
declare
  leader constant uuid := '91000000-0000-0000-0000-000000000001';
  member constant uuid := '91000000-0000-0000-0000-000000000002';
  outsider constant uuid := '91000000-0000-0000-0000-000000000005';
  teacher constant uuid := '91000000-0000-0000-0000-000000000006';
  admin constant uuid := '91000000-0000-0000-0000-000000000007';
  room_id constant uuid := '92000000-0000-0000-0000-000000000001';
  other_room constant uuid := '92000000-0000-0000-0000-000000000002';
  device constant uuid := '93000000-0000-0000-0000-000000000001';
  starts constant timestamptz := '2099-12-21 07:00+07';
  ends constant timestamptz := '2099-12-21 09:00+07';
  grp public.bookings;
  equipment_request public.bookings;
  retry public.bookings;
  another public.bookings;
  parent_updated timestamptz;
  i integer;
begin
  perform set_config('request.jwt.claim.sub',leader::text,true);
  begin
    perform public.create_student_group_booking(room_id,starts,ends,3);
    raise exception 'Below minimum accepted';
  exception when check_violation then null; end;
  begin
    perform public.create_student_group_booking(room_id,starts,ends,5);
    raise exception 'Above room capacity accepted';
  exception when check_violation then null; end;
  begin
    insert into public.bookings(room_id,start_time,end_time,student_count)
    values (room_id,starts,ends,4);
    raise exception 'Direct student room booking accepted';
  exception when check_violation then assert sqlerrm = 'student_group_rpc_required'; end;

  grp := public.create_student_group_booking(room_id,starts,ends,4);
  assert grp.status = 'collecting_members' and grp.joined_count = 1;
  assert grp.invite_code ~ '^[A-HJ-NP-Z2-9]{6}$' and grp.checkin_token is null;
  assert grp.expires_at between clock_timestamp() + interval '14 minutes' and clock_timestamp() + interval '15 minutes';
  retry := public.create_student_group_booking(room_id,starts,ends,4);
  assert retry.id = grp.id;
  assert exists (select 1 from public.mobile_busy_booking_slots('2099-12-21') b where b.room_id = grp.room_id);
  assert (select count(*) from public.student_group_members(grp.id)) = 1;
  begin
    perform public.create_linked_equipment_booking(grp.id,device);
    raise exception 'Equipment allowed while collecting';
  exception when check_violation then null; end;
  begin
    update public.booking_settings set minimum_students = 1;
    assert (select minimum_students from public.booking_settings) = 4;
  end;

  perform set_config('request.jwt.claim.sub',outsider::text,true);
  assert not exists (select 1 from public.bookings where id = grp.id);
  assert (select count(*) from public.student_group_members(grp.id)) = 0;
  assert exists (select 1 from public.bookings b where b.room_id = other_room
    and b.student_count = 10 and b.invite_code is null and b.status = 'pending');
  begin
    perform public.create_student_group_booking(room_id,'2099-12-21 13:00+07','2099-12-21 15:00+07',4);
    raise exception 'Legacy student booking overlap accepted';
  exception when exclusion_violation then null; end;
  begin
    perform public.create_student_group_booking(room_id,starts,ends,4);
    raise exception 'Room double-booked';
  exception when exclusion_violation then null; end;
  another := public.create_student_group_booking(other_room,starts,ends,4);
  begin
    perform public.join_student_group_booking(grp.invite_code);
    raise exception 'Student joined overlapping room group';
  exception when exclusion_violation then null; end;
  perform public.cancel_student_group_booking(another.id);

  for i in 2..4 loop
    perform set_config('request.jwt.claim.sub',
      '91000000-0000-0000-0000-' || lpad(i::text,12,'0'),true);
    retry := public.join_student_group_booking(lower(grp.invite_code));
    assert retry.id = grp.id and retry.joined_count = i;
    assert retry.status = case when i = 4 then 'pending'::public.booking_status else 'collecting_members'::public.booking_status end;
    retry := public.join_student_group_booking(grp.invite_code);
    assert retry.joined_count = i;
  end loop;
  assert (select count(*) from public.student_group_members(grp.id)) = 4;
  update public.bookings set status = 'cancelled' where id = grp.id;
  assert not found;
  begin
    perform public.cancel_student_group_booking(grp.id);
    raise exception 'Member cancelled room';
  exception when insufficient_privilege then null; end;
  begin
    perform public.create_linked_equipment_booking(grp.id,device);
    raise exception 'Member borrowed linked equipment';
  exception when insufficient_privilege then null; end;
  begin
    perform public.create_student_group_booking(other_room,starts,ends,4);
    raise exception 'Member created overlapping room group';
  exception when exclusion_violation then null; end;

  perform set_config('request.jwt.claim.sub',outsider::text,true);
  begin
    perform public.join_student_group_booking(grp.invite_code);
    raise exception 'Full group accepted another student';
  exception when no_data_found then null; end;

  perform set_config('request.jwt.claim.sub',leader::text,true);
  equipment_request := public.create_linked_equipment_booking(grp.id,device);
  assert equipment_request.linked_room_booking_id = grp.id and equipment_request.start_time = starts;
  retry := public.create_linked_equipment_booking(grp.id,device);
  assert retry.id = equipment_request.id;
  select b.updated_at into parent_updated from public.bookings b where b.id = grp.id;

  perform set_config('request.jwt.claim.sub',member::text,true);
  assert exists (select 1 from public.bookings where id = equipment_request.id);
  begin
    perform public.cancel_linked_equipment_booking(equipment_request.id);
    raise exception 'Member cancelled equipment';
  exception when insufficient_privilege then null; end;

  perform set_config('request.jwt.claim.sub',leader::text,true);
  perform public.cancel_linked_equipment_booking(equipment_request.id);
  perform public.cancel_linked_equipment_booking(equipment_request.id);
  assert exists (select 1 from public.bookings where id = equipment_request.id and status = 'cancelled');
  assert exists (select 1 from public.bookings where id = grp.id and updated_at > parent_updated);

  perform set_config('request.jwt.claim.sub',member::text,true);
  assert not exists (select 1 from public.bookings where id = equipment_request.id);
  assert (select count(*) from public.app_notifications where booking_id = grp.id and title = 'Thiết bị kèm theo đã hủy') = 1;

  perform set_config('request.jwt.claim.sub',admin::text,true);
  perform set_config('request.jwt.claims',
    '{"sub":"91000000-0000-0000-0000-000000000007","session_id":"91000000-0000-0000-0001-000000000007"}',true);
  assert exists (select 1 from public.uth_admin_bookings where id = grp.id and status = 'pending');
  update public.booking_settings set equipment_policy = 'approved_only';

  perform set_config('request.jwt.claim.sub',leader::text,true);
  perform set_config('request.jwt.claims','{}',true);
  begin
    perform public.create_linked_equipment_booking(grp.id,device);
    raise exception 'Approved-only policy bypassed';
  exception when check_violation then null; end;

  perform set_config('request.jwt.claim.sub',admin::text,true);
  perform set_config('request.jwt.claims',
    '{"sub":"91000000-0000-0000-0000-000000000007","session_id":"91000000-0000-0000-0001-000000000007"}',true);
  -- A reduction after the group was submitted must be checked at approval.
  update public.rooms set capacity = 3 where id = grp.room_id;
  begin
    perform public.uth_admin_decide_booking(grp.id,'approved');
    raise exception 'Approval above current room capacity accepted';
  exception when check_violation then assert sqlerrm = 'booking_asset_unavailable'; end;
  assert exists (select 1 from public.uth_admin_bookings where id = grp.id and status = 'pending');
  update public.rooms set capacity = 4 where id = grp.room_id;
  perform public.uth_admin_decide_booking(grp.id,'approved');
  perform public.uth_admin_decide_booking((select id from public.uth_admin_bookings
    where start_time = '2099-12-21 13:00+07' and requester_role = 'student'), 'approved');
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('request.jwt.claim.sub',member::text,true);
  assert exists (select 1 from public.bookings where id = grp.id and status = 'approved'
     and checkin_token is not null and checkin_short_code ~ '^CHK[A-HJ-NP-Z2-9]{3}$');
  perform set_config('request.jwt.claim.sub',leader::text,true);
  equipment_request := public.create_linked_equipment_booking(grp.id,device);
  perform set_config('request.jwt.claim.sub',admin::text,true);
  perform set_config('request.jwt.claims',
    '{"sub":"91000000-0000-0000-0000-000000000007","session_id":"91000000-0000-0000-0001-000000000007"}',true);
  perform public.uth_admin_decide_booking(equipment_request.id,'approved');
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('request.jwt.claim.sub',leader::text,true);
  perform public.cancel_linked_equipment_booking(equipment_request.id);

  -- An independent equipment request remains available to legacy clients.
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  insert into public.bookings(equipment_id,start_time,end_time) values (device,starts,ends);
  update public.bookings set status = 'cancelled'
  where equipment_id = device and linked_room_booking_id is null;
  assert found;

  -- Rejection of a submitted room also releases its linked device.
  perform set_config('request.jwt.claim.sub',admin::text,true);
  perform set_config('request.jwt.claims',
    '{"sub":"91000000-0000-0000-0000-000000000007","session_id":"91000000-0000-0000-0001-000000000007"}',true);
  update public.booking_settings set equipment_policy = 'pending_or_approved';
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('request.jwt.claim.sub',leader::text,true);
  another := public.create_student_group_booking(other_room,'2099-12-21 15:30+07','2099-12-21 17:30+07',4);
  for i in 2..4 loop
    perform set_config('request.jwt.claim.sub',
      '91000000-0000-0000-0000-' || lpad(i::text,12,'0'),true);
    perform public.join_student_group_booking(another.invite_code);
  end loop;
  perform set_config('request.jwt.claim.sub',leader::text,true);
  equipment_request := public.create_linked_equipment_booking(another.id,device);
  perform set_config('request.jwt.claim.sub',admin::text,true);
  perform set_config('request.jwt.claims',
    '{"sub":"91000000-0000-0000-0000-000000000007","session_id":"91000000-0000-0000-0001-000000000007"}',true);
  perform public.uth_admin_decide_booking(another.id,'rejected');
  assert exists (select 1 from public.bookings where id = equipment_request.id and status = 'cancelled');
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('request.jwt.claim.sub',member::text,true);
  assert not exists (select 1 from public.bookings where id = equipment_request.id);

  perform set_config('request.jwt.claim.sub',teacher::text,true);
  begin
    perform public.join_student_group_booking(grp.invite_code);
    raise exception 'Teacher joined a student group';
  exception when insufficient_privilege then null; end;
  insert into public.bookings(room_id,start_time,end_time,teaching_section_id)
  values (other_room,starts,ends,'94000000-0000-0000-0000-000000000001');
end $$;

-- Force expiry using the test owner, then verify the worker and immediate reuse.
reset role;
do $$
begin
  assert exists (select 1 from realtime.messages
    where topic = 'uth-mobile-booking-owner:91000000-0000-0000-0000-000000000002'
      and event = 'changed' and payload = '{}'::jsonb);
  assert exists (select 1 from realtime.messages
    where topic = 'uth-mobile-booking-slots:rooms:2099-12-21' and event = 'changed');
  assert exists (select 1 from realtime.messages
    where topic = 'uth-admin-bookings' and event = 'booking_changed'
      and payload = '{"new_booking":true}'::jsonb);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000005',true);
select id from public.create_student_group_booking('92000000-0000-0000-0000-000000000001',
  '2099-12-21 15:30+07','2099-12-21 17:30+07',4);
reset role;
update public.bookings set expires_at = clock_timestamp() - interval '1 second'
where status = 'collecting_members';
do $$ begin assert private.expire_group_bookings() = 1; end $$;

set local role authenticated;
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000005',true);
do $$
declare booking public.bookings;
begin
  booking := public.create_student_group_booking('92000000-0000-0000-0000-000000000001',
    '2099-12-21 09:30+07','2099-12-21 11:30+07',4);
  assert booking.status = 'collecting_members';
end $$;
reset role;
update public.bookings set expires_at = clock_timestamp() - interval '1 second'
where status = 'collecting_members';
set local role authenticated;
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000005',true);
do $$
declare booking public.bookings;
begin
  assert not exists (select 1 from public.mobile_busy_booking_slots('2099-12-21')
    where start_time = '2099-12-21 09:30+07');
  booking := public.create_student_group_booking('92000000-0000-0000-0000-000000000001',
    '2099-12-21 09:30+07','2099-12-21 11:30+07',4);
  assert booking.status = 'collecting_members';
  assert (select count(*) from public.bookings where start_time = booking.start_time and status = 'cancelled') = 1;
end $$;
rollback;
