create function public.uth_chat_input_is_sensitive(input text)
returns boolean
language sql
immutable
strict
set search_path = ''
as $sql$
  select translate(normalize(input, NFKC), U&'\200B\200C\200D\FEFF', '') ~* $rx$[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+|\d(?:[ .-]?\d){5,}|\m(AIza[\w-]{20,}|sb_(secret|publishable)_[\w-]{12,}|sk-[\w-]{12,}|gh[pousr]_[\w-]{12,}|eyJ[\w-]+\.[\w-]+\.[\w-]+)\M|-----BEGIN [A-Z ]*PRIVATE KEY-----|(m[ậa]t kh[ẩa]u|pass(word|phrase)?|api[ _-]?key|secret( key)?|(access |refresh )?token|otp|m[ãa] (x[áa]c th[ựu]c|sinh vi[êe]n)|cccd|mssv)\s*((c[ủu]a (t[ôo]i|m[ìi]nh|em)\s*)?(l[àa]\s+|[:=]\s*)|(?=\S{8,}(\s|$))\s+)\S+$rx$;
$sql$;

revoke all on function public.uth_chat_input_is_sensitive(text) from public, anon;
grant execute on function public.uth_chat_input_is_sensitive(text) to authenticated;

create function public.scrub_uth_chat_history_input()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if public.uth_chat_input_is_sensitive(new.payload ->> 'text') then
    new.payload := jsonb_build_object(
      'text', 'Nội dung nhạy cảm đã được ẩn.',
      'reply', jsonb_build_object(
        'type', 'text',
        'text', 'Bạn hãy bỏ mật khẩu, mã xác thực hoặc thông tin cá nhân rồi gửi lại nhé.'
      )
    );
  end if;
  return new;
end;
$$;

revoke all on function public.scrub_uth_chat_history_input() from public, anon, authenticated;

create trigger uth_chat_turn_scrub_sensitive
before insert or update of payload on public.uth_chat_turns
for each row execute function public.scrub_uth_chat_history_input();

create or replace view public.uth_chat_history with (security_invoker = true) as
select distinct on (user_id, conversation_id)
  user_id,
  conversation_id,
  case when public.uth_chat_input_is_sensitive(payload ->> 'text')
    then 'Nội dung nhạy cảm đã được ẩn.'
    else coalesce(nullif(left(payload ->> 'text', 160), ''), 'Cuộc trò chuyện có ảnh')
  end as title,
  max(sent_at) over (partition by user_id, conversation_id) as last_sent_at
from public.uth_chat_turns
where deleted_at is null
order by user_id, conversation_id, sent_at, id;
