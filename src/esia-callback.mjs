import {timingSafeEqual} from 'node:crypto';
import {callbackUrl,callbackLaunch,callbackExpired,launchGosuslugiError} from './max-callback.ts';
import {exclusive} from './security.mjs';

export async function cancelEsiaWait(s,save){return exclusive(s,'callbackBusy',async()=>{
  const state=s.record.esiaState,expires=s.record.esiaExpiresAt;delete s.record.esiaState;delete s.record.esiaExpiresAt;
  try{await save();}catch(e){if(state!==undefined)s.record.esiaState=state;if(expires!==undefined)s.record.esiaExpiresAt=expires;throw e;}
  s.audit?.log('esia.wait_cancelled');
});}

export async function consumeEsiaCallback(s,raw,save,{now=Date.now}={}){
  return exclusive(s,'callbackBusy',async()=>{
    if(!s.record.token||s.closed)throw Error('login_required');
    if(typeof raw!=='string')throw Error('invalid_callback');
    const link=callbackUrl(raw);if(callbackExpired(link,now()))throw Error('callback_expired');
    const state=Buffer.from(new URL(link).searchParams.get('state')||''),expected=Buffer.from(s.record.esiaState||'');
    if(!expected.length||state.length!==expected.length||!timingSafeEqual(state,expected))throw Error('callback_state_mismatch');
    if(!s.record.esiaExpiresAt||s.record.esiaExpiresAt<=now())throw Error('callback_expired');
    const token=s.record.token,prepared=s.record.esiaState,expires=s.record.esiaExpiresAt;
    await s.connection.connect();
    if(s.closed||s.record.token!==token)throw Error('login_required');
    if(s.record.esiaState!==prepared||s.record.esiaExpiresAt!==expires)throw Error('callback_state_mismatch');
    if(expires<=now()||callbackExpired(link,now()))throw Error('callback_expired');
    // A disconnect or malformed reply cannot tell us whether MAX consumed the code.
    // Persist consumption before sending. Only a failure *before* dispatch is retryable.
    delete s.record.esiaState;delete s.record.esiaExpiresAt;
    try{await save(s);}catch(error){s.record.esiaState=prepared;s.record.esiaExpiresAt=expires;throw error;}
    if(s.closed||s.record.token!==token)throw Error('login_required');
    if(expires<=now()||callbackExpired(link,now()))throw Error('callback_expired');
    const reply=callbackLaunch(await s.connection.request(105,{url:link}));if(!reply)throw Error('missing_callback_launch');
    if(s.closed||s.record.token!==token)throw Error('login_required');
    const launch=await s.connection.launch(reply.startParam);
    s.record.guError=launchGosuslugiError(new URLSearchParams(launch.hash.slice(1)).get('WebAppData')||'',reply.startParam);
    s.nextLaunch=launch;await save(s);s.audit.log('esia.callback',{code:s.record.guError||'NO_ERROR_CODE'});
    return {stage:'done',error:s.record.guError};
  });
}
