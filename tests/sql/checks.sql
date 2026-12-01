-- Müəllim+ baza sınaqları. Hər yoxlama uğursuz olsa "FAIL: ..." ilə dayanır.
\set ON_ERROR_STOP 1
\set QUIET 1
create or replace function public.t_ok(c boolean, m text) returns void language plpgsql as
  $$ begin if c is not true then raise exception 'FAIL: %', m; end if; end $$;
grant execute on function public.t_ok(boolean, text) to anon, authenticated;
-- xəta gözlənilən əməliyyat
create or replace function public.t_err(q text, m text) returns void language plpgsql as
  $$ begin execute q; raise exception 'FAIL: xəta gözlənilirdi: %', m; exception when others then if sqlerrm like 'FAIL:%' then raise; end if; end $$;
grant execute on function public.t_err(text, text) to anon, authenticated;

-- ---------- məlumat ----------
insert into auth.users (id, email, created_at) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@x.az', now() - interval '3 day'),
  ('00000000-0000-4000-8000-0000000000a2', 'diger@x.az', now() - interval '2 day');
-- 008 mövcud hesabları təsdiqləyir; burada sonradan yaradılan hesablar üçün triggeri yoxlayırıq
insert into public.teacher_access (user_id, email, approved, is_admin) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@x.az', true, true),
  ('00000000-0000-4000-8000-0000000000a2', 'diger@x.az', true, false) on conflict (user_id) do update set approved = excluded.approved, is_admin = excluded.is_admin;
insert into public.classes (id, teacher_id, name) values
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-0000000000a1', '11A'),
  ('00000000-0000-4000-8000-0000000000c2', '00000000-0000-4000-8000-0000000000a2', '9B');
insert into public.students (id, class_id, full_name, access_code) values
  ('00000000-0000-4000-8000-0000000000b1', '00000000-0000-4000-8000-0000000000c1', 'Əli', 'AAAAAAAA'),
  ('00000000-0000-4000-8000-0000000000b2', '00000000-0000-4000-8000-0000000000c1', 'Nərgiz', 'BBBBBBBB'),
  ('00000000-0000-4000-8000-0000000000b3', '00000000-0000-4000-8000-0000000000c2', 'Başqa', 'CCCCCCCC');
insert into public.questions (id, teacher_id, body, options, answer, qtype) values
  ('00000000-0000-4000-8000-0000000000e1', '00000000-0000-4000-8000-0000000000a1', '1+1', '["1","2","3","4","5"]', '2', 'mcq'),
  ('00000000-0000-4000-8000-0000000000e2', '00000000-0000-4000-8000-0000000000a1', '2+2', '["2","3","4","5","6"]', '4', 'mcq');
