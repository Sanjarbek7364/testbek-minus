begin;
create schema if not exists testbek_social;
revoke all on schema testbek_social from public, anon, authenticated;
grant usage on schema testbek_social to authenticated;
create table if not exists testbek_social.catalog (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 source_id text not null check(char_length(source_id) between 1 and 120),
 title text not null check(char_length(title) between 1 and 160),
 category text not null check(char_length(category) between 1 and 60),
 author text not null,
 payload jsonb not null,
 updated_at timestamptz not null default now(),
 unique(owner_id,source_id)
);
create index if not exists tb_catalog_updated on testbek_social.catalog(updated_at desc,id);
create table if not exists testbek_social.rooms (
 code text primary key,
 host_id uuid not null references auth.users(id) on delete cascade,
 title text not null,
 payload jsonb not null,
 minutes int not null check(minutes between 1 and 180),
 created_at timestamptz not null default now(),
 started_at timestamptz,
 deadline timestamptz
);
create index if not exists tb_room_host on testbek_social.rooms(host_id);
create table if not exists testbek_social.players (
 code text not null references testbek_social.rooms(code) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 display_name text not null,
 answers jsonb not null default '{}'::jsonb,
 joined_at timestamptz not null default now(),
 finished_at timestamptz,
 primary key(code,user_id)
);
create index if not exists tb_player_user on testbek_social.players(user_id);
alter table testbek_social.catalog enable row level security;
alter table testbek_social.rooms enable row level security;
alter table testbek_social.players enable row level security;
revoke all on all tables in schema testbek_social from public, anon, authenticated;

