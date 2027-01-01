import assert from 'node:assert/strict';
const maps=()=>{const m=new Map();return {getItem:k=>m.get(k)??null,setItem:(k,v)=>m.set(k,v),removeItem:k=>m.delete(k)}};
const localStorage=maps(),sessionStorage=maps(),document={addEventListener(){}},window={addEventListener(){}};
const elements=new Map(),$=s=>{if(!elements.has(s))elements.set(s,{hidden:false,textContent:'',innerHTML:''});return elements.get(s)};
let view='home',db={tests:[],results:[]};
const render=()=>{},toast=()=>{},load=()=>({tests:[{id:'guest'}],results:[]}),confirm=()=>true;
const calls=[];let remote=null,profile={id:'user-1',display_name:'Test',role:'student'};
async function fetch(url,opts={}){
 const path=url.split('.supabase.co')[1],body=opts.body?JSON.parse(opts.body):null;
 calls.push({path,method:opts.method,body,headers:opts.headers});
 let data,status=200;
 if(path==='/auth/v1/user'){data={id:'user-1',email:'test@example.test',user_metadata:{}}}
 else if(path.startsWith('/rest/v1/testbek_profiles')){data=[profile]}
 else if(path.startsWith('/rest/v1/testbek_workspaces')){
  if(opts.method==='POST'){remote={...body};data=[remote]}
  else if(opts.method==='PATCH'){if(path.includes('revision=eq.'+remote.revision)){remote={...remote,...body};data=[remote]}else data=[]}
  else data=remote?[remote]:[];
 }else if(path==='/auth/v1/token?grant_type=refresh_token'){data={access_token:'new',refresh_token:'refresh',expires_in:3600}}
 else {status=404;data={message:'not found'}}
 return {ok:status<400,status,json:async()=>data};
}
/* Testbek authentication: fixed project, publishable API key only. */
const TB_URL="https://eoqbmpskdyybohitsyfr.supabase.co", TB_KEY="sb_publishable_FJy1NAOrHoZTbOycXWXKkw_ZVUhZBz3";
const SESSION_KEY='testbek.auth.v2', EMPTY=()=>({tests:[],results:[]});
let identity=null, authSession=null, authMode='login', authBusy=false, rememberSession=true, cloudRev=0, dirty=false, syncBusy=false, syncAgain=false, syncConflict=false, syncStatus='Mahalliy rejim', authEpoch=0;
let remoteConflict=null, refreshPromise=null;
function safeRead(key,defaultValue,storage=localStorage){try{return JSON.parse(storage.getItem(key))??defaultValue}catch{return defaultValue}}
function storeToken(s){try{localStorage.removeItem(SESSION_KEY);sessionStorage.removeItem(SESSION_KEY);if(s)(rememberSession?localStorage:sessionStorage).setItem(SESSION_KEY,JSON.stringify(s))}catch{}}
function storedToken(){let s=safeRead(SESSION_KEY,null,sessionStorage);rememberSession=!s;return s||safeRead(SESSION_KEY,null)}
function authHint(s){const box=$('#auth-message');if(box)box.textContent=s}
function networkError(e){return e instanceof TypeError||e.name==='TimeoutError'||e.name==='AbortError'}
async function api(path,{method='GET',body,token,prefer}={}){
 let headers={apikey:TB_KEY,'Content-Type':'application/json'};
 if(token)headers.Authorization='Bearer '+token;
 if(prefer)headers.Prefer=prefer;
 let r=await fetch(TB_URL+path,{method,headers,body:body===undefined?undefined:JSON.stringify(body),cache:'no-store',signal:AbortSignal.timeout(20000)});
 let data;try{data=await r.json()}catch{data=null}
 if(!r.ok){let e=Error(data?.msg||data?.message||data?.error_description||data?.error||'Server xatosi ('+r.status+')');e.status=r.status;throw e}return data;
}
function saveSession(s){if(!s?.access_token||!s?.refresh_token)throw Error('Kirish sessiyasi olinmadi.');authSession={access_token:s.access_token,refresh_token:s.refresh_token,expires_at:s.expires_at||Math.floor(Date.now()/1000)+(s.expires_in||3600)};storeToken(authSession)}
async function token(){if(!authSession)throw Error('Akkauntga kiring.');if(authSession.expires_at>Date.now()/1000+90)return authSession.access_token;
 if(!refreshPromise){let epoch=authEpoch,refresh=authSession.refresh_token;refreshPromise=api('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:{refresh_token:refresh}}).then(s=>{if(epoch!==authEpoch)throw Error('Sessiya o‘zgardi.');saveSession(s);return authSession.access_token}).finally(()=>refreshPromise=null)}
 return refreshPromise;
}
async function rest(path,options={}){return api('/rest/v1/'+path,{...options,token:await token()})}
function cached(uid){return safeRead('testbek.workspace.'+uid,{data:EMPTY(),rev:0,dirty:false})}
function persistCloud(){if(!identity)return;localStorage.setItem('testbek.workspace.'+identity.id,JSON.stringify({data:db,rev:cloudRev,dirty}))}
function updateBadge(){let e=$('#account-state');if(e)e.textContent=identity?identity.name+' · '+syncStatus:'Mehmon · mahalliy'}
function showAuth(mode='login',message=''){authMode=mode;$('#auth-overlay').hidden=false;$('.shell').hidden=true;drawAuth(message)}
function drawAuth(message=''){
 const reset=authMode==='recover', signup=authMode==='signup', finish=authMode==='newpass';
 $('#auth-panel').innerHTML='<div class="auth-mark">T<span>✓</span></div><h1>Testbek</h1><p class="auth-sub">'+(signup?'Yangi Bek akkauntini yarating':reset?'Parolni tiklash':finish?'Yangi parolni belgilang':'Akkauntingizga kiring')+'</p><form id="auth-form">'+
 (signup?'<label>Ism-familiya<input class="input" id="auth-name" autocomplete="name" required maxlength="80" placeholder="Ismingiz"></label>':'')+
 (!finish?'<label>Elektron pochta<input class="input" id="auth-email" type="email" autocomplete="email" required placeholder="email@example.com"></label>':'')+
 (!reset?'<label>Parol<div class="password-field"><input class="input" id="auth-password" type="password" autocomplete="'+(signup||finish?'new-password':'current-password')+'" required '+(signup||finish?'minlength="8"':'')+' placeholder="Parolingiz"><button type="button" id="auth-show" class="icon-btn" aria-label="Parolni ko‘rsatish">◉</button></div></label>':'')+
 (finish?'<label>Tiklash xatidagi havola<input class="input" id="recovery-link" required type="url" placeholder="https://..."></label>':'')+
 (!reset&&!finish&&!signup?'<label class="checkbox"><input id="auth-remember" type="checkbox" checked> Akkauntni eslab qolish</label>':'')+
 '<button class="btn auth-primary" type="submit">'+(signup?'Ro‘yxatdan o‘tish':reset?'Tiklash xatini yuborish':finish?'Parolni yangilash':'Kirish')+'</button></form><p id="auth-message" class="auth-message" role="status">'+esc(message)+'</p>'+
 '<div class="auth-links">'+(authMode==='login'?'<button data-auth="signup">Ro‘yxatdan o‘tish</button><button data-auth="recover">Parolni unutdingizmi?</button>':'<button data-auth="login">Kirishga qaytish</button>')+(reset?'<button data-auth="newpass">Tiklash xati keldi</button>':'')+'</div><button data-auth="guest" class="btn secondary auth-primary">Mehmon sifatida, oflayn ishlash</button><p class="auth-foot">Testlar va natijalar shaxsiy akkauntingizda himoyalanadi. Mehmon rejimidagi ma’lumotlar faqat shu qurilmada qoladi.</p>';
 let eye=$('#auth-show');if(eye)eye.onclick=()=>{let p=$('#auth-password');p.type=p.type==='password'?'text':'password'};
 $('#auth-form').onsubmit=submitAuth;
}
async function submitAuth(e){
 e.preventDefault();if(authBusy)return;authBusy=true;const submit=e.target.querySelector('[type=submit]');submit.disabled=true;authHint('So‘rov yuborilmoqda…');
 try{
  let email=$('#auth-email')?.value.trim().toLowerCase(),password=$('#auth-password')?.value;
  if(authMode==='signup'){let name=$('#auth-name').value.trim();if(!name||password.length<8)throw Error('Ism va kamida 8 belgili parol kiriting.');rememberSession=true;let r=await api('/auth/v1/signup',{method:'POST',body:{email,password,data:{display_name:name}}});if(r.access_token){saveSession(r);await enterAccount()}else showAuth('login','Ro‘yxatdan o‘tish so‘rovi qabul qilindi. Elektron pochtangizdagi tasdiqlash havolasini bosing, keyin bu yerga qaytib kiring.');return}
  if(authMode==='recover'){await api('/auth/v1/recover',{method:'POST',body:{email}});showAuth('newpass','Xat yuborilgan bo‘lsa, undagi tiklash havolasini ochmasdan nusxalang va shu yerga joylang.');return}
  if(authMode==='newpass'){if(password.length<8)throw Error('Kamida 8 belgili parol kerak.');let u=new URL($('#recovery-link').value);if(u.origin!==TB_URL||u.pathname!=='/auth/v1/verify'||u.searchParams.get('type')!=='recovery'||!u.searchParams.get('token'))throw Error('Faqat Testbek Supabase’dan kelgan asl tiklash havolasi kerak.');let s=await api('/auth/v1/verify',{method:'POST',body:{type:'recovery',token_hash:u.searchParams.get('token')}});await api('/auth/v1/user',{method:'PUT',token:s.access_token,body:{password}});try{await api('/auth/v1/logout',{method:'POST',token:s.access_token})}catch{};showAuth('login','Parol yangilandi. Endi yangi parol bilan kiring.');return}
  rememberSession=$('#auth-remember').checked;let s=await api('/auth/v1/token?grant_type=password',{method:'POST',body:{email,password}});saveSession(s);await enterAccount();
 }catch(err){authHint(networkError(err)?'Internet yoki Supabase bilan aloqa yo‘q. Qayta urinib ko‘ring.':err.message);if(!identity){authSession=null;storeToken(null)}}finally{authBusy=false;submit.disabled=false}
}
async function enterAccount(){
 let user=await api('/auth/v1/user',{token:await token()}), uid=user.id;if(!uid)throw Error('Foydalanuvchi tasdiqlanmadi.');
 let profiles=await rest('testbek_profiles?select=id,display_name,role&id=eq.'+encodeURIComponent(uid));
 let profile=profiles[0];
 if(!profile){let display=String(user.user_metadata?.display_name||user.email?.split('@')[0]||'Foydalanuvchi').trim().slice(0,80)||'Foydalanuvchi';try{[profile]=await rest('testbek_profiles',{method:'POST',body:{id:uid,display_name:display},prefer:'return=representation'})}catch(e){if(e.status!==409)throw e;[profile]=await rest('testbek_profiles?select=id,display_name,role&id=eq.'+encodeURIComponent(uid))}}
 let remote=(await rest('testbek_workspaces?select=data,revision,owner_id&owner_id=eq.'+encodeURIComponent(uid)))[0];
 let cache=cached(uid);identity={id:uid,email:user.email,name:profile.display_name,role:profile.role};
 cloudRev=remote?.revision||0;syncConflict=false;remoteConflict=null;
 if(cache.dirty){db=cache.data;dirty=true;if(cache.rev!==cloudRev){syncConflict=true;remoteConflict=remote||null;cloudRev=cache.rev}}
 else{db=remote?.data||EMPTY();dirty=false}
 syncStatus=syncConflict?'Sinxronizatsiya to‘qnashuvi':dirty?'Sinxronlanmoqda':'Bulutga ulangan';
 try{persistCloud()}catch{}
 $('#auth-overlay').hidden=true;$('.shell').hidden=false;view='home';render();updateBadge();if(dirty&&!syncConflict)syncWorkspace()
}
function guestMode(){authEpoch++;authSession=null;storeToken(null);identity=null;cloudRev=0;dirty=false;syncConflict=false;remoteConflict=null;db=load();view='home';syncStatus='Mahalliy rejim';$('#auth-overlay').hidden=true;$('.shell').hidden=false;render();updateBadge()}
async function syncWorkspace(){
 if(!identity||!dirty||syncConflict)return;if(syncBusy){syncAgain=true;return}syncBusy=true;let uid=identity.id,epoch=authEpoch,snapshot=JSON.stringify(db);
 try{let stored;if(cloudRev===0){try{stored=await rest('testbek_workspaces',{method:'POST',body:{owner_id:uid,data:JSON.parse(snapshot),revision:1},prefer:'return=representation'})}catch(e){if(e.status===409)stored=[];else throw e}}
 else stored=await rest('testbek_workspaces?owner_id=eq.'+encodeURIComponent(uid)+'&revision=eq.'+cloudRev,{method:'PATCH',body:{data:JSON.parse(snapshot),revision:cloudRev+1,updated_at:new Date().toISOString()},prefer:'return=representation'});
 if(epoch!==authEpoch||identity?.id!==uid)return;
 if(!stored?.length){syncConflict=true;remoteConflict=(await rest('testbek_workspaces?select=data,revision&owner_id=eq.'+encodeURIComponent(uid)))[0];syncStatus='To‘qnashuv — Profilga kiring';toast('Bulutdagi ma’lumot o‘zgargan. Profil orqali sinxronizatsiyani hal qiling.');return}
 cloudRev=stored[0].revision;dirty=JSON.stringify(db)!==snapshot;syncStatus=dirty?'Sinxronlanmoqda':'Sinxronlandi';persistCloud();
 }catch(e){if(epoch===authEpoch){syncStatus='Mahalliy saqlandi — qayta sinxronlang';if(e.status===401||e.status===403)syncStatus='Sessiyani tekshiring';try{persistCloud()}catch{}}}finally{syncBusy=false;updateBadge();let again=syncAgain;syncAgain=false;if(again&&!syncConflict&&identity&&dirty)setTimeout(syncWorkspace,250)}
}
async function pullWorkspace(){
 if(!identity)return;if(dirty){await syncWorkspace();return}
 try{let row=(await rest('testbek_workspaces?select=data,revision&owner_id=eq.'+encodeURIComponent(identity.id)))[0];if(!row){syncStatus='Bulutga ulangan';updateBadge();return}db=row.data;cloudRev=row.revision;persistCloud();syncStatus='Sinxronlandi';render();updateBadge();toast('Bulutdan yangilandi.')}catch(e){toast('Bulutdan yuklab bo‘lmadi.')}
}
async function resolveConflict(keepLocal){
 if(!identity||!syncConflict)return;
 if(!confirm(keepLocal?'Mahalliy testlarni bulutga yozasizmi? Bulutdagi oldingi nusxa almashtiriladi.':'Bulut nusxasi mahalliy akkaunt nusxasini almashtiradi. Avval zaxira oling. Davom etasizmi?'))return;
 if(keepLocal){cloudRev=remoteConflict?.revision||0;dirty=true;syncConflict=false;persistCloud();await syncWorkspace()}
 else{db=remoteConflict?.data||EMPTY();cloudRev=remoteConflict?.revision||0;dirty=false;syncConflict=false;persistCloud();syncStatus='Bulutdan tiklandi';render();updateBadge()}
}
function mergeGuest(){let old=load();if(!old.tests.length&&!old.results.length){toast('Mehmon rejimida saqlangan testlar yo‘q.');return}if(!confirm('Mehmon rejimidagi test va natijalarni shu akkauntingizga nusxalaysizmi?'))return;let ts=new Set(db.tests.map(t=>t.id)),rs=new Set(db.results.map(r=>r.id));db.tests.push(...old.tests.filter(t=>!ts.has(t.id)));db.results.push(...old.results.filter(r=>!rs.has(r.id)));save();render();toast('Eski ma’lumotlar akkauntga nusxalandi.')}
async function signOut(){
 if(dirty&&identity){await syncWorkspace();if(dirty&&!confirm('Sinxronlanmagan ma’lumot shu kompyuterda qoladi. Akkauntdan chiqasizmi?'))return}
 try{if(authSession)await api('/auth/v1/logout',{method:'POST',token:await token()})}catch{}
 guestMode();showAuth();
}
function profilePage(){
 if(!identity)return head('Profil','Mehmon rejimi')+'<section class="card"><p>Testlaringiz bu qurilmada saqlanadi. Akkauntga kirib, bulutda saqlashni yoqing.</p>'+button('Akkauntga kirish','authOpen')+'</section>';
 const role={student:'O‘quvchi',teacher:'O‘qituvchi',admin:'Administrator'}[identity.role]||'O‘quvchi';
 return head('Profil','Akkaunt va bulut sinxronizatsiyasi',button('Chiqish','authOut','secondary'))+'<section class="card"><h2>'+esc(identity.name)+'</h2><p>'+esc(identity.email)+'</p><span class="pill">'+role+'</span><div class="section field"><label>Ism-familiya</label><input class="input" id="profile-name" maxlength="80" value="'+esc(identity.name)+'"></div>'+button('Profilni saqlash','profileSave')+'</section><section class="card section"><h2>Bulutdagi ma’lumotlar</h2><p>'+esc(syncStatus)+'</p><div class="controls">'+button('Sinxronlash','syncNow')+button('Mehmon testlarini import qilish','mergeGuest','secondary')+button('Zaxirani yuklab olish','backup','secondary')+'</div>'+(syncConflict?'<div class="note">Ikki qurilmada ma’lumot o‘zgargan. Avval zaxira saqlang.</div><div class="controls">'+button('Mahalliy nusxani bulutga yozish','keepLocal','secondary')+button('Bulut nusxasini olish','keepRemote','secondary')+'</div>':'')+'</section>';
}
async function profileSave(){let name=$('#profile-name').value.trim();if(!name||name.length>80){toast('Ismni 1–80 belgida kiriting.');return}try{let rows=await rest('testbek_profiles?id=eq.'+encodeURIComponent(identity.id),{method:'PATCH',body:{display_name:name},prefer:'return=representation'});identity.name=rows[0].display_name;render();updateBadge();toast('Profil saqlandi.')}catch(e){toast('Profil saqlanmadi: '+e.message)}}
document.addEventListener('click',e=>{let b=e.target.closest('[data-auth]');if(!b)return;let m=b.dataset.auth;if(authBusy)return;if(m==='guest')guestMode();else showAuth(m)});
window.addEventListener('online',()=>{if(identity&&dirty)syncWorkspace()});
async function startAuth(){showAuth();let prior=storedToken();if(prior){authSession=prior;authHint('Sessiya tekshirilmoqda…');try{await enterAccount()}catch(e){if(networkError(e)){authSession=null;authHint('Internetga ulaning yoki mehmon rejimidan foydalaning.')}else{authSession=null;storeToken(null);authHint('Qayta kiring.')}}}}
saveSession({access_token:'access',refresh_token:'refresh',expires_in:3600});
await enterAccount();
assert.equal(identity.id,'user-1');assert.deepEqual(db,EMPTY());assert.equal(cloudRev,0);
db.tests.push({id:'one'});dirty=true;await syncWorkspace();
assert.equal(cloudRev,1);assert.equal(dirty,false);assert.equal(remote.data.tests[0].id,'one');
db.results.push({id:'two'});dirty=true;await syncWorkspace();
assert.equal(cloudRev,2);assert.equal(remote.data.results[0].id,'two');
remote.revision=3;db.tests.push({id:'three'});dirty=true;persistCloud();await syncWorkspace();
assert.equal(syncConflict,true);assert.equal(dirty,true);assert.equal(cached('user-1').data.tests.length,2);
await resolveConflict(false);assert.equal(syncConflict,false);assert.equal(db.tests.length,1);assert.equal(cloudRev,3);
assert.ok(calls.filter(c=>c.path.startsWith('/rest/v1/')).every(c=>c.headers.Authorization.startsWith('Bearer ')));
guestMode();assert.equal(identity,null);assert.equal(db.tests[0].id,'guest');assert.equal(localStorage.getItem(SESSION_KEY),null);
console.log('PASS: mock account restore, per-account cloud snapshot insert/update, conflict detection, guest isolation and logout.');
