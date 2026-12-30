create table private.uth_program_catalog_sync (
  year integer primary key,
  request_id bigint,
  checked_at timestamptz,
  synced_at timestamptz,
  last_status text,
  majors jsonb
);

alter table private.uth_program_catalog_sync enable row level security;

create function private.parse_uth_program_catalog(html text)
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
      (regexp_match(part, '(?is)khóa[[:space:]]+2026[[:space:]]*</div>(.*?)(?:khóa[[:space:]]+20[0-9]{2}[[:space:]]*</div>|$)'))[1] as content
    from blocks
  ), majors as (
    select english, position, name,
      array(
        select regexp_replace(regexp_replace(
          replace(replace(replace(btrim(item[1]), '&amp;', '&'), '&#8211;', '–'), chr(160), ' '),
          '[[:space:]]+', ' ', 'g'), '^Chuyên ngành[[:space:]]+', '', 'i')
        from regexp_matches(content, '(?is)<a[^>]+href="https://daotao[.]ut[.]edu[.]vn/[^"]+"[^>]*>[[:space:]]*(?:<span[^>]*>)?[[:space:]]*([^<]+)', 'g') as matches(item)
        where btrim(item[1]) <> ''
      ) as specializations
    from parsed
  ), combined as (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'name', main.name, 'specializations', main.specializations,
      'englishSpecialization', english.specializations[1])) order by main.position) as data
    from majors main
    left join majors english on english.english and lower(main.name) = lower(english.name)
    where not main.english
  )
  select case
    when (select count(*) from majors where not english) < 27 then null
    when (select count(*) from majors where english) < 4 then null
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

create function private.fetch_uth_program_catalog()
returns void language sql security definer set search_path = ''
as $$
  insert into private.uth_program_catalog_sync (year, request_id, checked_at, last_status)
  values (2026, net.http_get(
    url := 'https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/',
    timeout_milliseconds := 12000
  ), clock_timestamp(), 'pending')
  on conflict (year) do update set request_id = excluded.request_id,
    checked_at = excluded.checked_at, last_status = excluded.last_status;
$$;

create function private.finish_uth_program_catalog()
returns void language plpgsql security definer set search_path = ''
as $$
declare
  attempt private.uth_program_catalog_sync%rowtype;
  response net._http_response%rowtype;
  next_majors jsonb;
begin
  select * into attempt from private.uth_program_catalog_sync
    where year = 2026 and last_status = 'pending' for update;
  if not found then return; end if;
  select * into response from net._http_response where id = attempt.request_id;
  if response.status_code = 200 and octet_length(response.content) between 20000 and 500000 then
    next_majors := private.parse_uth_program_catalog(response.content);
  end if;
  update private.uth_program_catalog_sync
  set last_status = case when next_majors is not null then 'synced'
    when response.status_code is not null and response.status_code <> 200
      then 'http_' || response.status_code::text
    else 'invalid_source' end,
    majors = coalesce(next_majors, majors),
    synced_at = case when next_majors is not null then clock_timestamp() else synced_at end
  where year = 2026;
end;
$$;

create function public.read_uth_program_catalog()
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('year', year, 'syncedAt', synced_at, 'majors', majors)
  from private.uth_program_catalog_sync where year = 2026 and majors is not null;
$$;

revoke all on function private.parse_uth_program_catalog(text),
  private.fetch_uth_program_catalog(), private.finish_uth_program_catalog(),
  public.read_uth_program_catalog() from public, anon, authenticated;
grant execute on function public.read_uth_program_catalog() to service_role;

select cron.schedule('uth-program-catalog-fetch', '0 19 * * *', 'select private.fetch_uth_program_catalog()');
select cron.schedule('uth-program-catalog-finish', '2 19 * * *', 'select private.finish_uth_program_catalog()');