create or replace function testbek_social.clean_test(p jsonb)
returns jsonb language plpgsql immutable set search_path='' as $$
declare q jsonb; opt jsonb; qs jsonb:='[]'; opts jsonb; i int:=0; k int; title text;
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>1500000 then raise exception 'Test hajmi juda katta yoki format noto‘g‘ri'; end if;
 title:=btrim(p->>'title');
 if title is null or char_length(title) not between 1 and 160 or jsonb_typeof(p->'questions') is distinct from 'array' then raise exception 'Test nomi yoki savollar noto‘g‘ri'; end if;
 if jsonb_array_length(p->'questions') not between 1 and 1000 then raise exception 'Bitta test 1–1000 savoldan iborat bo‘lishi kerak'; end if;
 for q in select value from jsonb_array_elements(p->'questions') loop
  if jsonb_typeof(q->'text') is distinct from 'string' or char_length(btrim(q->>'text')) not between 1 and 5000 or jsonb_typeof(q->'options') is distinct from 'array' then raise exception 'Savol formati noto‘g‘ri'; end if;
  if jsonb_array_length(q->'options') not between 2 and 8 or coalesce(q->>'correct','') !~ '^[0-7]$' then raise exception 'Variant yoki javob kaliti noto‘g‘ri'; end if;
  k:=(q->>'correct')::int;
  if k>=jsonb_array_length(q->'options') then raise exception 'Javob kaliti noto‘g‘ri'; end if;
  opts:='[]';
  for opt in select value from jsonb_array_elements(q->'options') loop
   if jsonb_typeof(opt) is distinct from 'string' or char_length(btrim(opt#>>'{}')) not between 1 and 3000 then raise exception 'Variant matni noto‘g‘ri'; end if;
   opts:=opts||jsonb_build_array(opt);
  end loop;
  qs:=qs||jsonb_build_array(jsonb_build_object('id',i::text,'text',q->>'text','options',opts,'correct',k));
  i:=i+1;
 end loop;
 return jsonb_build_object('title',title,'questions',qs,'minutes',case when coalesce(p->>'minutes','') ~ '^[0-9]{1,4}$' then least(1440,(p->>'minutes')::int) else 0 end,'shuffleOptions',true,'shuffleQuestions',false);
end $$;
revoke all on function testbek_social.clean_test(jsonb) from public,anon,authenticated;

create or replace function testbek_social.run_action(action text, params jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); nm text; t jsonb; c text; r testbek_social.rooms%rowtype; pl testbek_social.players%rowtype;
 ct int; total int; j int; idx int; opt int; deadline_passed bool; phase text; result jsonb; items jsonb; cat_name text; src text; room_minutes int; cat_id uuid;
begin
 if u is null then raise exception 'Akkauntga kiring' using errcode='42501'; end if;
 select display_name into nm from public.testbek_profiles where id=u;
 nm:=coalesce(nm,'Foydalanuvchi');
 if action='publish' then
  t:=testbek_social.clean_test(params->'test'); src:=params->>'source_id'; cat_name:=btrim(coalesce(params->>'category','Umumiy'));
  if src is null or char_length(src) not between 1 and 120 or char_length(cat_name) not between 1 and 60 then raise exception 'Test identifikatori yoki kategoriya noto‘g‘ri'; end if;
  insert into testbek_social.catalog(owner_id,source_id,title,category,author,payload) values(u,src,t->>'title',cat_name,nm,t)
  on conflict(owner_id,source_id) do update set title=excluded.title,category=excluded.category,author=excluded.author,payload=excluded.payload,updated_at=now()
  returning id into cat_id;
  return jsonb_build_object('id',cat_id);
 elsif action='unpublish' then
  delete from testbek_social.catalog where id=(params->>'id')::uuid and owner_id=u;
  return jsonb_build_object('ok',found);
 elsif action='catalog' then
  return coalesce((select jsonb_agg(to_jsonb(a) order by a.updated_at desc,a.id) from (select id,title,author,category,jsonb_array_length(payload->'questions') as question_count,updated_at,owner_id=u as mine
    from testbek_social.catalog where (coalesce(params->>'mine','false')<>'true' or owner_id=u) and (title ilike '%'||left(coalesce(params->>'search',''),100)||'%' or category ilike '%'||left(coalesce(params->>'search',''),100)||'%')
    order by updated_at desc,id limit 30 offset greatest(0,least(1000000,coalesce((params->>'offset')::int,0)))) a),'[]'::jsonb);
 elsif action='practice' then
  select payload into t from testbek_social.catalog where id=(params->>'id')::uuid;
  if t is null then raise exception 'Test topilmadi'; end if;
  return t;
 elsif action='create_room' then
  if params ? 'id' then select payload into t from testbek_social.catalog where id=(params->>'id')::uuid; else t:=testbek_social.clean_test(params->'test'); end if;
  if t is null then raise exception 'Test topilmadi'; end if;
  room_minutes:=coalesce((params->>'minutes')::int,15);
  if room_minutes not between 1 and 180 then raise exception 'Vaqt 1–180 daqiqa bo‘lishi kerak'; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,0));
  if (select count(*) from testbek_social.rooms where host_id=u and created_at>now()-interval '1 day' and (deadline is null or deadline>now()))>=10 then raise exception 'Bir kunda bir vaqtda 10 ta faol xona mumkin'; end if;
  loop
   c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
   insert into testbek_social.rooms(code,host_id,title,payload,minutes) values(c,u,t->>'title',t,room_minutes) on conflict do nothing;
   exit when found;
  end loop;
  insert into testbek_social.players(code,user_id,display_name) values(c,u,nm);
  return jsonb_build_object('code',c);
 end if;

 c:=upper(btrim(coalesce(params->>'code','')));
 if c !~ '^[0-9A-F]{10}$' then raise exception 'Xona kodi noto‘g‘ri'; end if;
 select * into r from testbek_social.rooms where code=c for update;
 if not found or r.created_at<now()-interval '1 day' then raise exception 'Xona topilmadi yoki muddati tugagan'; end if;
 select * into pl from testbek_social.players where code=c and user_id=u;
 if action='join' then
  if pl.user_id is null then
   if r.started_at is not null then raise exception 'Test allaqachon boshlangan'; end if;
   if (select count(*) from testbek_social.players where code=c)>=50 then raise exception 'Xona to‘lgan (50 kishi)'; end if;
   insert into testbek_social.players(code,user_id,display_name) values(c,u,nm);
  end if;
  return jsonb_build_object('code',c);
 end if;
 if pl.user_id is null then raise exception 'Avval xonaga qo‘shiling' using errcode='42501'; end if;
 if action='start_room' then
  if r.host_id<>u then raise exception 'Faqat xona egasi boshlashi mumkin' using errcode='42501'; end if;
  if r.started_at is null then
   update testbek_social.rooms set started_at=clock_timestamp(),deadline=clock_timestamp()+make_interval(mins=>r.minutes) where code=c;
  end if;
  return jsonb_build_object('ok',true);
 elsif action='answer' then
  if r.started_at is null or clock_timestamp()>=r.deadline or pl.finished_at is not null then raise exception 'Javob berish vaqti tugagan yoki boshlanmagan'; end if;
  idx:=(params->>'index')::int; opt:=(params->>'option')::int;
  if idx is null or opt is null or idx<0 or idx>=jsonb_array_length(r.payload->'questions') or opt<0 or opt>=jsonb_array_length(r.payload->'questions'->idx->'options') then raise exception 'Variant noto‘g‘ri'; end if;
  update testbek_social.players set answers=jsonb_set(answers,array[idx::text],to_jsonb(opt),true) where code=c and user_id=u;
  return jsonb_build_object('ok',true);
 elsif action='finish' then
  if r.started_at is null then raise exception 'Test hali boshlanmagan'; end if;
  update testbek_social.players set finished_at=coalesce(finished_at,least(clock_timestamp(),r.deadline)) where code=c and user_id=u;
  return jsonb_build_object('ok',true);
 elsif action<>'room' then
  raise exception 'Noma’lum amal';
 end if;
 deadline_passed:=r.deadline is not null and clock_timestamp()>=r.deadline;
 phase:=case when r.started_at is null then 'waiting' when deadline_passed then 'ended' else 'running' end;
 total:=jsonb_array_length(r.payload->'questions');
 select coalesce(jsonb_agg(jsonb_build_object('name',x.display_name,'me',x.user_id=u,'done',x.finished_at is not null or deadline_passed,'score',case when x.finished_at is not null or deadline_passed then x.score else null end,'seconds',case when x.finished_at is not null or deadline_passed then extract(epoch from (coalesce(x.finished_at,r.deadline)-r.started_at))::int else null end) order by case when x.finished_at is not null or deadline_passed then x.score else -1 end desc,coalesce(x.finished_at,r.deadline),x.joined_at),'[]') into items
 from (select p.*, (select count(*) from jsonb_array_elements(r.payload->'questions') with ordinality z(q,n) where p.answers->>((n-1)::text)=q->>'correct') as score from testbek_social.players p where p.code=c) x;
 return jsonb_build_object('code',c,'host',r.host_id=u,'title',r.title,'phase',phase,'deadline',r.deadline,'server_time',clock_timestamp(),'minutes',r.minutes,'total',total,'players',items,'my_answers',pl.answers,'my_done',pl.finished_at is not null or deadline_passed,
 'questions',case when phase='running' and pl.finished_at is null then (select jsonb_agg(q-'correct' order by n) from jsonb_array_elements(r.payload->'questions') with ordinality z(q,n)) else '[]'::jsonb end);
end $$;
revoke all on function testbek_social.run_action(text,jsonb) from public,anon,authenticated;
grant execute on function testbek_social.run_action(text,jsonb) to authenticated;
create or replace function public.testbek_social_action(action text, params jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path='' as $$ select testbek_social.run_action(action,params) $$;
revoke all on function public.testbek_social_action(text,jsonb) from public,anon,authenticated;
grant execute on function public.testbek_social_action(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
