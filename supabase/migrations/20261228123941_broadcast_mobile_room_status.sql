-- Notify Mobile to reload the room catalog through its existing RLS policies.
create function private.broadcast_mobile_room_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform realtime.send('{}'::jsonb, 'room_status_changed', 'uth-mobile-bookings', true);
  perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-technician', true);
  return null;
end;
$$;

revoke all on function private.broadcast_mobile_room_status() from public, anon, authenticated;

create trigger broadcast_mobile_room_status
after update of is_active on public.rooms
for each row
when (old.is_active is distinct from new.is_active)
execute function private.broadcast_mobile_room_status();
