-- Müəllim+ · 23-cü yeniləmə: Qəşəm də başlama tarixini və "ödənilib" işarəsinin tarixini görür və dəyişir.
-- Supabase → SQL Editor → New query → bu faylın hamısını yapışdır → Run. Təkrar işlətmək zərərsizdir.
-- Hər dəyişiklik köməkçinin adı, köhnə və yeni tarixlə jurnala yazılır.

alter table public.assistant_payment_log add column if not exists action text not null default 'mark';
alter table public.assistant_payment_log add column if not exists old_value text;
alter table public.assistant_payment_log add column if not exists new_value text;
alter table public.assistant_payment_log alter column payment_id drop not null;
alter table public.assistant_payment_log drop constraint if exists assistant_payment_log_action_check;
alter table public.assistant_payment_log add constraint assistant_payment_log_action_check check (action in ('mark','start','paid_on'));

-- Siyahıya başlama tarixi və ödənişlər (tarixi ilə) əlavə olunur
create or replace function public.payment_assistant_ledger(p_month date)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare owner_id uuid; result jsonb; start_month date;
begin
 select a.teacher_id into owner_id from payment_assistants a join teacher_access t on t.user_id=a.teacher_id where a.user_id=auth.uid() and a.active and t.approved;
 if owner_id is null then raise exception 'Giriş icazəsi yoxdur'; end if;
 if p_month is null or p_month<>date_trunc('month',p_month)::date or p_month<date '2000-01-01' or p_month>date '2100-01-01' then raise exception 'Ay düzgün deyil'; end if;
 start_month:=date_trunc('month',now() at time zone 'Asia/Baku')::date;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.full_name,'parent_phone',s.parent_phone,'class_name',c.name,'monthly_fee',s.lesson_price,'pay_day',s.pay_day,
 'billing_start',s.billing_start,
 'next_month',(coalesce(date_trunc('month',s.billing_start)::date,start_month)+make_interval(months=>case when s.lesson_price>0 then least(1200,floor(p.total/s.lesson_price))::int else 0 end))::date,
 'remaining',case when s.lesson_price>0 then s.lesson_price-mod(p.total,s.lesson_price) else 0 end,
 'payments',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'amount',x.amount,'paid_on',x.paid_on,'created_at',x.created_at) order by x.paid_on,x.created_at),'[]'::jsonb) from payments x where x.teacher_id=owner_id and x.student_id=s.id),
 'lessons',(select coalesce(jsonb_agg(jsonb_build_object('date',l.lesson_date,'status',l.status,'topic',l.topic) order by l.lesson_date desc),'[]'::jsonb) from lessons l where l.teacher_id=owner_id and l.student_id=s.id and l.lesson_date>=p_month and l.lesson_date<(p_month+interval '1 month'))
 ) order by s.full_name),'[]'::jsonb) into result
 from students s join classes c on c.id=s.class_id
 cross join lateral(select coalesce(sum(amount),0)::numeric as total from payments where teacher_id=owner_id and student_id=s.id) p
 where c.teacher_id=owner_id;
 return jsonb_build_object('students',result);
end;
$$;

-- Başlama tarixi (hesab bu aydan başlayır)
create or replace function public.payment_assistant_set_start(p_student uuid,p_date date)
returns jsonb language plpgsql security definer set search_path=public as $$
declare a payment_assistants%rowtype; s students%rowtype;
begin
 select * into a from payment_assistants where user_id=auth.uid() and active for share;
 if not found or not exists(select 1 from teacher_access where user_id=a.teacher_id and approved) then raise exception 'Giriş icazəsi yoxdur'; end if;
 if p_date is null or p_date<date '2000-01-01' or p_date>date '2100-01-01' then raise exception 'Tarix düzgün deyil'; end if;
 select st.* into s from students st join classes c on c.id=st.class_id where st.id=p_student and c.teacher_id=a.teacher_id for update of st;
 if not found then raise exception 'Tələbə tapılmadı'; end if;
 if s.billing_start is not distinct from p_date then return jsonb_build_object('saved',false); end if;
 update students set billing_start=p_date where id=s.id;
 insert into assistant_payment_log(teacher_id,actor_id,actor_name,student_id,student_name,payment_id,billing_month,amount,action,old_value,new_value)
  values(a.teacher_id,auth.uid(),a.display_name,s.id,s.full_name,null,date_trunc('month',p_date)::date,0,'start',s.billing_start::text,p_date::text);
 return jsonb_build_object('saved',true);
end;
$$;

-- "Ödənilib" işarəsinin tarixi = ödənişin alındığı gün (məbləğ dəyişmir, gələcək tarix olmaz)
create or replace function public.payment_assistant_set_paid_on(p_payment uuid,p_date date)
returns jsonb language plpgsql security definer set search_path=public as $$
declare a payment_assistants%rowtype; s students%rowtype; pay payments%rowtype;
begin
 select * into a from payment_assistants where user_id=auth.uid() and active for share;
 if not found or not exists(select 1 from teacher_access where user_id=a.teacher_id and approved) then raise exception 'Giriş icazəsi yoxdur'; end if;
 if p_date is null or p_date<date '2000-01-01' or p_date>(now() at time zone 'Asia/Baku')::date then raise exception 'Tarix düzgün deyil (gələcək tarix olmaz)'; end if;
 select * into pay from payments where id=p_payment and teacher_id=a.teacher_id;
 if not found then raise exception 'Ödəniş tapılmadı'; end if;
 select st.* into s from students st join classes c on c.id=st.class_id where st.id=pay.student_id and c.teacher_id=a.teacher_id for update of st;
 if not found then raise exception 'Tələbə tapılmadı'; end if;
 if pay.paid_on = p_date then return jsonb_build_object('saved',false); end if;
 update payments set paid_on=p_date where id=pay.id;
 insert into assistant_payment_log(teacher_id,actor_id,actor_name,student_id,student_name,payment_id,billing_month,amount,action,old_value,new_value)
  values(a.teacher_id,auth.uid(),a.display_name,s.id,s.full_name,pay.id,date_trunc('month',p_date)::date,pay.amount,'paid_on',pay.paid_on::text,p_date::text);
 return jsonb_build_object('saved',true);
end;
$$;

revoke all on function public.payment_assistant_ledger(date),public.payment_assistant_set_start(uuid,date),public.payment_assistant_set_paid_on(uuid,date) from public, anon;
grant execute on function public.payment_assistant_ledger(date),public.payment_assistant_set_start(uuid,date),public.payment_assistant_set_paid_on(uuid,date) to authenticated;
