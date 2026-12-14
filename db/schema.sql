-- БИХОН Журнал: ҳамоҳангсозии маълумот байни телефон ва компютер (Neon Postgres).
-- Дар ҳамон базаи «Бихон ҳисобот», вале дар схемаи алоҳидаи «jurnal». Ба ҷадвалҳои ҳисобот даст намерасонад.
-- Рамзи марказ дар ин файл нест: онро як бор алоҳида мегузоранд (ниг. охири файл).

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema if not exists jurnal;
revoke all on schema jurnal from public;

create sequence if not exists jurnal.seq;
create table if not exists jurnal.kv(
  k   text primary key,               -- калид (масалан: mk:гурӯҳ:хонанда:дарс)
  v   jsonb,                          -- қимат
  d   boolean not null default false, -- нест карда шуд
  ts  bigint  not null default 0,     -- вақти тағйир дар дастгоҳ (мс)
  seq bigint  not null,               -- тартиби тағйирот дар сервер
  at  timestamptz not null default now());
create index if not exists kv_seq on jurnal.kv(seq);
create table if not exists jurnal.settings(k text primary key, v text);   -- sync_key: ҳеши рамзи марказ
create table if not exists jurnal.fails(at timestamptz not null default now());

create or replace function jurnal._check(p_key text) returns void
language plpgsql security definer set search_path = jurnal, extensions, public as $$
declare h text; n int;
begin
  select count(*) into n from jurnal.fails where at > now() - interval '10 minutes';
  if n >= 40 then raise exception 'Рамзи марказ: кӯшишҳои зиёд. Баъд аз 10 дақиқа боз кӯшиш кунед'; end if;
  select v into h from jurnal.settings where k = 'sync_key';
  if h is null then raise exception 'Рамзи марказ дар сервер гузошта нашудааст'; end if;
  if p_key is null or h <> crypt(p_key, h) then
    insert into jurnal.fails default values;
    delete from jurnal.fails where at < now() - interval '1 day';
    raise exception 'Рамзи марказ нодуруст аст';
  end if;
end $$;

-- Як дархост: тағйироти дастгоҳро қабул мекунад ва тағйироти навро бармегардонад.
-- Агар як калидро ду дастгоҳ иваз кунанд, тағйироти навтарин (аз рӯи ts) мемонад.
create or replace function public.jr_sync(p_key text, p_since bigint, p_changes jsonb)
returns jsonb language plpgsql security definer set search_path = jurnal, extensions, public as $$
declare c jsonb; lim int := 2000; r jsonb; mx bigint; cnt int;
begin
  perform jurnal._check(p_key);
  for c in select * from jsonb_array_elements(coalesce(p_changes, '[]'::jsonb)) loop
    insert into jurnal.kv(k, v, d, ts, seq)
    values (c->>'k',
            case when coalesce((c->>'d')::boolean, false) then null else c->'v' end,
            coalesce((c->>'d')::boolean, false),
            coalesce((c->>'ts')::bigint, 0),
            nextval('jurnal.seq'))
    on conflict (k) do update
      set v = excluded.v, d = excluded.d, ts = excluded.ts, seq = excluded.seq, at = now()
      where jurnal.kv.ts <= excluded.ts;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('k', t.k, 'v', t.v, 'd', t.d, 'ts', t.ts, 'seq', t.seq) order by t.seq), '[]'::jsonb),
         max(t.seq), count(*)
    into r, mx, cnt
    from (select * from jurnal.kv where seq > coalesce(p_since, 0) order by seq limit lim) t;
  return jsonb_build_object('rows', r, 'seq', coalesce(mx, p_since, 0), 'more', cnt = lim);
end $$;

-- Иваз кардани рамзи марказ (аз «Панели роҳбар»).
create or replace function public.jr_setkey(p_key text, p_new text)
returns jsonb language plpgsql security definer set search_path = jurnal, extensions, public as $$
begin
  if p_new is null or length(p_new) < 6 then raise exception 'Рамзи нав ақаллан 6 аломат бошад'; end if;
  -- бори аввал (вақте рамз ҳоло нест) дастгоҳи аввалин рамзро мегузорад
  if not exists (select 1 from jurnal.settings where k = 'sync_key') then
    insert into jurnal.settings(k, v) values ('sync_key', crypt(p_new, gen_salt('bf')));
    return jsonb_build_object('ok', true, 'first', true);
  end if;
  perform jurnal._check(p_key);
  update jurnal.settings set v = crypt(p_new, gen_salt('bf')) where k = 'sync_key';
  return jsonb_build_object('ok', true);
end $$;

revoke all on all tables in schema jurnal from public;
revoke all on function jurnal._check(text) from public;
revoke all on function public.jr_sync(text, bigint, jsonb), public.jr_setkey(text, text) from public;
do $g$ begin if not exists (select 1 from pg_roles where rolname = 'anonymous') then create role anonymous nologin; end if; end $g$;
grant execute on function public.jr_sync(text, bigint, jsonb), public.jr_setkey(text, text) to anonymous;

-- Рамзи марказ: бори аввал дастгоҳи аввалин (роҳбар) онро дар барнома мегузорад; баъд танҳо бо рамзи кӯҳна иваз мешавад.
