-- Existing clients can still submit without a request identifier.
alter table public.maintenance_proposals add column request_id uuid;
create unique index maintenance_proposals_request_uidx
  on public.maintenance_proposals(proposer_id, request_id)
  where request_id is not null;
grant insert(request_id) on public.maintenance_proposals to authenticated;

-- A prospective member cannot read another student's booking via RLS.
-- Reveal only invitation fields, never IDs, contact details or check-in tokens.
create or replace function private.preview_student_group_booking(p_invite_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  code text := upper(trim(p_invite_code));
  result jsonb;
begin
  if auth.uid() is null or public.uth_incident_actor_role() is distinct from 'student' then
    raise exception 'student_required' using errcode = '42501';
  end if;
  if code ~ '^[A-Z0-9]{6}$' then
    select jsonb_build_object(
      'expires_at', b.expires_at,
      'server_now', statement_timestamp(),
      'room_name', r.name,
      'location', r.location,
      'joined_count', b.joined_count,
      'student_count', b.student_count,
      'start_time', b.start_time,
      'leader_name', coalesce(nullif(trim(p.full_name), ''), 'Sinh viên')
    ) into result
    from public.bookings b
    join public.rooms r on r.id = b.room_id
    join public.profiles p on p.id = b.user_id
    where b.invite_code = code and b.status = 'collecting_members'
      and b.expires_at > statement_timestamp()
      and b.start_time > statement_timestamp()
      and b.joined_count < b.student_count;
  end if;
  if result is null then
    raise exception 'group_unavailable' using errcode = 'P0002';
  end if;
  return result;
end;
$$;
