create or replace function private.parse_uth_program_catalog(html text)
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
        select btrim(regexp_replace(regexp_replace(
          replace(replace(replace(btrim(item[1]), '&amp;', '&'), '&#8211;', '–'), chr(160), ' '),
          '[[:space:]]+', ' ', 'g'), '^Chuyên ngành[[:space:]]+', '', 'i'))
        from regexp_matches(content, '(?is)(?:<a[^>]+href="https://daotao[.]ut[.]edu[.]vn(?:/[^"]*)?"[^>]*>[[:space:]]*(?:<span[^>]*>)?[[:space:]]*|<li[^>]*>[[:space:]]*(?=Chuyên ngành))([^<]+)', 'g') as matches(item)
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
    when (select sum(cardinality(specializations)) from majors where not english) < 62 then null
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
