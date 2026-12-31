-- A prospective member cannot read another student's booking via RLS.
-- Reveal only invitation fields, never IDs, contact details or check-in tokens.
create function private.preview_student_group_booking(p_invite_code text)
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
      'room_name', r.name,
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

create function public.preview_student_group_booking(p_invite_code text)
returns jsonb language sql stable security invoker set search_path = ''
as $$
  select private.preview_student_group_booking(p_invite_code);
$$;

revoke all on function private.preview_student_group_booking(text),
  public.preview_student_group_booking(text) from public, anon, authenticated;
grant execute on function private.preview_student_group_booking(text),
  public.preview_student_group_booking(text) to authenticated;
