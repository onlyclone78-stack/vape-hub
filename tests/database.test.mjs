import {PGlite} from '@electric-sql/pglite';
import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
const db=new PGlite(),A='11111111-1111-4111-8111-111111111111',B='22222222-2222-4222-8222-222222222222';
let passed=0;
const check=(ok,name)=>{assert.ok(ok,name);passed++;console.log('PASS',name)};
const hash=t=>createHash('sha256').update(t).digest('hex');
async function as(role,uid,fn){await db.exec('set role '+role);await db.query("select set_config('request.jwt.claim.sub',$1,false)",[uid||'']);try{return await fn()}finally{await db.exec('reset role')}}
const rpc=(name,args=[])=>db.query('select public.'+name+'('+args.map((_,i)=>'$'+(i+1)).join(',')+') as result',args).then(r=>r.rows[0].result);
async function denied(fn,pattern){try{await fn();return false}catch(error){return pattern?pattern.test(error.message):true}}
function snapshot(sequence=1,run='run-a',beli=1234567){return {account:{userId:777,username:'Vape_Test'},configuredRaces:['Human','Ghoul'],races:{Human:{level:3,verified:true},Ghoul:{level:2,verified:false}},stats:{beli,fragments:500},currentRace:'Ghoul',activeRace:'Ghoul',phase:'Upgrade V3',state:'running',session:{runId:run,sequence,elapsed:3}}}
try{
 await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email_confirmed_at timestamptz,banned_until timestamptz);create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;grant usage on schema auth to authenticated,anon;grant execute on function auth.uid() to authenticated,anon;`);
 const schema=await readFile(new URL('../database/schema.sql',import.meta.url),'utf8');
 await db.exec(schema);await db.exec(schema);check(true,'Schema applies and is safe to rerun');
 await db.query('insert into auth.users(id,email_confirmed_at) values($1,now()),($2,now())',[A,B]);
 await as('authenticated',A,()=>rpc('vape_token_rotate',[hash('token-a'),'vh_aaa']));
 await as('authenticated',B,()=>rpc('vape_token_rotate',[hash('token-b'),'vh_bbb']));
 const status=await as('authenticated',A,()=>rpc('vape_token_status'));
 check(status.exists&&status.prefix==='vh_aaa'&&!('token_hash' in status),'User gets token metadata without token hash');
 check(await as('anon',null,()=>denied(()=>rpc('vape_token_status'))),'Anonymous callers cannot access token management');
 check(await as('authenticated',A,()=>denied(()=>db.query('select * from vape_private.ingest_tokens'))),'Authenticated users cannot read private token table');
 check(await as('anon',null,()=>denied(()=>db.query('select * from public.vape_accounts_v2'))),'Anonymous callers cannot read accounts');
 check(await as('anon',null,()=>denied(()=>rpc('vape_ingest',[hash('wrong'),snapshot()]),/INVALID_TOKEN/)),'Wrong ingest token is rejected');
 let data=snapshot();data.owner_id=B;data.ownerId=B;
 check((await as('anon',null,()=>rpc('vape_ingest',[hash('token-a'),data]))).accepted,'Valid token writes a snapshot');
 const b=snapshot(1,'run-b',99);b.account.username='Other_User';
 await as('anon',null,()=>rpc('vape_ingest',[hash('token-b'),b]));
 let aRows=await as('authenticated',A,()=>db.query('select owner_id,snapshot from public.vape_accounts_v2'));
 let bRows=await as('authenticated',B,()=>db.query('select owner_id,snapshot from public.vape_accounts_v2'));
 check(aRows.rows.length===1&&aRows.rows[0].owner_id===A&&aRows.rows[0].snapshot.stats.beli===1234567,'RLS owner A sees only A data; forged owner fields have no effect');
 check(bRows.rows.length===1&&bRows.rows[0].owner_id===B&&bRows.rows[0].snapshot.stats.beli===99,'RLS owner B sees only B data for the same Roblox UserId');
 check((await as('authenticated',A,()=>db.query('select * from public.vape_accounts_v2 where owner_id=$1',[B]))).rows.length===0,'Explicitly requesting another owner returns no rows');
 check(await as('authenticated',A,()=>denied(()=>db.query("update public.vape_accounts_v2 set snapshot='{}'::jsonb"))),'Direct account updates are denied');
 check(await as('authenticated',A,()=>denied(()=>db.query('delete from public.vape_accounts_v2'))),'Direct account deletes are denied');
 check(await as('authenticated',A,()=>denied(()=>rpc('vape_ingest',[hash('token-a'),snapshot(2)]))),'Browser JWT cannot bypass the ingest-token role boundary');
 let result=await as('anon',null,()=>rpc('vape_ingest',[hash('token-a'),snapshot(1,'run-a',1)]));
 check(!result.accepted,'Same-run stale snapshots cannot overwrite stats');
 aRows=await as('authenticated',A,()=>db.query('select snapshot from public.vape_accounts_v2'));
 check(aRows.rows[0].snapshot.progress.completed===1&&aRows.rows[0].snapshot.state==='running','Incomplete V3 is never marked complete');
 data=snapshot(2);data.races.Ghoul={verified:true,level:3};
 await as('anon',null,()=>rpc('vape_ingest',[hash('token-a'),data]));
 data=snapshot(1,'new-server');data.races={};
 await as('anon',null,()=>rpc('vape_ingest',[hash('token-a'),data]));
 aRows=await as('authenticated',A,()=>db.query('select snapshot from public.vape_accounts_v2'));
 check(aRows.rows[0].snapshot.progress.completed===2&&aRows.rows[0].snapshot.state==='completed','Verified V3 survives server hops and unknown snapshots');
 await as('authenticated',A,()=>rpc('vape_token_revoke'));
 check(await as('anon',null,()=>denied(()=>rpc('vape_ingest',[hash('token-a'),snapshot(3)]),/INVALID_TOKEN/)),'Revoking a token immediately blocks new writes');
 check((await as('anon',null,()=>rpc('vape_ingest',[hash('token-b'),snapshot(2,'run-b')]))).accepted,'Revoking A does not affect B token');
 await as('authenticated',B,()=>rpc('vape_token_rotate',[hash('token-b-new'),'vh_bnew']));
 check(await as('anon',null,()=>denied(()=>rpc('vape_ingest',[hash('token-b'),snapshot(3,'run-b')]),/INVALID_TOKEN/)),'Rotation rejects the previous token');
 check((await as('anon',null,()=>rpc('vape_ingest',[hash('token-b-new'),snapshot(3,'run-b')]))).accepted,'Replacement token writes successfully');
 await db.query('update vape_private.ingest_tokens set window_count=600 where owner_id=$1',[B]);
 check(await as('anon',null,()=>denied(()=>rpc('vape_ingest',[hash('token-b-new'),snapshot(4,'run-b')]),/RATE_LIMIT/)),'Per-user request limit is enforced inside the database');
 console.log('Database isolation checks:',passed);
}catch(error){console.error(error.message);process.exitCode=1}finally{await db.close()}
