const { chromium }=require('playwright');
const fs=require('fs'),path=require('path'),assert=require('node:assert/strict');
const ROOT=path.join(__dirname,'../..');
const month=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Baku',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date()).slice(0,7);
const prevM=(()=>{const [y,m]=month.split('-').map(Number);const d=new Date(y,m-2,1);return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}`;})();
const DB={classes:[],students:[],questions:[],tests:[],submissions:[],ai_usage:[],
 teacher_access:[{user_id:'u1',approved:true,is_admin:false}],
 payment_assistants:[{user_id:'helper',teacher_id:'u1',email:'qesem@example.test',display_name:'Qəşəm',active:true}],assistant_payment_log:[],
 assistant_students:[{id:'s1',name:'Əli <b>Həsənov</b>',parent_phone:'+994501234567',class_name:'Riyaziyyat',monthly_fee:200,pay_day:5,next_month:month+'-01',remaining:150,billing_start:prevM+'-10',payments:[{id:'p1',amount:250,paid_on:prevM+'-12',created_at:prevM+'-12T10:00:00Z'}],lessons:[{date:month+'-01',status:'came',topic:'Tənliklər'}]}]};
(async()=>{
 const b=await chromium.launch(),ctx=await b.newContext({viewport:{width:390,height:844}}),errors=[];
 await ctx.route('**/*',r=>{const u=new URL(r.request().url());
  if(u.hostname==='cdn.jsdelivr.net')return r.fulfill({contentType:'text/javascript',body:u.pathname.includes('supabase')?fs.readFileSync(path.join(ROOT,'tests/fixtures/mock-supabase.js')):''});
  if(u.hostname!=='app.test')return r.abort();
  if(u.pathname==='/api/config')return r.fulfill({json:{supabaseUrl:'x',supabaseAnonKey:'k',models:[]}});
  const f=path.join(ROOT,u.pathname==='/'?'index.html':u.pathname);
  return r.fulfill({contentType:f.endsWith('.js')?'text/javascript':f.endsWith('.css')?'text/css':'text/html',body:fs.readFileSync(f)});
 });
 const p=await ctx.newPage();p.on('pageerror',e=>errors.push(e.message));p.on('dialog',d=>d.accept());
 await p.goto('http://app.test/');
 await p.evaluate(d=>{localStorage.setItem('mockdb',JSON.stringify(d));localStorage.setItem('mocksession',JSON.stringify({access_token:'tok',user:{id:'helper',email:'qesem@example.test'}}));},DB);
 await p.reload();await p.waitForSelector('[data-assistant-pay]');
 assert.deepEqual(await p.locator('nav .item').allTextContents(),['Dərslər']);assert.equal(await p.locator('#assistantRows h2 b').count(),0);
 for(const hash of ['bank','settings','students','teachers']){await p.goto('http://app.test/#/'+hash);await p.waitForSelector('[data-assistant-pay]');assert.deepEqual(await p.locator('nav .item').allTextContents(),['Dərslər']);}
 await p.locator('summary:has-text("Davamiyyət")').click();assert.match(await p.locator('#assistantRows').innerText(),/Gəldi.*Tənliklər/);
 for(const width of [390,768]){await p.setViewportSize({width,height:900});assert.equal(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);}
 assert.equal(await p.locator('.parent-whatsapp').getAttribute('href'),'https://wa.me/994501234567');
 console.log('restricted routes and responsive lessons ok');
 // başlama tarixi və işarələnmə tarixi
 assert.equal(await p.locator('[data-pa-start]').inputValue(),prevM+'-10');
 const curLine=await p.locator('.pa-month').first().innerText();assert.match(curLine,/gözlənilir.*50\.00/);
 await p.locator('details:has([data-pa-paid]) summary').click();
 assert.equal(await p.locator('[data-pa-paid="p1"]').inputValue(),prevM+'-12');
 await p.locator('[data-pa-paid="p1"]').fill(prevM+'-14');await p.waitForSelector('text=Tarix yadda saxlandı.');
 await p.locator('[data-pa-start]').fill(prevM+'-01');await p.waitForFunction(v=>JSON.parse(localStorage.getItem('mockdb')).assistant_students[0].billing_start===v,prevM+'-01');
 await p.waitForSelector('text=Tarix yadda saxlandı.');
 const dlog=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')).assistant_payment_log);
 assert.deepEqual(dlog.map(l=>l.action+':'+l.old_value+'>'+l.new_value),['paid_on:'+prevM+'-12>'+prevM+'-14','start:'+prevM+'-10>'+prevM+'-01']);
 assert.equal(await p.locator('[data-pa-paid="p1"]').inputValue(),prevM+'-14');
 for(const width of [390,768]){await p.setViewportSize({width,height:900});assert.equal(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);}
 console.log('assistant dates: start and paid-on shown, edited and logged ok');
 await p.locator('[data-assistant-pay]').click();await p.waitForSelector('text=Ödəniş qeydə alındı.');assert.equal(await p.locator('[data-assistant-pay]').count(),0);
 const log=await p.evaluate(()=>JSON.parse(localStorage.getItem('mockdb')).assistant_payment_log);const marks=log.filter(l=>!l.action);assert.equal(marks.length,1);assert.equal(marks[0].actor_name,'Qəşəm');assert.equal(marks[0].amount,150);
 console.log('payment confirmed and audit saved ok');
 await p.evaluate(()=>localStorage.setItem('mocksession',JSON.stringify({access_token:'tok',user:{id:'u1',email:'saleh@example.test'}})));
 await p.goto('http://app.test/#/settings');await p.reload();await p.waitForSelector('#assistantGrant');
 assert.equal(await p.locator('#assistantGrant [name=name]').inputValue(),'Qəşəm');
 await p.locator('[data-toggle-assistant]').click();await p.waitForSelector('[data-toggle-assistant]:has-text("Aktivləşdir")');
 await p.evaluate(()=>localStorage.setItem('mocksession',JSON.stringify({access_token:'tok',user:{id:'helper',email:'qesem@example.test'}})));
 await p.reload();await p.waitForSelector('text=Giriş icazən bağlanıb.');assert.equal(await p.locator('[data-assistant-pay]').count(),0);
 console.log('owner revokes access and helper blocked ok');
 assert.deepEqual(errors,[]);console.log('NO ERRORS');await b.close();
})().catch(e=>{console.error('FAIL',e);process.exit(1);});
