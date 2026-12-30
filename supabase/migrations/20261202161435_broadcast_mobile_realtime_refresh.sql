create policy uth_mobile_refresh_broadcast_read
on realtime.messages
for select to authenticated
using (
  extension = 'broadcast'
  and case (select realtime.topic())
    when 'uth-mobile-bookings' then (select public.uth_incident_actor_role()) in ('student', 'teacher')
    when 'uth-mobile-technician' then (select public.uth_incident_actor_role()) = 'technician'
    else (
      (select public.uth_incident_actor_role()) in ('student', 'teacher', 'technician')
      and (select realtime.topic()) in (
        'uth-mobile-notices:' || (select auth.uid())::text,
        'uth-mobile-incidents:' || (select auth.uid())::text
      )
    )
  end
);

create function private.broadcast_mobile_refresh()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  account_id uuid;
begin
  case tg_table_name
    when 'bookings' then
      perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-bookings', true);
    when 'app_notifications' then
      account_id := case when tg_op = 'DELETE' then old.recipient_id else new.recipient_id end;
      perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-notices:' || account_id::text, true);
    when 'incident_reports' then
      account_id := case when tg_op = 'DELETE' then old.reporter_id else new.reporter_id end;
      perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-incidents:' || account_id::text, true);
      perform realtime.send('{}'::jsonb, 'changed', 'uth-mobile-technician', true);
  end case;
  return null;
exception when others then
  raise warning 'Mobile refresh broadcast failed for % (SQLSTATE %)', tg_table_name, sqlstate;
  return null;
end;
$$;

revoke all on function private.broadcast_mobile_refresh() from public, anon, authenticated;

create trigger broadcast_mobile_booking_refresh
after insert or update or delete on public.bookings
for each statement execute function private.broadcast_mobile_refresh();

create trigger broadcast_mobile_notice_refresh
after insert or update or delete on public.app_notifications
for each row execute function private.broadcast_mobile_refresh();

create trigger broadcast_mobile_incident_refresh
after insert or update or delete on public.incident_reports
for each row execute function private.broadcast_mobile_refresh();