insert into public.tests (id, teacher_id, class_id, title, question_ids, review_mode, time_limit_min, due_at, student_id, is_open) values
  ('00000000-0000-4000-8000-0000000000f1', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000c1', 'A', '{00000000-0000-4000-8000-0000000000e1,00000000-0000-4000-8000-0000000000e2}', 'after_submit', null, null, null, true),
  ('00000000-0000-4000-8000-0000000000f2', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000c1', 'B', '{00000000-0000-4000-8000-0000000000e1}', 'after_close', null, null, null, true),
  ('00000000-0000-4000-8000-0000000000f3', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000c1', 'Vaxtlı', '{00000000-0000-4000-8000-0000000000e1}', 'never', 1, null, null, true),
  ('00000000-0000-4000-8000-0000000000f4', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000c1', 'Gecikmiş', '{00000000-0000-4000-8000-0000000000e1}', 'never', null, now() - interval '1 hour', null, true),
  ('00000000-0000-4000-8000-0000000000f5', '00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000c1', 'Əli üçün', '{00000000-0000-4000-8000-0000000000e1}', 'after_submit', null, null, '00000000-0000-4000-8000-0000000000b1', true);

-- ---------- müəllimlər bir-birini görmür (RLS) ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from classes) = 1, 'müəllim yalnız öz sinfini görür');
select t_ok((select count(*) from questions) = 0, 'başqa müəllimin sualları görünmür');
select t_ok((select count(*) from students) = 1, 'başqa sinfin şagirdləri görünmür');
select t_ok((select count(*) from tests) = 0, 'başqa müəllimin testləri görünmür');
update tests set title = 'oğurlandı' where id = '00000000-0000-4000-8000-0000000000f1';
select t_err($q$ insert into tests (teacher_id, class_id, title) values ('00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000c1', 'x') $q$, 'başqasının sinfinə test');
select t_err($q$ update teacher_access set approved = true, is_admin = true where user_id = auth.uid() $q$, 'adi müəllim özünü admin edə bilmir') where false; -- update RLS-də sadəcə 0 sətir olur, aşağıda yoxlanılır
update teacher_access set is_admin = true, daily_limit_usd = 999 where user_id = auth.uid();
select t_ok((select not is_admin and daily_limit_usd < 999 from teacher_access where user_id = auth.uid()), 'özünü admin edə və limitini qaldıra bilmir');
select t_err('select admin_teachers()', 'admin olmayan admin siyahısını görə bilmir');
reset role;
select t_ok((select title from tests where id = '00000000-0000-4000-8000-0000000000f1') = 'A', 'başqasının testi dəyişmədi');

-- ---------- anonim istifadəçi cədvəlləri görmür ----------
set role anon;
reset request.jwt.claim.sub;
select t_ok((select count(*) from questions) = 0, 'anon sualları (cavablarla) görmür');
select t_ok((select count(*) from students) = 0, 'anon şagird siyahısını görmür');
select t_ok((select count(*) from submissions) = 0, 'anon nəticələri görmür');

-- ---------- şagird kabineti ----------
select t_ok(student_portal('XXXXXXXX') is null, 'yanlış kod');
select t_ok(student_portal('aaaaaaaa') ->> 'name' = 'Əli', 'kiçik hərflə kod');
select t_ok(jsonb_array_length(student_portal('AAAAAAAA') -> 'tests') = 5, 'Əli 5 test görür (fərdi daxil)');
select t_ok(jsonb_array_length(student_portal('BBBBBBBB') -> 'tests') = 4, 'Nərgiz fərdi testi görmür');
select t_ok(student_get_test('BBBBBBBB', '00000000-0000-4000-8000-0000000000f5') is null, 'başqasının fərdi testi açılmır');
select t_ok(student_get_test('CCCCCCCC', '00000000-0000-4000-8000-0000000000f1') is null, 'başqa sinfin testi açılmır');
select t_ok(get_test_for_student('00000000-0000-4000-8000-0000000000f5') is null, 'fərdi test ümumi linklə açılmır');
select t_ok(student_get_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1')::text not like '%"answer"%', 'testdə cavab açarı yoxdur');
select t_ok(get_test_for_student('00000000-0000-4000-8000-0000000000f1')::text not like '%"answer"%', 'ümumi linkdə cavab açarı yoxdur');
select t_ok((student_submit_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1', '{"00000000-0000-4000-8000-0000000000e1":"2","00000000-0000-4000-8000-0000000000e2":"5"}') ->> 'score')::int = 1, 'bal serverdə hesablanır');
select t_err($q$ select student_submit_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1', '{}') $q$, 'eyni testi ikinci dəfə göndərmək olmur');
select t_ok((student_review('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1') ->> 'allowed')::boolean, 'göndərən kimi səhvlərə baxış');
select t_ok(student_review('BBBBBBBB', '00000000-0000-4000-8000-0000000000f1') is null, 'yazmayan şagird baxışı görmür');
select student_submit_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f2', '{}');
select t_ok(not (student_review('AAAAAAAA', '00000000-0000-4000-8000-0000000000f2') ->> 'allowed')::boolean, 'bağlananda rejimi: test açıqkən gizli');
select t_ok(student_review('AAAAAAAA', '00000000-0000-4000-8000-0000000000f2')::text not like '%"answer"%', 'gizli rejimdə cavab yoxdur');
select t_ok((student_get_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f4') ->> 'overdue')::boolean, 'son tarix keçib');
select t_err($q$ select student_submit_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f4', '{}') $q$, 'son tarixdən sonra qəbul edilmir');
select t_ok((student_submit_test('BBBBBBBB', '00000000-0000-4000-8000-0000000000f3', '{}') ->> 'late')::boolean, 'başlamadan göndərilən vaxtlı test gecikmiş sayılır');
select t_ok(student_start_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f3') ->> 'started_at' = student_start_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f3') ->> 'started_at', 'başlama anı bir dəfə yazılır');
select t_ok(not (student_submit_test('AAAAAAAA', '00000000-0000-4000-8000-0000000000f3', '{}') ->> 'late')::boolean, 'vaxtında göndərilən gecikmiş deyil');
select t_ok((submit_test('00000000-0000-4000-8000-0000000000f1', 'Qonaq', '{"00000000-0000-4000-8000-0000000000e1":"2"}') ->> 'score')::int = 1, 'ümumi link işləyir');
select t_err($q$ select submit_test('00000000-0000-4000-8000-0000000000f5', 'Qonaq', '{}') $q$, 'fərdi testə ümumi linklə göndərmək olmur');

-- ---------- təsdiq və limit ----------
reset role;
insert into auth.users (id, email) values ('00000000-0000-4000-8000-0000000000a3', 'yeni@x.az');
select t_ok((select not approved from teacher_access where email = 'yeni@x.az'), 'yeni qeydiyyat təsdiq gözləyir');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a3';
select t_ok(not (ai_gate() ->> 'approved')::boolean, 'ai_gate: təsdiqsiz');
update teacher_access set approved = true where user_id = auth.uid();
select t_ok(not (ai_gate() ->> 'approved')::boolean, 'özünü təsdiqləyə bilmir');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
update teacher_access set approved = true where email = 'yeni@x.az';
select t_ok(jsonb_array_length(admin_teachers()) = 3, 'admin hamını görür');
reset role;
select t_ok((select approved from teacher_access where email = 'yeni@x.az'), 'admin təsdiqlədi');

-- ---------- 009: göndərmə qoruması, ölçü, səhv jurnalı ----------
set role anon;
reset request.jwt.claim.sub;
select t_err($q$ select submit_test('00000000-0000-4000-8000-0000000000f1', ' qonaq ', '{}') $q$, 'ümumi linkdə eyni adla ikinci göndərmə');
select t_err($q$ select student_submit_test('BBBBBBBB', '00000000-0000-4000-8000-0000000000f1', jsonb_build_object('x', repeat('a', 70000))) $q$, 'həddən böyük cavab qəbul edilmir');
insert into app_errors (source, message, url) values ('student', 'sınaq xətası', '/t/x');
select t_ok((select count(*) from app_errors) = 0, 'anon jurnalı oxuya bilmir');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
insert into app_errors (message) values ('müəllim xətası');
select t_ok((select count(*) from app_errors) = 0, 'adi müəllim jurnalı oxuya bilmir');
select t_err($q$ insert into app_errors (message, user_id) values ('saxta', '00000000-0000-4000-8000-0000000000a1') $q$, 'başqasının adından jurnal yazısı');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
select t_ok((select count(*) from app_errors) = 2, 'admin jurnalı görür');
reset role;
insert into app_errors (message) select 'axın ' || g from generate_series(1, 60) g;
select t_ok((select count(*) from app_errors) <= 32, 'dəqiqədə 30-dan çox jurnal yazısı atılır');
select t_err($q$ insert into questions (teacher_id, body, answer) values ('00000000-0000-4000-8000-0000000000a1', repeat('x', 20001), '1') $q$, 'həddən uzun sual mətni');

-- ---------- 009: təsdiqsiz yazı, mənfi xərc ----------
reset role;
insert into auth.users (id, email) values ('00000000-0000-4000-8000-0000000000a4', 'spam@x.az');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a4';
select t_err($q$ insert into classes (teacher_id, name) values (auth.uid(), 'spam') $q$, 'təsdiqsiz hesab sinif yarada bilmir');
select t_err($q$ insert into questions (teacher_id, body, answer) values (auth.uid(), 'spam', '1') $q$, 'təsdiqsiz hesab sual yaza bilmir');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_err($q$ insert into ai_usage (teacher_id, action, model, cost_usd) values (auth.uid(), 'x', 'opus', -100) $q$, 'mənfi xərc yazmaq olmur');
insert into ai_usage (teacher_id, action, model, cost_usd) values (auth.uid(), 'x', 'opus', 0.5);
insert into classes (teacher_id, name) values (auth.uid(), 'Təsdiqli müəllimin sinfi');
select t_ok((select count(*) from classes) = 2, 'təsdiqli müəllim normal yazır');
reset role;

-- ---------- 010: səhv dəftəri ----------
reset role;
select t_ok((select count(*) from mistakes where student_id = '00000000-0000-4000-8000-0000000000b1' and status = 'open') = 1, 'səhv cavab dəftərə düşdü, boş cavab düşmədi');
select t_ok((select question_id from mistakes where student_id = '00000000-0000-4000-8000-0000000000b1') = '00000000-0000-4000-8000-0000000000e2', 'düz cavablanan sual dəftərdə deyil');
select t_ok((select count(*) from mistakes where student_id = '00000000-0000-4000-8000-0000000000b2') = 0, 'boş göndərilən test dəftər yaratmır');
insert into questions (id, teacher_id, body, options, answer, qtype, similar_to, ai_status) values
  ('00000000-0000-4000-8000-0000000000e3', '00000000-0000-4000-8000-0000000000a1', '3+3', '["5","6","7","8","9"]', '6', 'mcq', '00000000-0000-4000-8000-0000000000e2', 'passed');
select id as mid from mistakes where student_id = '00000000-0000-4000-8000-0000000000b1' \gset
set role anon;
reset request.jwt.claim.sub;
select t_ok(jsonb_array_length(student_mistakes('AAAAAAAA') -> 'items') = 0 and (student_mistakes('AAAAAAAA') ->> 'open')::int = 1, 'təkrar bir gün sonra açılır');
reset role;
update mistakes set due_at = now() - interval '1 minute' where id = :'mid';
set role anon;
select t_ok(student_mistakes('AAAAAAAA') #>> '{items,0,question,id}' = '00000000-0000-4000-8000-0000000000e3', 'əvvəl həmin sualın bənzəri verilir');
select t_ok(student_mistakes('AAAAAAAA')::text not like '%"answer"%', 'dəftərdə cavab açarı yoxdur');
select t_ok(student_mistakes('BBBBBBBB') -> 'items' = '[]'::jsonb, 'başqa şagird bu dəftəri görmür');
select t_err(format('select student_answer_mistake(%L, %L, %L)', 'CCCCCCCC', :'mid', '6'), 'başqa şagird cavab verə bilmir');
select t_ok(not (student_answer_mistake('AAAAAAAA', :'mid', '5') ->> 'correct')::boolean, 'səhv cavab qəbul olunmur');
select t_ok(jsonb_array_length(student_mistakes('AAAAAAAA') -> 'items') = 0 and (student_mistakes('AAAAAAAA') ->> 'open')::int = 1, 'səhvdən sonra sual dəftərdə qalır, 2 gün sonra');
select t_err(format('select student_answer_mistake(%L, %L, %L)', 'AAAAAAAA', :'mid', '6'), 'vaxtı çatmamış suala cavab olmur');
reset role;
update mistakes set due_at = now() - interval '1 minute' where id = :'mid';
set role anon;
select t_ok(student_mistakes('AAAAAAAA') #>> '{items,0,question,id}' = '00000000-0000-4000-8000-0000000000e2', 'görülən bənzər təkrarlanmır, başqası yoxdursa orijinal');
select t_ok((student_answer_mistake('AAAAAAAA', :'mid', ' 4 ') ->> 'correct')::boolean, 'düz cavab');
select t_ok((student_mistakes('AAAAAAAA') ->> 'open')::int = 0 and (student_mistakes('AAAAAAAA') ->> 'cleared')::int = 1, 'düz tapılan sual dəftərdən silindi');
select t_ok((select count(*) from mistakes) = 0, 'anon dəftər cədvəlini görmür');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from mistakes) = 0, 'başqa müəllim dəftəri görmür');
select t_err($q$ insert into mistakes (teacher_id, student_id, question_id) values (auth.uid(), '00000000-0000-4000-8000-0000000000b3', '00000000-0000-4000-8000-0000000000e1') $q$, 'müəllim dəftərə əl ilə yaza bilmir');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
select t_ok((select count(*) from mistakes) = 1, 'müəllim öz şagirdinin dəftərini görür');
select t_err($q$ update mistakes set status = 'open' $q$, 'müəllim statusu birbaşa dəyişə bilmir');
select t_ok((select status from mistakes) = 'cleared', 'status dəyişmədi');
reset role;

-- ---------- 011: açıq testdəki sualın cavabı dəftərdən sızmır ----------
reset role;
insert into mistakes (teacher_id, student_id, question_id, test_id, due_at) values
  ('00000000-0000-4000-8000-0000000000a1', '00000000-0000-4000-8000-0000000000b1', '00000000-0000-4000-8000-0000000000e1', '00000000-0000-4000-8000-0000000000f2', now() - interval '1 minute');
set role anon;
select t_ok((student_mistakes('AAAAAAAA') ->> 'due')::int = 0 and jsonb_array_length(student_mistakes('AAAAAAAA') -> 'items') = 0, 'açıq ("bağlananda") testdəki sual təkrara verilmir');
reset role;
select id as mid2 from mistakes where question_id = '00000000-0000-4000-8000-0000000000e1' \gset
update mistakes set practice_id = '00000000-0000-4000-8000-0000000000e1' where id = :'mid2';
set role anon;
select t_err(format('select student_answer_mistake(%L, %L, %L)', 'AAAAAAAA', :'mid2', '2'), 'açıq testdəki suala dəftərdən cavab almaq olmur');
reset role;
update tests set is_open = false where '00000000-0000-4000-8000-0000000000e1' = any(question_ids);
set role anon;
select t_ok(student_mistakes('AAAAAAAA') #>> '{items,0,question,id}' = '00000000-0000-4000-8000-0000000000e1', 'test bağlanandan sonra təkrara verilir');
reset role;

-- ---------- 012: deneme, analiz, dərs qeydləri ----------
reset role;
update tests set is_open = true, kind = 'deneme' where id = '00000000-0000-4000-8000-0000000000f1';
update classes set exam_date = current_date + 30 where id = '00000000-0000-4000-8000-0000000000c1';
update questions set topic = 'Fonksiyonlar' where id = '00000000-0000-4000-8000-0000000000e2';
set role anon;
select t_ok((student_analysis('AAAAAAAA') ->> 'days_left')::int = 30, 'imtahana qalan gün');
select t_ok(exists (select 1 from jsonb_array_elements(student_analysis('AAAAAAAA') -> 'results') r where r ->> 'kind' = 'deneme' and (r ->> 'score')::int = 1 and (r ->> 'empty')::int = 0), 'deneme nəticəsi: bal və boş sayı');
select t_ok(exists (select 1 from jsonb_array_elements(student_analysis('AAAAAAAA') -> 'topics') r where r ->> 'topic' = 'Fonksiyonlar' and (r ->> 'right')::int = 0 and (r ->> 'total')::int = 1), 'mövzu analizi (açıq, göndərən kimi göstər testi)');
select t_ok(not exists (select 1 from jsonb_array_elements(student_analysis('BBBBBBBB') -> 'topics') r where (r ->> 'total')::int > 0 and r ->> 'topic' = 'Fonksiyonlar'), 'başqa tələbənin analizi qarışmır');
reset role;
update tests set review_mode = 'after_close' where id = '00000000-0000-4000-8000-0000000000f1';
set role anon;
select t_ok(not exists (select 1 from jsonb_array_elements(student_analysis('AAAAAAAA') -> 'topics') r where r ->> 'topic' = 'Fonksiyonlar'), 'açıq "bağlananda" testi mövzu analizinə düşmür (cavab sızmır)');
reset role;
update tests set review_mode = 'after_submit' where id = '00000000-0000-4000-8000-0000000000f1';
-- dərs qeydləri: müəllim yazır, öz tələbəsi görür
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
insert into lesson_notes (class_id, title, topic, body) values ('00000000-0000-4000-8000-0000000000c1', 'Fonksiyonlar 1', 'Fonksiyonlar', 'f(x) tərifi');
insert into lesson_notes (student_id, title, body) values ('00000000-0000-4000-8000-0000000000b2', 'Nərgiz üçün', 'fərdi');
select t_err($q$ insert into lesson_notes (class_id, title) values ('00000000-0000-4000-8000-0000000000c2', 'başqasının sinfi') $q$, 'başqasının sinfinə qeyd yazmaq olmur');
select t_err($q$ insert into lesson_notes (title) values ('heç kimə') $q$, 'qeyd sinfə və ya tələbəyə bağlı olmalıdır');
insert into storage.objects (bucket_id, name) values ('notes', auth.uid()::text || '/a.pdf');
select t_err($q$ insert into storage.objects (bucket_id, name) values ('notes', '00000000-0000-4000-8000-0000000000a2/x.pdf') $q$, 'başqasının qovluğuna fayl yazmaq olmur');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from lesson_notes) = 0, 'başqa müəllim qeydləri görmür');
delete from storage.objects where bucket_id = 'notes';
set role anon;
reset request.jwt.claim.sub;
select t_ok((select count(*) from lesson_notes) = 0, 'anon qeyd cədvəlini görmür');
select t_err($q$ insert into storage.objects (bucket_id, name) values ('notes', 'x/y.pdf') $q$, 'anon fayl yükləyə bilmir');
select t_ok(jsonb_array_length(student_notes('AAAAAAAA')) = 1, 'Əli yalnız sinif qeydini görür');
select t_ok(jsonb_array_length(student_notes('BBBBBBBB')) = 2, 'Nərgiz sinif + fərdi qeydi görür');
select t_ok(jsonb_array_length(student_notes('CCCCCCCC')) = 0, 'başqa sinif görmür');
reset role;
select t_ok((select count(*) from storage.objects) = 1, 'başqa müəllim faylı silə bilmədi');
select t_ok((select public from storage.buckets where id = 'notes'), 'qeyd qovluğu yaradıldı');

-- ---------- 013: dərs, ödəniş, gizli qeyd, real çətinlik ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
update students set lesson_price = 30, teacher_note = 'gizli: üslü sayılarda zəif' where id = '00000000-0000-4000-8000-0000000000b1';
insert into lessons (student_id, status, fee, lesson_date) values ('00000000-0000-4000-8000-0000000000b1', 'came', 30, current_date), ('00000000-0000-4000-8000-0000000000b1', 'missed', 0, current_date - 1);
insert into payments (student_id, amount) values ('00000000-0000-4000-8000-0000000000b1', 20);
select t_err($q$ insert into payments (student_id, amount) values ('00000000-0000-4000-8000-0000000000b1', -5) $q$, 'mənfi ödəniş olmur');
select t_err($q$ insert into lessons (student_id) values ('00000000-0000-4000-8000-0000000000b3') $q$, 'başqasının tələbəsinə dərs yazmaq olmur');
select t_ok((select sum(fee) from lessons) - (select sum(amount) from payments) = 10, 'borc hesablanır');
select t_ok(exists (select 1 from question_stats() where question_id = '00000000-0000-4000-8000-0000000000e2' and attempts >= 1), 'real nəticə statistikası');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from lessons) = 0 and (select count(*) from payments) = 0, 'başqa müəllim dərs və ödənişləri görmür');
select t_ok((select count(*) from question_stats()) = 0, 'başqa müəllim statistikanı görmür');
select t_ok((select count(*) from students where teacher_note is not null) = 0, 'başqa müəllim gizli qeydi görmür');
set role anon;
reset request.jwt.claim.sub;
select t_ok((select count(*) from lessons) = 0 and (select count(*) from payments) = 0, 'anon dərs/ödəniş görmür');
select t_ok(student_portal('AAAAAAAA')::text not like '%gizli%' and student_portal('AAAAAAAA')::text not like '%lesson_price%', 'tələbə gizli qeydi və qiyməti görmür');
select t_ok(student_analysis('AAAAAAAA')::text not like '%gizli%' and student_mistakes('AAAAAAAA')::text not like '%gizli%', 'tələbə funksiyaları gizli qeydi qaytarmır');
reset role;

-- ---------- 014: video link ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
insert into lesson_notes (class_id, title, link_url) values ('00000000-0000-4000-8000-0000000000c1', 'Video dərs', 'https://youtu.be/abc');
select t_err($q$ insert into lesson_notes (class_id, title, link_url) values ('00000000-0000-4000-8000-0000000000c1', 'pis', 'javascript:alert(1)') $q$, 'yalnız http(s) link');
set role anon;
reset request.jwt.claim.sub;
select t_ok(student_notes('AAAAAAAA')::text like '%https://youtu.be/abc%', 'tələbə video linkini görür');
reset role;

-- ---------- 015: tələbənin həll şəkli ----------
set role anon;
reset request.jwt.claim.sub;
select t_ok(student_save_drawings('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1', '{"00000000-0000-4000-8000-0000000000e1":"data:image/jpeg;base64,QUJD","00000000-0000-4000-8000-0000000000e3":"data:image/jpeg;base64,QUJD"}') = 1, 'yalnız testdəki suala şəkil yazılır');
select t_err($q$ select student_save_drawings('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1', '{"00000000-0000-4000-8000-0000000000e2":"data:image/svg+xml;base64,PHN2Zz4="}') $q$, 'SVG qəbul edilmir');
select t_err($q$ select student_save_drawings('CCCCCCCC', '00000000-0000-4000-8000-0000000000f1', '{}') $q$, 'testi yazmayan şəkil göndərə bilmir');
select t_ok((select count(*) from submission_drawings) = 0, 'anon şəkilləri görmür');
reset role;
update submissions set created_at = now() - interval '2 hours' where student_id = '00000000-0000-4000-8000-0000000000b1' and test_id = '00000000-0000-4000-8000-0000000000f1';
set role anon;
select t_err($q$ select student_save_drawings('AAAAAAAA', '00000000-0000-4000-8000-0000000000f1', '{}') $q$, '30 dəqiqədən sonra göndərmək olmur');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from submission_drawings) = 0, 'başqa müəllim şəkli görmür');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
select t_ok((select count(*) from submission_drawings) = 1, 'müəllim öz tələbəsinin həllini görür');
select t_err($q$ insert into submission_drawings (submission_id, question_id, image) select id, id, 'data:image/png;base64,QQ==' from submissions limit 1 $q$, 'müəllim birbaşa yaza bilmir');
reset role;

-- ---------- 016: aylıq ödəniş, gündə bir dərs qeydi ----------
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
update students set pay_day = 5 where id = '00000000-0000-4000-8000-0000000000b1';
select t_err($q$ update students set pay_day = 40 where id = '00000000-0000-4000-8000-0000000000b1' $q$, 'ödəniş günü 1–31');
insert into lessons (student_id, lesson_date, status) values ('00000000-0000-4000-8000-0000000000b1', current_date - 5, 'came');
select t_err($q$ insert into lessons (student_id, lesson_date, status) values ('00000000-0000-4000-8000-0000000000b1', current_date - 5, 'missed') $q$, 'eyni gün iki qeyd olmur');
reset role;

-- ---------- 017: qrupun mövzu planı ----------
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
update classes set plan = '{"topics":[{"t":"Kümeler","done":"2026-01-01"}]}' where id = '00000000-0000-4000-8000-0000000000c1';
select t_ok((select plan->'topics'->0->>'t' from classes where id = '00000000-0000-4000-8000-0000000000c1') = 'Kümeler', 'müəllim planı saxlayır');
select t_err($q$ update classes set plan = '[1,2]' where id = '00000000-0000-4000-8000-0000000000c1' $q$, 'plan obyekt olmalıdır');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
update classes set plan = '{"x":1}' where id = '00000000-0000-4000-8000-0000000000c1';
reset role;
select t_ok((select plan ? 'topics' from classes where id = '00000000-0000-4000-8000-0000000000c1'), 'başqa müəllim planı dəyişə bilmir');

-- ---------- 018: dərs cədvəli ----------
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a1';
update classes set schedule = '{"slots":[{"d":2,"s":"16:00","e":"17:00"}],"since":"2026-10-30"}' where id = '00000000-0000-4000-8000-0000000000c1';
select t_ok((select schedule->'slots'->0->>'s' from classes where id = '00000000-0000-4000-8000-0000000000c1') = '16:00', 'müəllim cədvəli saxlayır');
select t_err($q$ update classes set schedule = '"x"' where id = '00000000-0000-4000-8000-0000000000c1' $q$, 'cədvəl obyekt olmalıdır');
set request.jwt.claim.sub = '00000000-0000-4000-8000-0000000000a2';
update classes set schedule = '{"slots":[]}' where id = '00000000-0000-4000-8000-0000000000c1';
reset role;
select t_ok((select jsonb_array_length(schedule->'slots') = 1 from classes where id = '00000000-0000-4000-8000-0000000000c1'), 'başqa müəllim cədvəli dəyişə bilmir');

\echo 'NO ERRORS: bütün baza yoxlamaları keçdi'

-- 019: şəxsi qeydlər, sual göndərmə və müəllim cavablarının izolyasiyası
reset role;
insert into lesson_notes(id,teacher_id,class_id,title,topic) values('00000000-0000-4000-8000-000000001901','00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000c1','Portal materialı','Sayılar');
insert into lesson_notes(id,teacher_id,student_id,title) values('00000000-0000-4000-8000-000000001902','00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000b2','Fərdi material');
set role anon;
reset request.jwt.claim.sub;
select student_material_done('AAAAAAAA','00000000-0000-4000-8000-000000001901',true);
select student_material_done('AAAAAAAA','00000000-0000-4000-8000-000000001901',false);
select student_material_done('AAAAAAAA','00000000-0000-4000-8000-000000001901',true);
select t_ok(jsonb_array_length(student_hub('AAAAAAAA')->'progress')=1,'təkrar qeyd bir sətir saxlayır');
select t_ok(jsonb_array_length(student_hub('BBBBBBBB')->'progress')=0,'başqa tələbə qeydi görmür');
select t_err($q$ select student_hub('INVALID') $q$,'yanlış kod hub-a girmir');
select t_err($q$ select student_material_done('CCCCCCCC','00000000-0000-4000-8000-000000001901',true) $q$,'başqa qrupun materialı');
select t_err($q$ select student_material_done('AAAAAAAA','00000000-0000-4000-8000-000000001902',true) $q$,'başqa tələbənin materialı');
select student_ask('AAAAAAAA','Materialı izah edin',null,null,'00000000-0000-4000-8000-000000001901');
select student_ask('AAAAAAAA','Bu sualı izah edin','00000000-0000-4000-8000-0000000000f1','00000000-0000-4000-8000-0000000000e1',null);
select t_err($q$ select student_ask('BBBBBBBB','x','00000000-0000-4000-8000-0000000000f5','00000000-0000-4000-8000-0000000000e1',null) $q$,'fərdi testdən başqa tələbə yaza bilmir');
select t_err($q$ select student_ask('CCCCCCCC','x','00000000-0000-4000-8000-0000000000f1','00000000-0000-4000-8000-0000000000e1',null) $q$,'başqa müəllimin testi');
select t_err($q$ select student_ask('AAAAAAAA',' ',null,null,'00000000-0000-4000-8000-000000001901') $q$,'boş sual rədd edilir');
select t_err('select * from student_questions','anon cədvəli oxuya bilmir');
select t_ok(jsonb_array_length(student_hub('BBBBBBBB')->'messages')=0,'başqa tələbə mesajı görmür');
select t_ok(student_hub('AAAAAAAA')::text not like '%"answer"%' and student_hub('AAAAAAAA')::text not like '%"solution"%','hub cavab açarını daşımır');
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from student_questions)=0,'başqa müəllim mesajı görmür');
select t_ok((select count(*) from material_progress)=0,'başqa müəllim tamamlanmanı görmür');
update student_questions set reply='icazəsiz';
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select t_ok((select count(*) from student_questions where reply is not null)=0,'başqa müəllim cavab yaza bilmədi');
update student_questions set reply='İzah',replied_at=now() where student_id='00000000-0000-4000-8000-0000000000b1';
select t_err($q$ update student_questions set body='dəyişdi' $q$,'müəllim tələbə mətnini dəyişə bilmir');
set role anon;
select t_ok(student_hub('AAAAAAAA')->'messages'->0->>'reply'='İzah','tələbə müəllim cavabını görür');
do $$ begin for i in 1..18 loop perform student_ask('AAAAAAAA','Təkrar sual',null,null,'00000000-0000-4000-8000-000000001901'); end loop; end $$;
select t_err($q$ select student_ask('AAAAAAAA','21-ci',null,null,'00000000-0000-4000-8000-000000001901') $q$,'gündəlik limit');
reset role;
\echo 'NO ERRORS: tələbə portalının izolyasiyası keçdi'

-- 020: server AI rezervi, tələbə başına gündə 3 sual və Bakı gecə sərhədi
reset role;
update teacher_access set daily_limit_usd=100,monthly_limit_usd=100 where user_id='00000000-0000-4000-8000-0000000000a1';
set role anon;
select t_ok((student_ai_allowance('AAAAAAAA')->>'remaining')::int=3,'yeni gündə 3 sual');
select student_ai_reserve('AAAAAAAA')->>'ticket' as solver_ticket \gset
select student_ai_reserve('AAAAAAAA');
select student_ai_reserve('AAAAAAAA');
select t_ok((student_ai_allowance('AAAAAAAA')->>'remaining')::int=0,'3 sorğudan sonra limit sıfır');
select t_err($q$ select student_ai_reserve('AAAAAAAA') $q$,'4-cü sual bloklanır');
select t_ok((student_ai_allowance('BBBBBBBB')->>'remaining')::int=3,'hər tələbənin limiti ayrıdır');
select student_ai_finish(:'solver_ticket',100,200,0.0022);
select t_err(format('select student_ai_finish(%L,100,200,0)',:'solver_ticket'),'eyni rezerv iki dəfə bağlanmır');
select t_err('select * from student_ai_tickets','rezerv tokenləri tələbəyə görünmür');
select t_err($q$ select student_ai_reserve('INVALID') $q$,'etibarsız kod AI xərci yaratmır');
select t_err($q$ select student_ai_allowance('INVALID') $q$,'etibarsız kod sayğacı oxumur');
reset role;
select t_ok((select count(*) from ai_usage where action='student_solve' and teacher_id='00000000-0000-4000-8000-0000000000a1')=3,'bütün cəhdlərin müəllim xərci yazılır');
update student_ai_tickets set created_at=(date_trunc('day',now() at time zone 'Asia/Baku') at time zone 'Asia/Baku')-interval '1 second';
set role anon;
select t_ok((student_ai_allowance('AAAAAAAA')->>'remaining')::int=3,'Bakı gecə sərhədindən əvvəlki sorğular sayılmır');
reset role;
update teacher_access set daily_limit_usd=0 where user_id='00000000-0000-4000-8000-0000000000a1';
set role anon;
select t_err($q$ select student_ai_reserve('BBBBBBBB') $q$,'müəllim xərc limiti də qorunur');
select t_ok((student_ai_allowance('BBBBBBBB')->>'remaining')::int=3,'rədd edilmiş rezerv tələbənin haqqını azaltmır');
reset role;
\echo 'NO ERRORS: tələbə Sol limiti keçdi'

-- 021: Qəşəm hesabı yalnız məhdud RPC vasitəsilə sahibinin dərs/ödənişlərini görür.
insert into auth.users(id,email) values('00000000-0000-4000-8000-0000000000a5','qesem@example.test');
update students set lesson_price=200,billing_start=date_trunc('month',now() at time zone 'Asia/Baku')::date,teacher_note='GIZLI QEYD' where id='00000000-0000-4000-8000-0000000000b1';
delete from payments where student_id='00000000-0000-4000-8000-0000000000b1';
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select set_payment_assistant('qesem@example.test','Qəşəm',true);
select t_ok((select count(*) from payment_assistants)=1,'sahib köməkçini görür');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a2';
select t_err($q$select set_payment_assistant('qesem@example.test','Başqası',true)$q$,'köməkçini başqa müəllim mənimsəyə bilmir');
select t_err($q$select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',false)$q$,'başqa müəllim köməkçini bağlaya bilmir');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_ok(payment_assistant_access()->>'name'='Qəşəm','Qəşəm adı');
select t_ok((select count(*) from questions)=0 and (select count(*) from students)=0 and (select count(*) from tests)=0,'köməkçiyə əsas cədvəllər açılmır');
select t_ok(not (payment_assistant_ledger(date_trunc('month',now() at time zone 'Asia/Baku')::date)::text like any(array['%GIZLI QEYD%','%access_code%','%Başqa%','%teacher_note%'])),'şəxsi qeydlər və başqa müəllim sızmır');
select t_err($q$insert into payments(teacher_id,student_id,amount) values('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000b1',999)$q$,'birbaşa ödəniş yazılmır');
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b3',date_trunc('month',now() at time zone 'Asia/Baku')::date,200)$q$,'başqa müəllimin tələbəsinə yazılmır');
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b1',date_trunc('month',now() at time zone 'Asia/Baku')::date,999)$q$,'məbləğ saxtalaşdırılmır');
select t_ok((payment_assistant_mark('00000000-0000-4000-8000-0000000000b1',date_trunc('month',now() at time zone 'Asia/Baku')::date,200)->>'saved')::boolean,'ödəniş qeydə alınır');
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b1',date_trunc('month',now() at time zone 'Asia/Baku')::date,200)$q$,'təkrar sorğu ikiqat ödəniş yaratmır');
select t_err($q$delete from assistant_payment_log$q$,'jurnal silinə bilmir');
select t_err($q$select set_payment_assistant('admin@x.az','x',true)$q$,'köməkçi icazə paylamır');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select t_ok((select count(*) from assistant_payment_log where actor_name='Qəşəm' and amount=200)=1,'ad, məbləğ və vaxt jurnalı');
select t_ok((select sum(amount) from payments where student_id='00000000-0000-4000-8000-0000000000b1')=200,'əsas dərs dəftərində məbləğ eynidir');
select t_err($q$update teacher_access set approved=true where user_id='00000000-0000-4000-8000-0000000000a5'$q$,'köməkçini təsadüfən müəllim etmək olmur');
select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',false);
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_ok(not (payment_assistant_access()->>'active')::boolean,'bağlı hesab məhdud rol olaraq qalır');
select t_err($q$select payment_assistant_ledger(current_date)$q$,'bağlı hesab dərsləri oxumur');
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b1',current_date,200)$q$,'bağlı hesab ödəniş yazmır');
reset role;
set role anon;
reset request.jwt.claim.sub;
select t_err('select payment_assistant_access()','anon köməkçi RPC çağırmır');
reset role;
-- Qismən ödənişdə yalnız qalan məbləğ, köhnə aydan başlayaraq yazılır.
update students set lesson_price=200,billing_start=(date_trunc('month',now() at time zone 'Asia/Baku')-interval '1 month')::date where id='00000000-0000-4000-8000-0000000000b2';
delete from payments where student_id='00000000-0000-4000-8000-0000000000b2';
insert into payments(teacher_id,student_id,amount) values('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000b2',50);
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',true);
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b2',date_trunc('month',now() at time zone 'Asia/Baku')::date,150)$q$,'köhnə borc atlanmır');
select t_ok((payment_assistant_mark('00000000-0000-4000-8000-0000000000b2',(date_trunc('month',now() at time zone 'Asia/Baku')-interval '1 month')::date,150)->>'amount')::numeric=150,'qismən ödənişin yalnız qalığı yazılır');
select t_err($q$select payment_assistant_mark('00000000-0000-4000-8000-0000000000b1',(date_trunc('month',now() at time zone 'Asia/Baku')+interval '1 month')::date,200)$q$,'gələcək ayı köməkçi yaza bilmir');
reset role;
\echo 'NO ERRORS: Qəşəm məhdud giriş və ödəniş jurnalı keçdi'

-- 022: nömrə yalnız sahibə və aktiv köməkçiyə verilir.
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
update students set parent_phone='+994501234567' where id='00000000-0000-4000-8000-0000000000b1';
select t_ok((select parent_phone from students where id='00000000-0000-4000-8000-0000000000b1')='+994501234567','sahib nömrəni saxlayır');
select t_err($q$update students set parent_phone='javascript:alert(1)' where id='00000000-0000-4000-8000-0000000000b1'$q$,'yanlış nömrə rədd edilir');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a2';
select t_ok((select count(*) from students where parent_phone='+994501234567')=0,'başqa müəllim nömrəni görmür');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_ok(payment_assistant_ledger(date_trunc('month',current_date)::date)::text like '%+994501234567%','aktiv köməkçi nömrəni görür');
update students set parent_phone=null where id='00000000-0000-4000-8000-0000000000b1';
select t_ok(payment_assistant_ledger(date_trunc('month',current_date)::date)::text like '%+994501234567%','köməkçi nömrəni dəyişə bilmir');
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',false);
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_err($q$select payment_assistant_ledger(date_trunc('month',current_date)::date)$q$,'bağlı köməkçi nömrəni görmür');
reset role;
set role anon;
reset request.jwt.claim.sub;
select t_ok(not (student_portal('AAAAAAAA') ? 'parent_phone') and student_portal('AAAAAAAA')::text not like '%+994501234567%','tələbə portalına nömrə verilmir');
reset role;
\echo 'NO ERRORS: valideyn nömrəsinin məxfiliyi keçdi'

-- 023: Qəşəm başlama tarixini və ödənişin (işarələnmə) tarixini dəyişir, hər dəyişiklik jurnala düşür.
insert into payments(id,teacher_id,student_id,amount,paid_on) values('00000000-0000-4000-8000-0000000000f9',(select teacher_id from classes where id='00000000-0000-4000-8000-0000000000c2'),'00000000-0000-4000-8000-0000000000b3',77,current_date) on conflict do nothing;
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',true);
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_ok(payment_assistant_ledger(date_trunc('month',current_date)::date)->'students'->0 ? 'billing_start' and jsonb_array_length(payment_assistant_ledger(date_trunc('month',current_date)::date)->'students'->0->'payments')>=0,'köməkçi başlama tarixini və ödənişləri görür');
select t_ok(payment_assistant_ledger(date_trunc('month',current_date)::date)::text not like '%0000000000f9%','başqa müəllimin ödənişi sızmır');
select t_ok((payment_assistant_set_start('00000000-0000-4000-8000-0000000000b1',(date_trunc('month',current_date)-interval '2 month')::date+14)->>'saved')::boolean,'başlama tarixi dəyişir');
select t_err($q$select payment_assistant_set_start('00000000-0000-4000-8000-0000000000b3',current_date)$q$,'başqa müəllimin tələbəsinin başlama tarixi dəyişmir');
select t_err($q$select payment_assistant_set_start('00000000-0000-4000-8000-0000000000b1',null)$q$,'boş başlama tarixi rədd edilir');
select t_err($q$select payment_assistant_set_paid_on('00000000-0000-4000-8000-0000000000f9',current_date-1)$q$,'başqa müəllimin ödənişinin tarixi dəyişmir');
select t_err($q$select payment_assistant_set_paid_on((select (p->>'id')::uuid from jsonb_array_elements(payment_assistant_ledger(date_trunc('month',current_date)::date)->'students'->0->'payments') p limit 1),current_date+5)$q$,'gələcək tarix rədd edilir');
select t_ok((payment_assistant_set_paid_on((select (p->>'id')::uuid from jsonb_array_elements((select s from jsonb_array_elements(payment_assistant_ledger(date_trunc('month',current_date)::date)->'students') s where s->>'id'='00000000-0000-4000-8000-0000000000b1')->'payments') p limit 1),current_date-3)->>'saved')::boolean,'işarələnmə tarixi dəyişir');
reset role;
select t_ok((select billing_start from students where id='00000000-0000-4000-8000-0000000000b1')=(date_trunc('month',current_date)-interval '2 month')::date+14,'başlama tarixi bazada yeniləndi');
select t_ok(exists(select 1 from payments where student_id='00000000-0000-4000-8000-0000000000b1' and paid_on=current_date-3) and (select sum(amount) from payments where student_id='00000000-0000-4000-8000-0000000000b1')=200,'tarix dəyişdi, məbləğ dəyişmədi');
select t_ok((select paid_on from payments where id='00000000-0000-4000-8000-0000000000f9')=current_date,'başqa müəllimin ödənişi toxunulmaz qaldı');
select t_ok((select count(*) from assistant_payment_log where action='start' and actor_name='Qəşəm')=1 and (select count(*) from assistant_payment_log where action='paid_on' and new_value=(current_date-3)::text)=1,'tarix dəyişiklikləri jurnala yazılır');
set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a1';
select toggle_payment_assistant('00000000-0000-4000-8000-0000000000a5',false);
set request.jwt.claim.sub='00000000-0000-4000-8000-0000000000a5';
select t_err($q$select payment_assistant_set_start('00000000-0000-4000-8000-0000000000b1',current_date)$q$,'bağlı köməkçi başlama tarixini dəyişmir');
reset role;
set role anon;
reset request.jwt.claim.sub;
select t_err($q$select payment_assistant_set_paid_on('00000000-0000-4000-8000-0000000000f9',current_date)$q$,'anon tarix dəyişmir');
reset role;
\echo 'NO ERRORS: Qəşəm tarixləri keçdi'
