alter table public.uth_chat_turns
  add column deleted_at timestamptz;

create function public.guard_uth_chat_turn_deletion()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    -- Older app builds still use DELETE. Keep their operation compatible.
    update public.uth_chat_turns
    set deleted_at = statement_timestamp()
    where id = old.id and deleted_at is null;
    return null;
  end if;

  if tg_op = 'UPDATE' and old.deleted_at is not null then
    -- ON CONFLICT locks the existing row before this check.
    return null;
  end if;
  if new.deleted_at is not null then
    new.deleted_at := statement_timestamp();
    new.payload := '{"text":""}'::jsonb;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_uth_chat_turn_deletion() from public, anon, authenticated;

create trigger uth_chat_turn_keep_deletions
before insert or update on public.uth_chat_turns
for each row execute function public.guard_uth_chat_turn_deletion();

create trigger uth_chat_turn_legacy_delete
before delete on public.uth_chat_turns
for each row when (current_user = 'authenticated')
execute function public.guard_uth_chat_turn_deletion();

create or replace view public.uth_chat_history with (security_invoker = true) as
select distinct on (user_id, conversation_id)
  user_id,
  conversation_id,
  coalesce(nullif(left(payload ->> 'text', 160), ''), 'Cuộc trò chuyện có ảnh') as title,
  max(sent_at) over (partition by user_id, conversation_id) as last_sent_at
from public.uth_chat_turns
where deleted_at is null
order by user_id, conversation_id, sent_at, id;
