-- The mobile and admin group limits use configured room capacity. ready_pcs remains available for technical reporting.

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
    select r.capacity into maximum_students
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
        and (booking.invite_code is null or booking.student_count <= r.capacity)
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

notify pgrst, 'reload schema';
