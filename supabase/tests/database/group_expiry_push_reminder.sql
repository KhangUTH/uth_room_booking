-- Run on a disposable Supabase database with the reminder migration applied.
-- All test data and config are rolled back in the checked subtransaction.
\set ON_ERROR_STOP on
set plpgsql.check_asserts = on;
do $test$
declare
  lead uuid:=gen_random_uuid(); member uuid:=gen_random_uuid(); outside uuid:=gen_random_uuid();
  room uuid:=gen_random_uuid(); lead_session uuid:=gen_random_uuid();
  token text:='fake-device-'||gen_random_uuid();
  grp public.bookings; other_grp public.bookings;
  notice bigint; qid bigint; j record;
begin
 begin
  insert into auth.users(id,email,raw_app_meta_data) select u,'expiry-test-'||u||'@ut.edu.vn','{"app_role":"student"}'::jsonb from unnest(array[lead,member,outside]) u;
  insert into auth.sessions(id,user_id) values(lead_session,lead);
  insert into private.mobile_push_devices(session_id,recipient_id,token) values(lead_session,lead,token);
  insert into public.rooms(id,name,capacity,ready_pcs) values(room,'Expiry test room',32,32);
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',lead::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',lead)::text,true);
  grp:=public.create_student_group_booking(room,'2099-12-25 07:00+07','2099-12-25 09:00+07',10);
  perform set_config('request.jwt.claim.sub',member::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member)::text,true);
  perform public.join_student_group_booking(grp.invite_code);
  execute 'reset role';
  perform private.enqueue_group_expiry_reminders();
  assert not exists(select 1 from public.app_notifications where booking_id=grp.id and title='Mã mời nhóm sắp hết hạn');
  update public.bookings set expires_at=clock_timestamp()+interval '2 minutes 30 seconds' where id=grp.id;
  perform private.enqueue_group_expiry_reminders();
  perform private.enqueue_group_expiry_reminders();
  assert (select count(*) from public.app_notifications where booking_id=grp.id and title='Mã mời nhóm sắp hết hạn')=2;
  assert not exists(select 1 from public.app_notifications where booking_id=grp.id and recipient_id=outside);
  assert exists(select 1 from public.app_notifications where booking_id=grp.id and recipient_id=member and message='Nhóm còn dưới 3 phút để đủ thành viên.');
  select n.id into notice from public.app_notifications n where booking_id=grp.id and recipient_id=lead and title='Mã mời nhóm sắp hết hạn';
  assert (select count(*) from private.mobile_push_queue q join public.app_notifications n on n.id=q.notice_id where n.booking_id=grp.id and n.title='Mã mời nhóm sắp hết hạn')=1;
  select id into qid from private.mobile_push_queue where notice_id=notice;
  update private.mobile_push_queue set attempt=1 where id=qid;
  select * into j from public.prepare_mobile_push_job(qid,1,token);
  assert j.reminder and j.booking_id=grp.id and j.expires_at is not null and j.notice_id=notice;
  assert not exists(select 1 from public.prepare_mobile_push_job(qid,1,token));
  delete from public.app_notifications where id=notice;
  perform private.enqueue_group_expiry_reminders();
  assert not exists(select 1 from public.app_notifications where booking_id=grp.id and recipient_id=lead and title='Mã mời nhóm sắp hết hạn');
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',lead::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',lead)::text,true);
  other_grp:=public.create_student_group_booking(room,'2099-12-25 09:30+07','2099-12-25 11:30+07',10);
  execute 'reset role';
  update public.bookings set expires_at=clock_timestamp()+interval '2 minutes' where id=other_grp.id;
  perform private.enqueue_group_expiry_reminders();
  select q.id into qid from private.mobile_push_queue q join public.app_notifications n on n.id=q.notice_id where n.booking_id=other_grp.id and n.title='Mã mời nhóm sắp hết hạn';
  assert qid is not null;
  update private.mobile_push_queue set attempt=1 where id=qid;
  update public.bookings set status='cancelled' where id=other_grp.id;
  assert not exists(select 1 from public.prepare_mobile_push_job(qid,1,token));
  execute 'set local role authenticated';
  other_grp:=public.create_student_group_booking(room,'2099-12-25 13:00+07','2099-12-25 15:00+07',10);
  execute 'reset role';
  update public.bookings set expires_at=clock_timestamp()-interval '1 second' where id=other_grp.id;
  perform private.enqueue_group_expiry_reminders();
  assert not exists(select 1 from public.app_notifications where booking_id=other_grp.id and title='Mã mời nhóm sắp hết hạn');
  -- A group that fills while a reminder waits must not receive that push.
  update public.booking_settings set minimum_students=2;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',lead::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',lead)::text,true);
  other_grp:=public.create_student_group_booking(room,'2099-12-25 15:30+07','2099-12-25 17:30+07',2);
  execute 'reset role';
  update public.bookings set expires_at=clock_timestamp()+interval '2 minutes' where id=other_grp.id;
  perform private.enqueue_group_expiry_reminders();
  select q.id into qid from private.mobile_push_queue q join public.app_notifications n on n.id=q.notice_id where n.booking_id=other_grp.id and n.title='Mã mời nhóm sắp hết hạn';
  assert qid is not null;
  update private.mobile_push_queue set attempt=1 where id=qid;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',member::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member)::text,true);
  assert (public.join_student_group_booking(other_grp.invite_code)).status='pending';
  execute 'reset role';
  assert not exists(select 1 from public.prepare_mobile_push_job(qid,1,token));
  perform private.enqueue_group_expiry_reminders();
  assert (select count(*) from public.app_notifications where booking_id=other_grp.id and title='Mã mời nhóm sắp hết hạn')=1;
  delete from private.mobile_push_devices where session_id=lead_session;
  assert not exists(select 1 from private.mobile_push_queue where session_id=lead_session);
  raise sqlstate 'P9876';
 exception when sqlstate 'P9876' then null;
 end;
end $test$;
select 'PASS: 3 minute window, joined users only, exact copy, push disabled, durable deduplication, one submission, full/cancelled/expired suppression, token revoked; rollback' as result;
