create table private.uth_ai_request_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started timestamptz not null,
  request_count integer not null
);

alter table private.uth_ai_request_limits enable row level security;

create or replace function public.consume_uth_ai_request(p_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_time timestamptz := clock_timestamp();
begin
  insert into private.uth_ai_request_limits as quota (user_id, window_started, request_count)
  values (p_user_id, request_time, 1)
  on conflict (user_id) do update
  set window_started = case
        when quota.window_started <= request_time - interval '1 minute'
        then request_time else quota.window_started end,
      request_count = case
        when quota.window_started <= request_time - interval '1 minute'
        then 1 else quota.request_count + 1 end
  where quota.window_started <= request_time - interval '1 minute'
     or quota.request_count < 5;
  return found;
end;
$$;

revoke all on function public.consume_uth_ai_request(uuid) from public, anon, authenticated;
grant execute on function public.consume_uth_ai_request(uuid) to service_role;
