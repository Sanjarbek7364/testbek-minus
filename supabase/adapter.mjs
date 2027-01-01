// Optional integration library. Not connected to the local UI in v1.
// The caller must supply a Supabase Auth user access token, never a service-role key.
export function createSupabaseAdapter({url,publishableKey,accessToken}){
  if(!url||!publishableKey||!accessToken)throw Error('Supabase configuration and authenticated session required');
  const base=new URL(url);if(base.protocol!=='https:')throw Error('HTTPS required');
  async function request(table,{method='GET',body,query='',prefer}={}){
    const response=await fetch(new URL('/rest/v1/'+table+query,base),{method,headers:{apikey:publishableKey,Authorization:'Bearer '+accessToken,'Content-Type':'application/json',...(prefer?{Prefer:prefer}:{})},...(body?{body:JSON.stringify(body)}:{})});
    if(!response.ok)throw Error('Supabase request failed: '+response.status);
    return response.status===204?null:await response.json();
  }
  return {
    listTests:()=>request('testbek_tests',{query:'?select=*'}),
    listAttempts:()=>request('testbek_attempts',{query:'?select=*'}),
    upsertTest:t=>request('testbek_tests',{method:'POST',query:'?on_conflict=id',prefer:'resolution=merge-duplicates,return=representation',body:{id:t.id,title:t.title,questions:t.questions,minutes:t.minutes,shuffle_options:t.shuffleOptions,shuffle_questions:t.shuffleQuestions,updated_at:new Date().toISOString()}}),
    addAttempt:r=>request('testbek_attempts',{method:'POST',prefer:'return=representation',body:{id:r.id,test_id:r.testId,payload:r}}),
    deleteTest:id=>request('testbek_tests',{method:'DELETE',query:'?id=eq.'+encodeURIComponent(id)})
  }
}
