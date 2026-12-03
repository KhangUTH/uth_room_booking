create table public.uth_chat_turns (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  conversation_id uuid not null,
  sent_at timestamptz not null,
  payload jsonb not null check (
    jsonb_typeof(payload) = 'object'
    and payload ? 'text'
    and jsonb_typeof(payload -> 'text') = 'string'
  )
);

create index uth_chat_turns_user_conversation_idx
  on public.uth_chat_turns (user_id, conversation_id, sent_at, id);

alter table public.uth_chat_turns enable row level security;
revoke all on public.uth_chat_turns from public, anon, authenticated;
grant select, insert, update, delete on public.uth_chat_turns to authenticated;

create policy uth_chat_turns_read_own on public.uth_chat_turns
  for select to authenticated using ((select auth.uid()) = user_id);
create policy uth_chat_turns_insert_own on public.uth_chat_turns
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy uth_chat_turns_update_own on public.uth_chat_turns
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy uth_chat_turns_delete_own on public.uth_chat_turns
  for delete to authenticated using ((select auth.uid()) = user_id);

create view public.uth_chat_history with (security_invoker = true) as
select distinct on (user_id, conversation_id)
  user_id,
  conversation_id,
  coalesce(nullif(left(payload ->> 'text', 160), ''), 'Cuộc trò chuyện có ảnh') as title,
  max(sent_at) over (partition by user_id, conversation_id) as last_sent_at
from public.uth_chat_turns
order by user_id, conversation_id, sent_at, id;

revoke all on public.uth_chat_history from public, anon, authenticated;
grant select on public.uth_chat_history to authenticated;
