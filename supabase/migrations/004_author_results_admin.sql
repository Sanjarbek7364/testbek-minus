begin;
alter table testbek_social.rooms add column if not exists catalog_id uuid, add column if not exists test_owner_id uuid references auth.users(id) on delete cascade, add column if not exists test_source_id text;
update testbek_social.rooms set test_owner_id=host_id where test_owner_id is null;
create index if not exists tb_room_test_owner on testbek_social.rooms(test_owner_id,test_source_id);
create table if not exists testbek_social.attempts(
 id uuid primary key default gen_random_uuid(),
 catalog_id uuid not null,
 owner_id uuid not null references auth.users(id) on delete cascade,
 source_id text not null,
 player_id uuid not null references auth.users(id) on delete cascade,
 player_name text not null,
 title text not null,
 payload jsonb not null,
 answers jsonb not null default '{}'::jsonb,
 started_at timestamptz not null default clock_timestamp(),
 deadline timestamptz,
 finished_at timestamptz,
 score int,
 total int not null check(total between 1 and 1000)
);
alter table testbek_social.attempts enable row level security;
revoke all on testbek_social.attempts from public,anon,authenticated;
create index if not exists tb_attempt_owner_source on testbek_social.attempts(owner_id,source_id,started_at desc);
create index if not exists tb_attempt_player on testbek_social.attempts(player_id,started_at desc);
create or replace function testbek_social.run_action(action text, params jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); nm text; t jsonb; c text; r testbek_social.rooms%rowtype; pl testbek_social.players%rowtype;
 ct int; total int; j int; idx int; opt int; deadline_passed bool; phase text; result jsonb; items jsonb; cat_name text; src text; room_minutes int; cat_id uuid; author_id uuid; room_source text;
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
  if params ? 'id' then select payload,id,owner_id,catalog.source_id into t,cat_id,author_id,room_source from testbek_social.catalog where id=(params->>'id')::uuid; else t:=testbek_social.clean_test(params->'test'); author_id:=u; room_source:=left(coalesce(params->'test'->>'id',''),120); end if;
  if t is null then raise exception 'Test topilmadi'; end if;
  room_minutes:=coalesce((params->>'minutes')::int,15);
  if room_minutes not between 1 and 180 then raise exception 'Vaqt 1–180 daqiqa bo‘lishi kerak'; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,0));
  if (select count(*) from testbek_social.rooms where host_id=u and created_at>now()-interval '1 day' and (deadline is null or deadline>now()))>=10 then raise exception 'Bir kunda bir vaqtda 10 ta faol xona mumkin'; end if;
  loop
   c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
   insert into testbek_social.rooms(code,host_id,title,payload,minutes,catalog_id,test_owner_id,test_source_id) values(c,u,t->>'title',t,room_minutes,cat_id,author_id,room_source) on conflict do nothing;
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
create or replace function testbek_social.analytics_action(action text,params jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); nm text; is_admin boolean; a testbek_social.attempts%rowtype; t testbek_social.catalog%rowtype; q jsonb; v jsonb; opts jsonb; shuffled jsonb:='[]'; question_index int:=0; correct_index int; total_count int; answer_index int; idx int; result_score int; x jsonb; search_text text; own_source text; lookup_id uuid; page_offset int; output jsonb; kind text;
begin
 if u is null then raise exception 'Akkauntga kiring' using errcode='42501'; end if;
 select display_name,role='admin' into nm,is_admin from public.testbek_profiles where id=u;
 nm:=coalesce(nm,'Foydalanuvchi'); is_admin:=coalesce(is_admin,false);
 if action='start_attempt' then
  select * into t from testbek_social.catalog where id=(params->>'id')::uuid;
  if not found then raise exception 'Test topilmadi yoki e’londan olingan'; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,1));
  if (select count(*) from testbek_social.attempts where player_id=u and started_at>now()-interval '5 minutes')>=20 then raise exception 'Ko‘p urinish. Biroz kuting.'; end if;
  for q in select value from jsonb_array_elements(t.payload->'questions') loop
   select jsonb_agg(z.opt order by z.ord),max(z.ord-1) filter(where z.original=(q->>'correct')::int)
    into opts,correct_index
    from (select e.opt,e.n-1 as original,row_number() over(order by random()) as ord from jsonb_array_elements(q->'options') with ordinality e(opt,n)) z;
   shuffled:=shuffled||jsonb_build_array(jsonb_build_object('id',question_index::text,'text',q->>'text','options',opts,'correct',correct_index));
   question_index:=question_index+1;
  end loop;
  insert into testbek_social.attempts(catalog_id,owner_id,source_id,player_id,player_name,title,payload,deadline,total)
  values(t.id,t.owner_id,t.source_id,u,nm,t.title,jsonb_build_object('questions',shuffled),case when (t.payload->>'minutes')::int>0 then clock_timestamp()+make_interval(mins=>(t.payload->>'minutes')::int) end,question_index)
  returning * into a;
  return jsonb_build_object('id',a.id,'title',a.title,'questions',(select jsonb_agg(qi-'correct' order by n) from jsonb_array_elements(shuffled) with ordinality z(qi,n)),'deadline',a.deadline,'started_at',a.started_at,'name',nm,'minutes',(t.payload->>'minutes')::int);
 elsif action in ('answer_attempt','finish_attempt') then
  select * into a from testbek_social.attempts where id=(params->>'id')::uuid and player_id=u for update;
  if not found then raise exception 'Urinish topilmadi' using errcode='42501'; end if;
  if action='answer_attempt' then
   if a.finished_at is not null or (a.deadline is not null and clock_timestamp()>=a.deadline) then raise exception 'Javob berish vaqti tugagan'; end if;
   idx:=(params->>'index')::int;answer_index:=(params->>'option')::int;
   if idx is null or answer_index is null or idx<0 or idx>=a.total or answer_index<0 or answer_index>=jsonb_array_length(a.payload->'questions'->idx->'options') then raise exception 'Variant noto‘g‘ri'; end if;
   update testbek_social.attempts set answers=jsonb_set(answers,array[idx::text],to_jsonb(answer_index),true) where id=a.id;
   return jsonb_build_object('ok',true);
  end if;
  if a.finished_at is null then
   select count(*) into result_score from jsonb_array_elements(a.payload->'questions') with ordinality z(qi,n) where a.answers->>((n-1)::text)=qi->>'correct';
   update testbek_social.attempts set score=result_score,finished_at=case when a.deadline is null then clock_timestamp() else least(clock_timestamp(),a.deadline) end where id=a.id returning * into a;
  end if;
  return jsonb_build_object('id',a.id,'title',a.title,'name',a.player_name,'questions',a.payload->'questions','answers',a.answers,'correct',a.score,'total',a.total,'finished_at',a.finished_at,'duration',greatest(0,extract(epoch from (a.finished_at-a.started_at))::int));
 elsif action='author_results' then
  page_offset:=greatest(0,least(1000000,coalesce((params->>'offset')::int,0)));
  own_source:=left(coalesce(params->>'source_id',''),120);
  if params ? 'id' then
   select source_id into own_source from testbek_social.catalog where id=(params->>'id')::uuid and owner_id=u;
   if not found then raise exception 'Faqat o‘z testingiz natijalari' using errcode='42501'; end if;
  end if;
  if own_source is null or own_source='' then raise exception 'Test tanlang'; end if;
  return coalesce((select jsonb_agg(to_jsonb(z) order by z.started_at desc) from (
   select * from (
    select a1.player_name as name,a1.title,'individual'::text as mode,a1.started_at,a1.finished_at,
      case when a1.finished_at is not null then a1.score when a1.deadline is not null and a1.deadline<=now() then (select count(*)::int from jsonb_array_elements(a1.payload->'questions') with ordinality k(qi,n) where a1.answers->>((n-1)::text)=qi->>'correct') else null end as score,
      a1.total,case when a1.finished_at is not null or (a1.deadline is not null and a1.deadline<=now()) then 'done' else 'running' end as state
    from testbek_social.attempts a1 where a1.owner_id=u and a1.source_id=own_source
    union all
    select pl.display_name,r.title,'team',r.started_at,coalesce(pl.finished_at,case when r.deadline<=now() then r.deadline end),
      case when pl.finished_at is not null or r.deadline<=now() then (select count(*)::int from jsonb_array_elements(r.payload->'questions') with ordinality k(qi,n) where pl.answers->>((n-1)::text)=qi->>'correct') end,
      jsonb_array_length(r.payload->'questions'),case when pl.finished_at is not null or r.deadline<=now() then 'done' else 'running' end
    from testbek_social.rooms r join testbek_social.players pl on pl.code=r.code where r.test_owner_id=u and r.test_source_id=own_source and r.started_at is not null
   ) f order by started_at desc limit 50 offset page_offset) z),'[]'::jsonb);
 elsif action in ('admin_users','admin_tests','admin_test_detail') then
  if not is_admin then raise exception 'Faqat administrator' using errcode='42501'; end if;
  page_offset:=greatest(0,least(1000000,coalesce((params->>'offset')::int,0)));search_text:=left(coalesce(params->>'search',''),100);
  if action='admin_users' then
   return coalesce((select jsonb_agg(to_jsonb(z) order by z.created_at desc,z.id) from (select au.id,coalesce(pr.display_name,'Profil yaratilmagan') as name,au.email,coalesce(pr.role,'student') as role,au.created_at,au.last_sign_in_at
    from auth.users au left join public.testbek_profiles pr on pr.id=au.id where coalesce(pr.display_name,'') ilike '%'||search_text||'%' or coalesce(au.email,'') ilike '%'||search_text||'%' order by au.created_at desc,au.id limit 50 offset page_offset) z),'[]'::jsonb);
  elsif action='admin_tests' then
   return coalesce((select jsonb_agg(to_jsonb(z) order by z.updated_at desc,z.owner_id,z.source_id,z.kind) from (
    select * from (
     select c.owner_id,c.source_id,c.id::text as id,c.title,c.author as owner_name,'public'::text as kind,jsonb_array_length(c.payload->'questions') as question_count,c.updated_at
     from testbek_social.catalog c
     union all
     select w.owner_id,te->>'id',te->>'id',coalesce(te->>'title','Nomsiz test'),coalesce(p.display_name,'Foydalanuvchi'),'private',case when jsonb_typeof(te->'questions')='array' then jsonb_array_length(te->'questions') else 0 end,w.updated_at
     from public.testbek_workspaces w join public.testbek_profiles p on p.id=w.owner_id cross join lateral jsonb_array_elements(w.data->'tests') te
     where jsonb_typeof(te)='object' and te->>'id' is not null and not exists(select 1 from testbek_social.catalog c where c.owner_id=w.owner_id and c.source_id=te->>'id')
    ) v where title ilike '%'||search_text||'%' or owner_name ilike '%'||search_text||'%' order by v.updated_at desc,v.owner_id,v.source_id,v.kind limit 50 offset page_offset) z),'[]'::jsonb);
  else
   kind:=params->>'kind';
   if kind='public' then select payload into output from testbek_social.catalog where id=(params->>'id')::uuid;
   elsif kind='private' then select te into output from public.testbek_workspaces w cross join lateral jsonb_array_elements(w.data->'tests') te where w.owner_id=(params->>'owner_id')::uuid and te->>'id'=params->>'id' limit 1;
   else raise exception 'Test turi noto‘g‘ri'; end if;
   if output is null then raise exception 'Test topilmadi'; end if;
   return jsonb_build_object('title',left(coalesce(output->>'title','Test'),160),'questions',case when jsonb_typeof(output->'questions')='array' then (select coalesce(jsonb_agg(jsonb_build_object('text',left(qi->>'text',5000),'options',case when jsonb_typeof(qi->'options')='array' then qi->'options' else '[]'::jsonb end,'correct',qi->'correct')),'[]'::jsonb) from (select value as qi from jsonb_array_elements(output->'questions') limit 1000) j) else '[]'::jsonb end);
  end if;
 end if;
 raise exception 'Noma’lum amal';
end $$;
revoke all on function testbek_social.analytics_action(text,jsonb) from public,anon,authenticated;
grant execute on function testbek_social.analytics_action(text,jsonb) to authenticated;
create or replace function public.testbek_analytics_action(action text,params jsonb default '{}'::jsonb) returns jsonb language sql security invoker set search_path='' as $$ select testbek_social.analytics_action(action,params) $$;
revoke all on function public.testbek_analytics_action(text,jsonb) from public,anon,authenticated;
grant execute on function public.testbek_analytics_action(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
