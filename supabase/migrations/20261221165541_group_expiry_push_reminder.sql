-- A durable per-recipient ledger survives inbox deletion and repeated cron runs.
create table private.group_expiry_reminders (
  booking_id uuid not null references public.bookings(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (booking_id,recipient_id)
);
alter table private.group_expiry_reminders enable row level security;
revoke all on private.group_expiry_reminders from public,anon,authenticated;
alter table private.mobile_push_queue add column reminder_started_at timestamptz;

create function private.enqueue_group_expiry_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  cutoff timestamptz;
  inserted integer;
begin
  perform private.lock_booking_changes();
  cutoff := clock_timestamp();
  with recipients as (
    select b.id as booking_id,b.user_id as recipient_id
    from public.bookings b
    where b.status = 'collecting_members' and b.joined_count < b.student_count
      and b.expires_at > cutoff and b.expires_at <= cutoff + interval '3 minutes'
    union
    select b.id,m.student_id
    from public.bookings b join public.booking_members m on m.booking_id = b.id
    where b.status = 'collecting_members' and b.joined_count < b.student_count
      and b.expires_at > cutoff and b.expires_at <= cutoff + interval '3 minutes'
  ), fresh as (
    insert into private.group_expiry_reminders(booking_id,recipient_id)
    select r.booking_id,r.recipient_id
    from recipients r join public.profiles p on p.id = r.recipient_id
    where p.is_active and p.role = 'student'
    on conflict (booking_id,recipient_id) do nothing
    returning booking_id,recipient_id
  )
  insert into public.app_notifications(recipient_id,booking_id,title,message)
  select recipient_id,booking_id,'Mã mời nhóm sắp hết hạn','Nhóm còn dưới 3 phút để đủ thành viên.'
  from fresh;
  get diagnostics inserted = row_count;
  return inserted;
end $$;
revoke all on function private.enqueue_group_expiry_reminders() from public,anon,authenticated;

create function private.group_expiry_reminder_valid(p_booking_id uuid,p_recipient_id uuid)
returns boolean language sql volatile security definer set search_path = '' as $$
  select exists (
    select 1 from public.bookings b
    join public.profiles p on p.id = p_recipient_id and p.is_active and p.role = 'student'
    where b.id = p_booking_id and b.status = 'collecting_members'
      and b.joined_count < b.student_count and b.expires_at > clock_timestamp()
      and (b.user_id = p_recipient_id or exists (
        select 1 from public.booking_members m
        where m.booking_id = b.id and m.student_id = p_recipient_id
      ))
  );
$$;
revoke all on function private.group_expiry_reminder_valid(uuid,uuid) from public,anon,authenticated;

-- Retain the claim contract used by deployed workers. Expired and already
-- attempted reminders are removed rather than being re-claimed.
create or replace function public.claim_mobile_push_jobs(worker_token text)
returns table(job_id bigint, attempt integer, token text, notice_id bigint)
language plpgsql security definer set search_path = '' as $$
begin
  if worker_token is null or not exists (
    select 1 from vault.decrypted_secrets
    where name = 'uth_mobile_push_worker_token' and decrypted_secret = worker_token
  ) then
    raise exception 'Invalid push worker token' using errcode = '42501';
  end if;
  delete from private.mobile_push_queue q where q.created_at < now() - interval '1 day'
    or (q.attempt >= 5 and q.available_at <= now())
    or (q.reminder_started_at is not null and q.available_at <= now());
  delete from private.mobile_push_queue q using public.app_notifications n
  where n.id = q.notice_id and n.title = 'Mã mời nhóm sắp hết hạn'
    and q.reminder_started_at is null
    and (n.is_read or not private.group_expiry_reminder_valid(n.booking_id,n.recipient_id));
  return query
  with ready as (
    select q.id from private.mobile_push_queue q
    where q.available_at <= now() and q.attempt < 5 and q.reminder_started_at is null
    order by q.available_at,q.id limit 25 for update skip locked
  ), claimed as (
    update private.mobile_push_queue q
    set attempt = q.attempt + 1, available_at = now() + interval '2 minutes'
    from ready where q.id = ready.id
    returning q.id,q.attempt,q.session_id,q.notice_id
  )
  select c.id,c.attempt,d.token,c.notice_id from claimed c
  join private.mobile_push_devices d on d.session_id = c.session_id
  join auth.sessions s on s.id = c.session_id and (s.not_after is null or s.not_after > now())
  join public.app_notifications n on n.id = c.notice_id and not n.is_read;
end $$;
revoke all on function public.claim_mobile_push_jobs(text) from public,anon,authenticated;
grant execute on function public.claim_mobile_push_jobs(text) to service_role;

-- Check the latest booking, recipient, notification, device token and session
-- immediately before FCM submission. A reminder receives one submission even
-- if the worker loses the response; its inbox entry remains available.
create function public.prepare_mobile_push_job(p_job_id bigint,p_attempt integer,p_token text)
returns table(notice_id bigint,reminder boolean,title text,body text,booking_id uuid,expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  notice public.app_notifications%rowtype;
  deadline timestamptz;
  is_reminder boolean;
begin
  perform private.lock_booking_changes();
  select n.* into notice
  from private.mobile_push_queue q
  join private.mobile_push_devices d on d.session_id = q.session_id
  join auth.sessions s on s.id = d.session_id and s.user_id = d.recipient_id
  join public.app_notifications n on n.id = q.notice_id and n.recipient_id = d.recipient_id
  where q.id = p_job_id and q.attempt = p_attempt and q.reminder_started_at is null
    and d.token = p_token and (s.not_after is null or s.not_after > clock_timestamp())
    and not n.is_read
  for update of q;
  if not found then return; end if;
  is_reminder := notice.title = 'Mã mời nhóm sắp hết hạn';
  if is_reminder then
    if not private.group_expiry_reminder_valid(notice.booking_id,notice.recipient_id) then
      return;
    end if;
    select b.expires_at into deadline from public.bookings b where b.id = notice.booking_id;
    update private.mobile_push_queue q set reminder_started_at = clock_timestamp()
    where q.id = p_job_id;
  end if;
  return query select notice.id,is_reminder,
    case when is_reminder then notice.title else 'UTH Lab' end,
    case when is_reminder then notice.message else 'Bạn có thông báo mới.' end,
    case when is_reminder then notice.booking_id else null end,deadline;
end $$;
revoke all on function public.prepare_mobile_push_job(bigint,integer,text) from public,anon,authenticated;
grant execute on function public.prepare_mobile_push_job(bigint,integer,text) to service_role;

select cron.schedule('uth-remind-student-group-expiry','15 seconds',
  'select private.enqueue_group_expiry_reminders()');
notify pgrst,'reload schema';
