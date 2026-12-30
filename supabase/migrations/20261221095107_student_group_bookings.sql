-- Keep the existing pending status for the admin review API.
alter table public.rooms add column ready_pcs integer
  check (ready_pcs >= 0 and (capacity is null or ready_pcs <= capacity));

create table public.booking_settings (
  singleton boolean primary key default true check (singleton),
  minimum_students integer not null default 10 check (minimum_students > 0),
  equipment_policy text not null default 'pending_or_approved'
    check (equipment_policy in ('pending_or_approved', 'approved_only'))
);
insert into public.booking_settings default values;
alter table public.booking_settings enable row level security;
revoke all on public.booking_settings from public, anon, authenticated;
grant select, update (minimum_students, equipment_policy) on public.booking_settings to authenticated;
create policy booking_settings_read on public.booking_settings for select to authenticated
using ((select public.uth_incident_actor_role()) is not null);
create policy booking_settings_admin on public.booking_settings for update to authenticated
using ((select public.uth_admin_profile_read_allowed()))
with check ((select public.uth_admin_profile_read_allowed()));

alter table public.bookings
  add column invite_code text unique check (invite_code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  add column expires_at timestamptz,
  add column joined_count integer not null default 0,
  add column checkin_token uuid unique,
  add column checkin_short_code text unique,
  add column linked_room_booking_id uuid references public.bookings(id) on delete cascade,
  add column updated_at timestamptz not null default now(),
  add constraint bookings_group_details check (
    (invite_code is null and expires_at is null and joined_count = 0)
    or (room_id is not null and invite_code is not null and expires_at is not null
        and student_count is not null and joined_count between 1 and student_count)
  ),
  add constraint bookings_collecting_group check (
    status <> 'collecting_members' or invite_code is not null
  ),
  add constraint bookings_linked_equipment check (
    linked_room_booking_id is null or equipment_id is not null
  ),
  add constraint bookings_checkin_credentials check (
    (checkin_token is null and checkin_short_code is null)
    or (invite_code is not null and status = 'approved'
        and checkin_token is not null and checkin_short_code is not null)
  );

alter table public.bookings drop constraint no_room_overlap;
alter table public.bookings add constraint no_room_overlap
  exclude using gist (room_id with =, tstzrange(start_time,end_time) with &&)
  where (room_id is not null and status in ('collecting_members','pending','approved'));
create index bookings_group_expiry_idx on public.bookings(expires_at)
  where status = 'collecting_members';
create index bookings_linked_room_idx on public.bookings(linked_room_booking_id)
  where linked_room_booking_id is not null;

create table public.booking_members (
  booking_id uuid not null references public.bookings(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete restrict,
  joined_at timestamptz not null default now(),
  primary key (booking_id, student_id)
);
create index booking_members_student_idx on public.booking_members(student_id,booking_id);
alter table public.booking_members enable row level security;
revoke all on public.booking_members from public, anon, authenticated;
grant select on public.booking_members to authenticated;

-- One short transaction lock serializes booking changes, including legacy inserts
-- and admin decisions. Acquire it before any booking row is locked.
create function private.lock_booking_changes()
returns void language sql set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended('uth-booking-changes', 0));
$$;
create function private.lock_booking_statement()
returns trigger language plpgsql set search_path = '' as $$
begin
  perform private.lock_booking_changes();
  return null;
end $$;
create trigger lock_booking_statement before insert or update or delete on public.bookings
for each statement execute function private.lock_booking_statement();

create function private.expire_group_bookings()
returns integer language plpgsql security definer set search_path = '' as $$
declare expired integer;
begin
  perform private.lock_booking_changes();
  update public.bookings set status = 'cancelled'
  where status = 'collecting_members' and expires_at <= clock_timestamp();
  get diagnostics expired = row_count;
  return expired;
end $$;

-- Reclaim expired holds synchronously when another booking is inserted,
-- even if the scheduled worker has not run yet.
create function private.reclaim_expired_booking_slots()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.expire_group_bookings();
  return null;
end $$;
create trigger reclaim_expired_booking_slots before insert on public.bookings
for each statement execute function private.reclaim_expired_booking_slots();

create function private.student_room_slot_conflict(student uuid, starts timestamptz,
  ends timestamptz, excluded uuid)
returns boolean language sql volatile security definer set search_path = '' as $$
  select exists (
    select 1 from public.bookings b
    where b.room_id is not null and b.id is distinct from excluded
      and b.status in ('collecting_members','pending','approved')
      and (b.status <> 'collecting_members' or b.expires_at > clock_timestamp())
      and b.start_time < ends and starts < b.end_time
      and (b.user_id = student or exists (
        select 1 from public.booking_members m where m.booking_id = b.id and m.student_id = student
      ))
  );
$$;

create or replace function private.prevent_student_room_overlap()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.room_id is not null and new.status in ('collecting_members','pending','approved')
    and exists (select 1 from public.profiles p where p.id = new.user_id and p.role = 'student')
    and private.student_room_slot_conflict(new.user_id,new.start_time,new.end_time,new.id)
  then
    raise exception 'student_room_slot_conflict' using errcode = '23P01';
  end if;
  return new;
end $$;

-- Existing teacher and independent equipment validation remains in place.
-- New student room bookings must use the group RPC; legacy rows remain valid.
create or replace function private.validate_mobile_booking()
returns trigger language plpgsql set search_path = '' as $$
declare
  requester_role public.user_role;
  maximum_students integer;
  minimum_students integer;
  parent public.bookings%rowtype;
  policy text;
begin
  select p.role into requester_role from public.profiles p where p.id = new.user_id and p.is_active;
  if requester_role is null or requester_role not in ('student','teacher') or
     new.status not in ('pending','collecting_members') then
    raise exception 'Invalid booking requester or status' using errcode = '23514';
  end if;
  if new.start_time <= statement_timestamp() or
    ((new.start_time at time zone 'Asia/Ho_Chi_Minh')::time,
     (new.end_time at time zone 'Asia/Ho_Chi_Minh')::time)
      not in ((time '07:00',time '09:00'),(time '09:30',time '11:30'),(time '13:00',time '15:00'),(time '15:30',time '17:30')) or
    (new.start_time at time zone 'Asia/Ho_Chi_Minh')::date <> (new.end_time at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Invalid booking slot' using errcode = '23514';
  end if;
  if new.room_id is not null then
    select coalesce(r.ready_pcs,r.capacity) into maximum_students
    from public.rooms r where r.id = new.room_id and r.is_active and not r.is_archived;
    if maximum_students is null then raise exception 'Room unavailable' using errcode = '23514'; end if;
    if requester_role = 'student' then
      select s.minimum_students into minimum_students from public.booking_settings s;
      if new.student_count is null or new.student_count not between minimum_students and maximum_students
        or new.teaching_section_id is not null then
        raise exception 'Invalid student group size' using errcode = '23514';
      end if;
      if new.status <> 'collecting_members' or new.invite_code is null or
        new.joined_count <> 1 or new.expires_at <= clock_timestamp() then
        raise exception 'student_group_rpc_required' using errcode = '23514';
      end if;
    elsif new.status <> 'pending' or new.invite_code is not null or new.student_count is not null
      or not exists (select 1 from public.teaching_sections s
                     where s.id = new.teaching_section_id and s.lecturer_id = new.user_id) then
      raise exception 'Teaching section not assigned' using errcode = '23514';
    end if;
  elsif new.status <> 'pending' or new.student_count is not null or new.teaching_section_id is not null
    or not exists (select 1 from public.equipment e
      where e.id = new.equipment_id and e.room_id is null and e.status = 'available') then
    raise exception 'Equipment unavailable or invalid booking details' using errcode = '23514';
  end if;
  if new.linked_room_booking_id is not null then
    select * into parent from public.bookings where id = new.linked_room_booking_id;
    select s.equipment_policy into policy from public.booking_settings s;
    if parent.id is null or parent.invite_code is null or parent.user_id <> new.user_id
      or parent.room_id is null or (parent.start_time,parent.end_time) <> (new.start_time,new.end_time)
      or not (parent.status = 'approved' or
        (parent.status = 'pending' and policy = 'pending_or_approved')) then
      raise exception 'linked_room_booking_not_allowed' using errcode = '23514';
    end if;
  end if;
  return new;
end $$;

-- Member visibility, including only active linked equipment for members.
create function private.can_read_group_booking(booking uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select public.uth_admin_profile_read_allowed()) or exists (
    select 1 from public.booking_members m
    join public.profiles p on p.id = m.student_id
    where m.booking_id = booking and m.student_id = (select auth.uid())
      and p.is_active and p.role = 'student'
  );
$$;
grant execute on function private.can_read_group_booking(uuid) to authenticated;
create policy booking_members_read on public.booking_members for select to authenticated
using (private.can_read_group_booking(booking_id));
create policy bookings_group_member_read on public.bookings for select to authenticated
using (
  (room_id is not null and private.can_read_group_booking(id))
  or (linked_room_booking_id is not null and status in ('pending','approved')
      and private.can_read_group_booking(linked_room_booking_id))
  or (select public.uth_admin_profile_read_allowed())
);

-- Shared slot API immediately treats elapsed holds as free.
create or replace function private.mobile_busy_booking_slots(day date)
returns table (room_id uuid, equipment_id uuid, start_time timestamptz)
language sql stable security definer set search_path = '' as $$
select b.room_id,b.equipment_id,b.start_time from public.bookings b
where b.start_time >= (day::timestamp at time zone 'Asia/Ho_Chi_Minh')
and b.start_time < ((day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh')
and (b.status in ('pending','approved') or
  (b.status = 'collecting_members' and b.expires_at > statement_timestamp()))
and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.is_active and p.role in ('student','teacher'));
$$;

create function private.random_booking_code(code_length integer)
returns text language plpgsql volatile set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  bytes bytea := uuid_send(gen_random_uuid());
  result text := '';
begin
  for i in 0..code_length-1 loop
    result := result || substr(alphabet, 1 + get_byte(bytes,i) % length(alphabet), 1);
  end loop;
  return result;
end $$;

create function public.create_student_group_booking(p_room_id uuid, p_start_time timestamptz,
  p_end_time timestamptz, p_student_count integer)
returns public.bookings language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  booking public.bookings%rowtype;
  code text;
begin
  if (select public.uth_incident_actor_role()) is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  perform private.lock_booking_changes();
  perform private.expire_group_bookings();
  select * into booking from public.bookings b where b.user_id = caller
    and b.room_id = p_room_id and b.start_time = p_start_time and b.end_time = p_end_time
    and b.student_count = p_student_count and b.invite_code is not null
    and b.status in ('collecting_members','pending','approved');
  if found then return booking; end if;
  perform 1 from public.rooms r where r.id = p_room_id for share;
  perform 1 from public.booking_settings for share;
  loop
    code := private.random_booking_code(6);
    exit when not exists (select 1 from public.bookings b where b.invite_code = code);
  end loop;
  insert into public.bookings(user_id,room_id,start_time,end_time,student_count,status,
    invite_code,expires_at,joined_count)
  values (caller,p_room_id,p_start_time,p_end_time,p_student_count,'collecting_members',
    code,least(clock_timestamp() + interval '15 minutes',p_start_time),1)
  returning * into booking;
  insert into public.booking_members(booking_id,student_id) values (booking.id,caller);
  if booking.student_count = 1 then
    update public.bookings set status = 'pending' where id = booking.id returning * into booking;
  end if;
  return booking;
end $$;

create function public.join_student_group_booking(p_invite_code text)
returns public.bookings language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  booking public.bookings%rowtype;
begin
  if (select public.uth_incident_actor_role()) is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  perform private.lock_booking_changes();
  select * into booking from public.bookings b where b.invite_code = upper(trim(p_invite_code)) for update;
  if not found then raise exception 'group_unavailable' using errcode = 'P0002'; end if;
  if booking.status not in ('collecting_members','pending','approved') or
    (booking.status = 'collecting_members' and booking.expires_at <= clock_timestamp()) then
    raise exception 'group_unavailable' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.booking_members m where m.booking_id = booking.id and m.student_id = caller) then
    return booking;
  end if;
  if booking.status <> 'collecting_members' or booking.joined_count >= booking.student_count then
    raise exception 'group_unavailable' using errcode = 'P0002';
  end if;
  if private.student_room_slot_conflict(caller,booking.start_time,booking.end_time,booking.id) then
    raise exception 'student_room_slot_conflict' using errcode = '23P01';
  end if;
  insert into public.booking_members(booking_id,student_id) values (booking.id,caller);
  update public.bookings set joined_count = joined_count + 1,
    status = case when joined_count + 1 = student_count then 'pending'::public.booking_status else status end
  where id = booking.id returning * into booking;
  return booking;
end $$;

create function public.cancel_student_group_booking(p_booking_id uuid)
returns public.bookings language plpgsql security definer set search_path = '' as $$
declare booking public.bookings%rowtype;
begin
  if (select public.uth_incident_actor_role()) is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  perform private.lock_booking_changes();
  select * into booking from public.bookings b
  where b.id = p_booking_id and b.user_id = auth.uid() and b.invite_code is not null for update;
  if not found or booking.status not in ('collecting_members','pending','cancelled') then
    raise exception 'group_cancel_not_allowed' using errcode = '42501';
  end if;
  if booking.status <> 'cancelled' then
    update public.bookings set status = 'cancelled' where id = booking.id returning * into booking;
  end if;
  return booking;
end $$;

create function public.create_linked_equipment_booking(p_room_booking_id uuid, p_equipment_id uuid)
returns public.bookings language plpgsql security definer set search_path = '' as $$
declare
  parent public.bookings%rowtype;
  booking public.bookings%rowtype;
begin
  if (select public.uth_incident_actor_role()) is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  perform private.lock_booking_changes();
  select * into parent from public.bookings b where b.id = p_room_booking_id
    and b.user_id = auth.uid() and b.invite_code is not null for update;
  if not found then raise exception 'linked_room_booking_not_allowed' using errcode = '42501'; end if;
  select * into booking from public.bookings b where b.linked_room_booking_id = parent.id
    and b.equipment_id = p_equipment_id and b.status in ('pending','approved');
  if found then return booking; end if;
  insert into public.bookings(user_id,equipment_id,start_time,end_time,linked_room_booking_id)
  values (parent.user_id,p_equipment_id,parent.start_time,parent.end_time,parent.id)
  returning * into booking;
  return booking;
end $$;

create function public.cancel_linked_equipment_booking(p_booking_id uuid)
returns public.bookings language plpgsql security definer set search_path = '' as $$
declare booking public.bookings%rowtype;
begin
  if (select public.uth_incident_actor_role()) is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  perform private.lock_booking_changes();
  select * into booking from public.bookings b where b.id = p_booking_id
    and b.linked_room_booking_id is not null and b.user_id = auth.uid() for update;
  if not found or booking.status not in ('pending','approved','cancelled') then
    raise exception 'equipment_cancel_not_allowed' using errcode = '42501';
  end if;
  if booking.status <> 'cancelled' then
    if booking.start_time <= clock_timestamp() then
      raise exception 'booking_already_started' using errcode = '23514';
    end if;
    update public.bookings set status = 'cancelled' where id = booking.id returning * into booking;
  end if;
  return booking;
end $$;

-- Supply display names without broadening access to profiles.
create function public.student_group_members(p_booking_id uuid)
returns table(student_id uuid, display_name text, is_leader boolean, joined_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select m.student_id, coalesce(nullif(trim(p.full_name),''),'Sinh viên'),
    m.student_id = b.user_id, m.joined_at
  from public.booking_members m join public.profiles p on p.id = m.student_id
  join public.bookings b on b.id = m.booking_id
  where m.booking_id = p_booking_id and private.can_read_group_booking(p_booking_id)
  order by (m.student_id = b.user_id) desc, m.joined_at, m.student_id;
$$;

create function private.update_group_booking_details()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.updated_at := clock_timestamp();
  if new.invite_code is not null and new.status in ('pending','approved')
    and new.joined_count <> new.student_count then
    raise exception 'group_members_incomplete' using errcode = '23514';
  end if;
  if new.invite_code is not null and new.status = 'approved' and old.status <> 'approved' then
    new.checkin_token := gen_random_uuid();
    loop
      new.checkin_short_code := 'CHK' || private.random_booking_code(3);
      exit when not exists (select 1 from public.bookings b
                            where b.checkin_short_code = new.checkin_short_code);
    end loop;
  elsif new.status <> 'approved' then
    new.checkin_token := null;
    new.checkin_short_code := null;
  end if;
  return new;
end $$;
create trigger update_group_booking_details before update on public.bookings
for each row execute function private.update_group_booking_details();

-- Propagate cancellation/rejection of a room to its linked equipment. On any
-- linked change, touch the parent for clients that cannot see cancelled children.
create function private.refresh_linked_room_booking()
returns trigger language plpgsql security definer set search_path = '' as $$
declare parent_id uuid;
begin
  if tg_op = 'UPDATE' and old.status is distinct from new.status
    and new.invite_code is not null and new.status in ('cancelled','rejected') then
    update public.bookings set status = 'cancelled'
    where linked_room_booking_id = new.id and status in ('pending','approved');
  end if;
  parent_id := case when tg_op = 'DELETE' then old.linked_room_booking_id else new.linked_room_booking_id end;
  if parent_id is not null then
    update public.bookings set updated_at = clock_timestamp() where id = parent_id;
  end if;
  return null;
end $$;
create trigger refresh_linked_room_booking after insert or update or delete on public.bookings
for each row execute function private.refresh_linked_room_booking();

create or replace function private.notify_booking_status()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  notification_title text;
  asset_name text;
  slot_label text;
begin
  if (tg_op = 'UPDATE' and new.status is not distinct from old.status)
    or new.status = 'collecting_members' then return new; end if;
  notification_title := case new.status
    when 'pending' then 'Đã gửi đăng ký'
    when 'approved' then 'Đăng ký đã được duyệt'
    when 'rejected' then 'Đăng ký bị từ chối'
    when 'cancelled' then 'Đăng ký đã được hủy'
    when 'completed' then 'Đã hoàn thành lượt sử dụng'
  end;
  if new.room_id is not null then
    select r.name into asset_name from public.rooms r where r.id = new.room_id;
  else
    select e.name into asset_name from public.equipment e where e.id = new.equipment_id;
  end if;
  insert into public.app_notifications(recipient_id,booking_id,title,message)
  values (new.user_id,new.id,notification_title,
    coalesce(asset_name,'Tài sản đăng ký') || ' · ' ||
    to_char(new.start_time at time zone 'Asia/Ho_Chi_Minh','HH24:MI DD/MM/YYYY'));
  if new.invite_code is not null then
    insert into public.app_notifications(recipient_id,booking_id,title,message)
    select m.student_id,new.id,notification_title,
      coalesce(asset_name,'Phòng đăng ký') || ' · ' ||
      to_char(new.start_time at time zone 'Asia/Ho_Chi_Minh','HH24:MI DD/MM/YYYY')
    from public.booking_members m where m.booking_id = new.id and m.student_id <> new.user_id;
  elsif new.linked_room_booking_id is not null and tg_op = 'UPDATE'
    and old.status in ('pending','approved') and new.status = 'cancelled'
    and auth.uid() = new.user_id then
    slot_label := case (new.start_time at time zone 'Asia/Ho_Chi_Minh')::time
      when time '07:00' then '1' when time '09:30' then '2'
      when time '13:00' then '3' when time '15:30' then '4' end;
    insert into public.app_notifications(recipient_id,booking_id,title,message)
    select m.student_id,new.linked_room_booking_id,'Thiết bị kèm theo đã hủy',
      'Đại diện đã hủy ' || coalesce(asset_name,'thiết bị') || ' kèm theo Ca ' ||
      slot_label || ' (' || to_char(new.start_time at time zone 'Asia/Ho_Chi_Minh','DD/MM') || ')'
    from public.booking_members m
    where m.booking_id = new.linked_room_booking_id and m.student_id <> new.user_id;
  end if;
  return new;
end $$;

-- Preserve scoped channels; the existing broad channel remains available.
create function private.broadcast_group_booking_refresh()
returns trigger language plpgsql security definer set search_path = '' as $$
declare booking public.bookings%rowtype; member_id uuid;
begin
  booking := case when tg_op = 'DELETE' then old else new end;
  if booking.invite_code is null then return null; end if;
  for member_id in select m.student_id from public.booking_members m
    where m.booking_id = booking.id and m.student_id <> booking.user_id
  loop
    perform realtime.send('{}'::jsonb,'changed','uth-mobile-booking-owner:' || member_id::text,true);
  end loop;
  return null;
exception when others then
  raise warning 'Group booking broadcast failed (SQLSTATE %)', sqlstate;
  return null;
end $$;
create trigger broadcast_group_booking_refresh after insert or update or delete on public.bookings
for each row execute function private.broadcast_group_booking_refresh();

-- Retain private helpers for definer RPCs/triggers only.
alter function private.lock_booking_statement() security definer;
revoke all on function private.lock_booking_changes(), private.lock_booking_statement(),
  private.expire_group_bookings(), private.reclaim_expired_booking_slots(),
  private.student_room_slot_conflict(uuid,timestamptz,timestamptz,uuid),
  private.can_read_group_booking(uuid), private.random_booking_code(integer),
  private.update_group_booking_details(), private.refresh_linked_room_booking(),
  private.broadcast_group_booking_refresh()
from public, anon, authenticated;
grant execute on function private.can_read_group_booking(uuid) to authenticated;

revoke all on function public.create_student_group_booking(uuid,timestamptz,timestamptz,integer),
  public.join_student_group_booking(text), public.cancel_student_group_booking(uuid),
  public.create_linked_equipment_booking(uuid,uuid), public.cancel_linked_equipment_booking(uuid),
  public.student_group_members(uuid)
from public, anon, authenticated;
grant execute on function public.create_student_group_booking(uuid,timestamptz,timestamptz,integer),
  public.join_student_group_booking(text), public.cancel_student_group_booking(uuid),
  public.create_linked_equipment_booking(uuid,uuid), public.cancel_linked_equipment_booking(uuid),
  public.student_group_members(uuid)
to authenticated;

select cron.schedule('uth-expire-student-group-bookings','* * * * *',
  'select private.expire_group_bookings()');
notify pgrst, 'reload schema';
create or replace function private.broadcast_scoped_mobile_booking_refresh()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  old_owner uuid;
  new_owner uuid;
  old_topic text;
  new_topic text;
begin
  if tg_op = 'UPDATE' and old is not distinct from new then
    return null;
  end if;

  if tg_op <> 'INSERT' then
    old_owner := old.user_id;
    if old.status in ('collecting_members', 'pending', 'approved') then
      old_topic := 'uth-mobile-booking-slots:' ||
        case when old.room_id is not null then 'rooms:' else 'equipment:' end ||
        to_char(old.start_time at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD');
    end if;
  end if;

  if tg_op <> 'DELETE' then
    new_owner := new.user_id;
    if new.status in ('collecting_members', 'pending', 'approved') then
      new_topic := 'uth-mobile-booking-slots:' ||
        case when new.room_id is not null then 'rooms:' else 'equipment:' end ||
        to_char(new.start_time at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD');
    end if;
  end if;

  if old_owner is not null and old_owner is distinct from new_owner then
    perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-booking-owner:' || old_owner::text, true);
  end if;
  if new_owner is not null then
    perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-booking-owner:' || new_owner::text, true);
  end if;

  -- Approving a pending booking changes the owner's view but keeps its slot held.
  if tg_op = 'UPDATE' and old_topic is not distinct from new_topic
    and (old.room_id, old.equipment_id, old.start_time, old.end_time)
      is not distinct from (new.room_id, new.equipment_id, new.start_time, new.end_time) then
    return null;
  end if;
  if old_topic is not null and old_topic is distinct from new_topic then
    perform realtime.send('{}'::jsonb, 'changed', old_topic, true);
  end if;
  if new_topic is not null then
    perform realtime.send('{}'::jsonb, 'changed', new_topic, true);
  end if;
  return null;
exception when others then
  raise warning 'Scoped mobile booking broadcast failed (SQLSTATE %)', sqlstate;
  return null;
end;
$$;

revoke all on function private.broadcast_scoped_mobile_booking_refresh() from public, anon, authenticated;


create or replace function public.uth_admin_decide_booking(booking_id uuid, decision text)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  booking public.bookings%rowtype;
begin
  if not (select public.uth_admin_profile_read_allowed()) then
    raise exception 'Active admin required' using errcode = '42501';
  end if;
  if decision is null or decision not in ('approved', 'rejected') then
    raise exception 'Invalid booking decision' using errcode = '23514';
  end if;

  perform private.lock_booking_changes();
  select b.* into booking
  from public.bookings b
  where b.id = booking_id and b.status = 'pending'
  for update;
  if not found then
    raise exception 'Booking is no longer pending' using errcode = 'P0002';
  end if;

  if decision = 'approved' then
    -- Keep the asset status stable until the decision commits.
    if booking.room_id is not null then
      perform 1 from public.rooms r
      where r.id = booking.room_id and r.is_active and not r.is_archived
        and (booking.invite_code is null or booking.student_count <= coalesce(r.ready_pcs,r.capacity))
      for share;
    else
      perform 1 from public.equipment e
      where e.id = booking.equipment_id and e.room_id is null and e.status = 'available'
      for share;
    end if;
    if not found then
      raise exception 'booking_asset_unavailable' using errcode = '23514';
    end if;
    if booking.start_time <= clock_timestamp() then
      raise exception 'booking_already_started' using errcode = '23514';
    end if;
  end if;

  update public.bookings
  set status = decision::public.booking_status
  where id = booking.id;
end;
$$;

revoke all on function public.uth_admin_decide_booking(uuid, text) from public, anon, authenticated;
grant execute on function public.uth_admin_decide_booking(uuid, text) to authenticated;

notify pgrst, 'reload schema';


-- An old admin notification consumer treats new_booking as a submitted request.
create or replace function private.broadcast_admin_booking_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform realtime.send(
    jsonb_build_object('new_booking', coalesce(new.status = 'pending' and
      (tg_op = 'INSERT' or (tg_op = 'UPDATE' and old.status = 'collecting_members')),false)),
    'booking_changed','uth-admin-bookings',true);
  return null;
exception when others then
  raise warning 'Admin booking broadcast failed (SQLSTATE %)', sqlstate;
  return null;
end $$;
