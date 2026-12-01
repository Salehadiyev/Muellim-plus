import { parentWhatsApp } from './parent-contact.js';
import { payTableHtml, downloadPayTablePdf } from './pay-table.js';
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const today=()=>new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Baku',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
const money=n=>`${Number(n||0).toFixed(2)} ₼`;
const isoDay=v=>/^\d{4}-\d{2}-\d{2}$/.test(v||'');
const nextYm=ym=>{const [y,m]=ym.split('-').map(Number);const d=new Date(y,m,1);return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}`;};
// Aylar: ödənişlər köhnə aydan başlayaraq bağlanır; tam ödənilən ay üçün onu tamamlayan ödəniş (tarixi = işarələnmə tarixi)
export function assistantMonths(s,month){
  const fee=Number(s.monthly_fee||0);if(!(fee>0))return [];
  const cur=today().slice(0,7),start=String(s.billing_start||'').slice(0,7)||cur,last=month>cur?month:cur,out=[];
  for(let m=start;m<=last&&out.length<120;m=nextYm(m))out.push({ym:m,paid:0,pay:null});
  const ps=(s.payments||[]).slice().sort((a,b)=>String(a.paid_on).localeCompare(String(b.paid_on))||String(a.created_at||'').localeCompare(String(b.created_at||'')));
  let cum=0,i=0;
  ps.forEach(p=>{cum+=Number(p.amount||0);while(i<out.length&&cum>=(i+1)*fee-0.004){out[i].pay=p;i++;}});
  const total=ps.reduce((a,p)=>a+Number(p.amount||0),0);
  const day=Number(s.pay_day)||Number(String(s.billing_start||'').slice(8,10))||1,t=today();
  out.forEach((m,k)=>{m.paid=Math.min(fee,Math.max(0,total-k*fee));m.full=!!m.pay;
    const [y,mm]=m.ym.split('-').map(Number);m.due=`${m.ym}-${String(Math.min(day,new Date(y,mm,0).getDate())).padStart(2,'0')}`;m.overdue=!m.full&&m.due<=t;});
  return out;
}
const monthLine=(m,fee)=>m.full?`<span class="pchip hi">✓ ${esc(m.ym)} ödənilib</span> <label class="pa-paid">📅<input type="date" value="${esc(String(m.pay.paid_on).slice(0,10))}" max="${today()}" data-pa-paid="${esc(m.pay.id)}" aria-label="${esc(m.ym)}: işarələnmə tarixi"></label>`
  :`<span class="pchip mid">${esc(m.ym)} · gözlənilir${m.paid>0?` (${money(m.paid)} / ${money(fee)})`:''}</span>`;
export async function paymentAssistantView(root,sb,access){
  root.innerHTML=`<div class="shell"><nav class="nav" aria-label="Əsas menyu"><span class="brand">Math Saleh Hoca</span><a class="item active" href="#/lessons">Dərslər</a><div class="spacer"></div><div class="who"><span>${esc(access.name)}</span><button class="btn" id="assistantLogout">Çıxış</button></div></nav><main class="main"><h1>Dərslər · ${esc(access.name)}</h1><p class="muted">Aylıq ödənişləri qeyd et. Davamiyyət yalnız baxış üçündür.</p><div id="assistantContent"></div></main></div>`;
  root.querySelector('#assistantLogout').onclick=()=>sb.auth.signOut();
  const host=root.querySelector('#assistantContent');
  if(!access.active){host.innerHTML='<p class="notice" role="alert">Giriş icazən bağlanıb. Müəllimlə əlaqə saxla.</p>';return;}
  let month=today().slice(0,7),filter='',mode='list',group='';
  async function draw(){
    host.innerHTML='<p role="status">Yüklənir…</p>';
    const {data,error}=await sb.rpc('payment_assistant_ledger',{p_month:month+'-01'});
    if(!host.isConnected)return;
    if(error){host.innerHTML=`<p class="notice" role="alert">${esc(error.message||'Giriş icazəsi yoxdur')}</p>`;return;}
    const students=data?.students||[];
    const tabs=`<div class="ls-tabs pa-tabs" role="group" aria-label="Bölmələr"><button class="btn" data-pa-mode="list" aria-pressed="${mode==='list'}">Ödənişlər <span>Tələbələr və ödəniş qeydi</span></button><button class="btn" data-pa-mode="table" aria-pressed="${mode==='table'}">Cədvəl <span>Kim hansı ay nə qədər ödəyib</span></button></div>`;
    if(mode==='table'){
      const groups=[...new Set(students.map(s=>s.class_name||'Qrupsuz'))].sort((a,b)=>a.localeCompare(b,'az',{numeric:true}));
      if(group&&!groups.includes(group))group='';
      const has=students.some(s=>'billing_start' in s)||!students.length;
      const list=students.filter(s=>!group||(s.class_name||'Qrupsuz')===group);
      const rowsT=list.map(s=>{const ms=assistantMonths(s,month),fee=Number(s.monthly_fee||0),paid=(s.payments||[]).reduce((a,p)=>a+Number(p.amount||0),0);
        return {id:s.id,name:s.name,group:s.class_name||'Qrupsuz',fee,paid,balance:ms.filter(m=>m.due<=today()).length*fee-paid,months:ms};});
      host.innerHTML=`${tabs}<div class="card stack"><div class="row between" style="flex-wrap:wrap;gap:8px"><label class="field">Son ay<input id="assistantMonth" type="month" value="${esc(month)}" min="2000-01" max="2100-01"></label>${groups.length>1?`<label class="field">Qrup<select id="assistantGroup"><option value="">Bütün qruplar</option>${groups.map(g=>`<option ${g===group?'selected':''}>${esc(g)}</option>`).join('')}</select></label>`:''}</div><p id="assistantNotice" role="status"></p></div>
        ${!has?'<p class="notice">Cədvəl üçün müəllim bazanı yeniləməlidir (023_assistant_dates.sql).</p>':list.length?`<div class="ls-section-title"><h2>Ödəniş cədvəli</h2><button type="button" class="btn small primary" id="ptPdf">⬇ PDF kimi yüklə</button></div>${payTableHtml(rowsT,month,{curYm:today().slice(0,7)})}`:'<p class="empty">Tələbə tapılmadı.</p>'}`;
      host.querySelectorAll('[data-pa-mode]').forEach(b=>b.onclick=()=>{mode=b.dataset.paMode;draw();});
      host.querySelector('#assistantMonth').onchange=e=>{if(/^\d{4}-\d{2}$/.test(e.target.value)){month=e.target.value;draw();}};
      const gs=host.querySelector('#assistantGroup');if(gs)gs.onchange=e=>{group=e.target.value;draw();};
      const pdfBtn=host.querySelector('#ptPdf');
      if(pdfBtn)pdfBtn.onclick=async()=>{pdfBtn.disabled=true;const n=host.querySelector('#assistantNotice');
        try{await downloadPayTablePdf(group);if(n)n.textContent='PDF hazırdır.';}catch(err){if(n)n.textContent=err.message||'PDF hazırlanmadı';}finally{pdfBtn.disabled=false;}};
      return;
    }
    host.innerHTML=`${tabs}<div class="card stack"><label class="field">Dərslərin ayı<input id="assistantMonth" type="month" value="${esc(month)}" min="2000-01" max="2100-01"></label><label class="field">Tələbəni axtar<input id="assistantSearch" type="search" value="${esc(filter)}" placeholder="Ad və ya qrup"></label><p class="small muted">Ödənişlər əvvəlki aylardan başlayaraq bağlanır. Yalnız həqiqətən qəbul edilmiş məbləği təsdiqlə.</p><p id="assistantNotice" role="status"></p></div><div id="assistantRows"></div>`;
    const rows=()=>{host.querySelector('#assistantRows').innerHTML=students.filter(s=>(s.name+' '+s.class_name).toLocaleLowerCase('az').includes(filter.toLocaleLowerCase('az'))).map(s=>{
      const canPay=Number(s.monthly_fee)>0&&s.next_month?.slice(0,7)<=today().slice(0,7);
      const hasDates='billing_start' in s,ms=hasDates?assistantMonths(s,month):[],sel=ms.find(m=>m.ym===month);
      const dates=hasDates?`<label class="field pa-start">Başlama tarixi<input type="date" value="${esc(String(s.billing_start||'').slice(0,10))}" data-pa-start="${esc(s.id)}" aria-label="${esc(s.name)}: başlama tarixi"></label>${sel?`<p class="pa-month">${monthLine(sel,s.monthly_fee)}</p>`:''}${ms.length?`<details><summary>Aylar və işarələnmə tarixləri</summary><div class="stack">${ms.slice().reverse().map(m=>`<p class="pa-month">${monthLine(m,s.monthly_fee)}</p>`).join('')}</div></details>`:''}`:'';
      return `<section class="card stack" data-pa-row="${esc(s.id)}"><div class="row between"><div><h2>${esc(s.name)}</h2>${parentWhatsApp(s.parent_phone)}<p class="muted">${esc(s.class_name)}</p></div><span>Aylıq: ${money(s.monthly_fee)}${s.pay_day?` · ayın ${esc(s.pay_day)}-i`:''}</span></div><p>${canPay?`${esc(s.next_month.slice(0,7))} üçün qalan: <strong>${money(s.remaining)}</strong>`:Number(s.monthly_fee)>0?'✓ Cari aya qədər ödənilib':'Aylıq məbləği müəllim təyin etməlidir.'}</p>${dates}${canPay?`<button class="btn primary" data-assistant-pay="${esc(s.id)}">${esc(s.next_month.slice(0,7))} — ödənilib işarələ</button>`:''}<details><summary>Davamiyyət · ${esc(month)}</summary>${(s.lessons||[]).length?`<ul>${s.lessons.map(l=>`<li>${esc(l.date)} · ${l.status==='came'?'Gəldi':'Gəlmədi'}${l.topic?' · '+esc(l.topic):''}</li>`).join('')}</ul>`:'<p>Bu ay dərs qeydi yoxdur.</p>'}</details></section>`;
    }).join('')||'<p class="empty">Tələbə tapılmadı.</p>';
    host.querySelectorAll('[data-assistant-pay]').forEach(btn=>btn.onclick=async()=>{
      const s=students.find(x=>x.id===btn.dataset.assistantPay);
      if(!confirm(`${s.name}: ${s.next_month.slice(0,7)} üçün ${money(s.remaining)} qəbul edilib?`))return;
      btn.disabled=true;
      const {error}=await sb.rpc('payment_assistant_mark',{p_student:s.id,p_month:s.next_month,p_expected_amount:Number(s.remaining)});
      if(!host.isConnected)return;
      if(error){host.querySelector('#assistantNotice').textContent=error.message;btn.disabled=false;return;}
      await draw();if(host.isConnected&&host.querySelector('#assistantNotice'))host.querySelector('#assistantNotice').textContent='Ödəniş qeydə alındı.';
    });
    const notice=t=>{const n=host.querySelector('#assistantNotice');if(n)n.textContent=t;};
    const change=async(inp,fn,args,ask,old)=>{
      if(!isoDay(inp.value)){inp.value=old;return;}
      if(!confirm(ask)){inp.value=old;return;}
      inp.disabled=true;
      const {error}=await sb.rpc(fn,args);
      if(!host.isConnected)return;
      if(error){inp.value=old;inp.disabled=false;notice(error.message||'Tarix dəyişmədi');return;}
      await draw();notice('Tarix yadda saxlandı.');
    };
    host.querySelectorAll('[data-pa-start]').forEach(inp=>inp.onchange=()=>{const s=students.find(x=>x.id===inp.dataset.paStart);
      change(inp,'payment_assistant_set_start',{p_student:s.id,p_date:inp.value},`${s.name}: başlama tarixi ${inp.value} olsun?`,String(s.billing_start||'').slice(0,10));});
    host.querySelectorAll('[data-pa-paid]').forEach(inp=>inp.onchange=()=>{const s=students.find(x=>(x.payments||[]).some(p=>p.id===inp.dataset.paPaid)),p=s.payments.find(x=>x.id===inp.dataset.paPaid);
      change(inp,'payment_assistant_set_paid_on',{p_payment:p.id,p_date:inp.value},`${s.name}: ${money(p.amount)} ödənişin tarixi ${inp.value} olsun?`,String(p.paid_on).slice(0,10));});
    };rows();
    host.querySelectorAll('[data-pa-mode]').forEach(b=>b.onclick=()=>{mode=b.dataset.paMode;draw();});
    host.querySelector('#assistantSearch').oninput=e=>{filter=e.target.value;rows();};
    host.querySelector('#assistantMonth').onchange=e=>{if(/^\d{4}-\d{2}$/.test(e.target.value)){month=e.target.value;draw();}};
  }
  await draw();
}

export async function paymentAssistantSettings(host,sb){
  if(!host)return;
  const {data,error}=await sb.from('payment_assistants').select('user_id,email,display_name,active').order('created_at');
  if(!host.isConnected)return;
  if(error){host.innerHTML='<h2>Qəşəm üçün məhdud giriş</h2><p class="notice">Aktivləşdirmək üçün bazada 021_payment_assistant.sql yeniləməsi lazımdır.</p>';return;}
  const logs=await sb.from('assistant_payment_log').select('*').order('created_at',{ascending:false}).limit(20);
  if(!host.isConnected)return;
  host.innerHTML=`<h2>Qəşəm üçün məhdud giriş</h2><p class="muted small">Ayrıca hesab yalnız dərsləri görür və ödənişləri işarələyir. Hesabı əvvəl Supabase → Authentication → Users bölməsində yaradın; müəllim kimi təsdiqləməyin.</p><form id="assistantGrant" class="stack"><label class="field">Ad<input name="name" value="Qəşəm" required maxlength="80"></label><label class="field">Hesabın e-poçtu<input name="email" type="email" required autocomplete="off"></label><button class="btn primary">Giriş ver</button></form><p id="assistantSettingNotice" role="status"></p><div>${(data||[]).map((a,i)=>`<div class="row between"><span>${esc(a.display_name)} · ${esc(a.email)} · ${a.active?'Aktiv':'Bağlı'}</span><button type="button" class="btn" data-toggle-assistant="${i}">${a.active?'Girişi bağla':'Aktivləşdir'}</button></div>`).join('')}</div><details><summary>Son ödəniş qeydləri</summary>${logs.error?'<p>Tarixçə yüklənmədi.</p>':(logs.data||[]).map(l=>`<p>${esc(l.actor_name)} · ${esc(l.student_name)} · ${l.action==='start'?`başlama tarixi: ${esc(l.old_value||'—')} → ${esc(l.new_value)}`:l.action==='paid_on'?`${money(l.amount)} ödənişin tarixi: ${esc(l.old_value)} → ${esc(l.new_value)}`:`${esc(String(l.billing_month).slice(0,7))} · ${money(l.amount)}`} · ${esc(new Date(l.created_at).toLocaleString('az-AZ',{timeZone:'Asia/Baku'}))}</p>`).join('')||'<p>Hələ qeyd yoxdur.</p>'}</details>`;
  async function save(button,args,fn='set_payment_assistant'){button.disabled=true;const {error}=await sb.rpc(fn,args);if(!host.isConnected)return;if(error){host.querySelector('#assistantSettingNotice').textContent=error.message;button.disabled=false;}else await paymentAssistantSettings(host,sb);}
  host.querySelector('form').onsubmit=e=>{e.preventDefault();const f=new FormData(e.target);save(e.target.querySelector('button'),{p_email:f.get('email').trim(),p_name:f.get('name').trim(),p_active:true});};
  host.querySelectorAll('[data-toggle-assistant]').forEach(b=>b.onclick=()=>{const a=data[Number(b.dataset.toggleAssistant)];save(b,{p_user:a.user_id,p_active:!a.active},'toggle_payment_assistant');});
}
