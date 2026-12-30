create or replace function private.parse_uth_program_catalog(html text, cohort integer)
returns jsonb
language sql immutable
set search_path = ''
as $$
  with sections as (
    select false as english, split_part(split_part(html, 'CHƯƠNG TRÌNH TIẾN TIẾN', 2), 'id="secondary"', 1) as body
    union all
    select true, split_part(split_part(html, 'CHƯƠNG TRÌNH HOÀN TOÀN TIẾNG ANH', 2), 'CHƯƠNG TRÌNH TIẾN TIẾN', 1)
  ), blocks as (
    select english, part, position
    from sections
    cross join lateral regexp_split_to_table(body, '<div id="accordion-[0-9]+" class="accordion-item">')
      with ordinality as parts(part, position)
    where position > 1
  ), parsed as (
    select english, position,
      btrim((regexp_match(part, '<span>[[:space:]]*[0-9]+[[:space:]]+([^<]+)</span>'))[1]) as name,
      (regexp_match(
        part,
        '(?is)khóa[[:space:]]+' || cohort::text ||
          '[[:space:]]*</div>((?:(?!khóa[[:space:]]+20[0-9]{2}[[:space:]]*</div>).)*)'
      ))[1] as content
    from blocks
  ), majors as (
    select english, position, name,
      array(
        select btrim(regexp_replace(regexp_replace(
          replace(replace(replace(btrim(item[1]), '&amp;', '&'), '&#8211;', '–'), chr(160), ' '),
          '[[:space:]]+', ' ', 'g'), '^Chuyên ngành[[:space:]]+', '', 'i'))
        from regexp_matches(content, '(?is)(?:<a[^>]+href="https://daotao[.]ut[.]edu[.]vn(?:/[^"]*)?"[^>]*>[[:space:]]*(?:<span[^>]*>)?[[:space:]]*|<li[^>]*>[[:space:]]*(?=Chuyên ngành))([^<]+)', 'g') as matches(item)
        where btrim(item[1]) <> ''
      ) as specializations
    from parsed
    where content is not null
  ), combined as (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'name', main.name, 'specializations', main.specializations,
      'englishSpecialization', english.specializations[1])) order by main.position) as data
    from majors main
    left join majors english on english.english and lower(main.name) = lower(english.name)
    where not main.english
  )
  select case
    when (select count(*) from majors where not english) < (case when cohort = 2026 then 27 else 20 end) then null
    when cohort = 2026 and (select count(*) from majors where english) < 4 then null
    when (select sum(cardinality(specializations)) from majors where not english) < (case when cohort = 2026 then 62 else 40 end) then null
    when exists (select 1 from majors where name is null or cardinality(specializations) = 0) then null
    when exists (select 1 from majors group by english, lower(name) having count(*) > 1) then null
    when exists (
      select 1 from majors e where e.english and not exists (
        select 1 from majors m where not m.english and lower(m.name) = lower(e.name)
      )
    ) then null
    else data
  end
  from combined;
$$;

create or replace function private.parse_uth_program_catalog(html text)
returns jsonb language sql immutable set search_path = ''
as $$
  select private.parse_uth_program_catalog(html, 2026);
$$;

-- The existing 2026 row also tracks the single download scheduled by pg_cron.
create or replace function private.finish_uth_program_catalog()
returns void language plpgsql security definer set search_path = ''
as $$
declare
  attempt private.uth_program_catalog_sync%rowtype;
  response net._http_response%rowtype;
  baseline jsonb;
begin
  select * into attempt from private.uth_program_catalog_sync
    where year = 2026 and last_status = 'pending' for update;
  if not found then return; end if;

  select * into response from net._http_response where id = attempt.request_id;
  if response.status_code = 200 and octet_length(response.content) between 20000 and 500000 then
    baseline := private.parse_uth_program_catalog(response.content);

    -- The same published page carries several cohorts. Only replace a saved
    -- cohort when its program blocks passed the parser's completeness checks.
    with years as (
      select distinct marker[1]::integer as year
      from regexp_matches(response.content, '(?is)khóa[[:space:]]+(20[0-9]{2})[[:space:]]*</div>', 'g')
        as markers(marker)
      where marker[1]::integer > 2026
    ), parsed as materialized (
      select year, private.parse_uth_program_catalog(response.content, year) as majors
      from years
    )
    insert into private.uth_program_catalog_sync (year, request_id, checked_at, synced_at, last_status, majors)
    select year, attempt.request_id, attempt.checked_at, clock_timestamp(), 'synced', parsed.majors
    from parsed
    where parsed.majors is not null
    on conflict (year) do update set request_id = excluded.request_id,
      checked_at = excluded.checked_at, synced_at = excluded.synced_at,
      last_status = excluded.last_status, majors = excluded.majors;
  end if;

  update private.uth_program_catalog_sync
  set last_status = case when baseline is not null then 'synced'
    when response.status_code is not null and response.status_code <> 200
      then 'http_' || response.status_code::text
    else 'invalid_source' end,
    majors = coalesce(baseline, majors),
    synced_at = case when baseline is not null then clock_timestamp() else synced_at end
  where year = 2026;
end;
$$;

-- Keep the no-argument RPC stable for older Edge Function deployments.
create function public.read_uth_program_catalog(cohort_year integer)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('year', year, 'syncedAt', synced_at, 'majors', majors)
  from private.uth_program_catalog_sync
  where majors is not null and (cohort_year is null or year = cohort_year)
  order by year desc
  limit 1;
$$;

revoke all on function private.parse_uth_program_catalog(text, integer),
  public.read_uth_program_catalog(integer) from public, anon, authenticated;
grant execute on function public.read_uth_program_catalog(integer) to service_role;

notify pgrst, 'reload schema';
