create policy uth_mobile_booking_broadcast_read
on realtime.messages
for select to authenticated
using (
  extension = 'broadcast'
  and (select public.uth_incident_actor_role()) in ('student', 'teacher')
  and (
    (select realtime.topic()) = 'uth-mobile-booking-owner:' || (select auth.uid())::text
    or (select realtime.topic()) ~ '^uth-mobile-booking-slots:(rooms|equipment):[0-9]{4}-[0-9]{2}-[0-9]{2}$'
  )
);

create function private.broadcast_scoped_mobile_booking_refresh()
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
    if old.status in ('pending', 'approved') then
      old_topic := 'uth-mobile-booking-slots:' ||
        case when old.room_id is not null then 'rooms:' else 'equipment:' end ||
        to_char(old.start_time at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD');
    end if;
  end if;

  if tg_op <> 'DELETE' then
    new_owner := new.user_id;
    if new.status in ('pending', 'approved') then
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

-- Keep the previous statement-level broadcast for installed app versions.
create trigger broadcast_scoped_mobile_booking_refresh
after insert or update or delete on public.bookings
for each row execute function private.broadcast_scoped_mobile_booking_refresh();
