-- Return the same 404 for absent, expired, cancelled and full groups.
-- Preserve both RPC bodies, grants and security settings except this error.
do $migration$
declare
  target regprocedure;
  definition text;
  old_error constant text := $err$raise exception 'group_unavailable' using errcode = 'P0002'$err$;
  new_error constant text := $err$raise exception 'group_unavailable' using errcode = 'PT404'$err$;
begin
  foreach target in array array[
    'private.preview_student_group_booking(text)'::regprocedure,
    'public.join_student_group_booking(text)'::regprocedure
  ] loop
    definition := pg_get_functiondef(target);
    if strpos(definition, old_error) = 0 then
      raise exception 'Unexpected invite error handler in %', target;
    end if;
    execute replace(definition, old_error, new_error);
  end loop;
end;
$migration$;
