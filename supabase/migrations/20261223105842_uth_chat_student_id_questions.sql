-- Exclude question endings such as "MSSV là gì?" only for student identifiers.
create or replace function public.uth_chat_input_is_sensitive(input text)
returns boolean
language sql
immutable
strict
set search_path = ''
as $sql$
  select translate(normalize(input, NFKC), U&'\200B\200C\200D\FEFF', '') ~* $rx$[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+|\d(?:[ .-]?\d){5,}|\m(AIza[\w-]{20,}|sb_(secret|publishable)_[\w-]{12,}|sk-[\w-]{12,}|gh[pousr]_[\w-]{12,}|eyJ[\w-]+\.[\w-]+\.[\w-]+)\M|-----BEGIN [A-Z ]*PRIVATE KEY-----|(m[ậa]t kh[ẩa]u|pass(word|phrase)?|api[ _-]?key|secret( key)?|(access |refresh )?token|otp|m[ãa] x[áa]c th[ựu]c|cccd|(?:mssv|msv|m[ãa] (?:s[ốo] )?(?:sinh vi[êe]n|sv))(?!\s+l[àa]\s+(?:j|g[ìi])(?:\s+(?:v|v[ậa]y))?[?!. ]*$))\s*((c[ủu]a (t[ôo]i|m[ìi]nh|em)\s*)?(l[àa]\s+|[:=]\s*)|(?=\S{8,}(\s|$))\s+)\S+$rx$;
$sql$;

do $$
begin
  if public.uth_chat_input_is_sensitive('bn đó mssv là j v')
     or public.uth_chat_input_is_sensitive('bn do mssv la j v')
     or public.uth_chat_input_is_sensitive('Mã số sinh viên là gì?')
     or not public.uth_chat_input_is_sensitive('MSSV là SV12345')
     or not public.uth_chat_input_is_sensitive('MSSV là 12345678')
     or not public.uth_chat_input_is_sensitive('test@example.org MSSV là gì?')
     or not public.uth_chat_input_is_sensitive('OTP: 123456') then
    raise exception 'Unexpected UTH chat privacy classification';
  end if;
end;
$$;
