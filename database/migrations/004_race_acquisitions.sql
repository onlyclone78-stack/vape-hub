begin;

create table if not exists vape_private.race_acquisition_events (
    owner_id uuid not null,
    account_id bigint not null,
    race text not null check (race in ('Cyborg','Ghoul')),
    status text not null default 'pending' check (status in ('pending','sending','sent')),
    lease uuid,
    retry_at timestamptz not null default now(),
    attempts integer not null default 0,
    sent_at timestamptz,
    primary key (owner_id,account_id,race),
    foreign key (owner_id,account_id) references public.vape_accounts_v2(owner_id,id) on delete cascade
);
alter table vape_private.race_acquisition_events enable row level security;
revoke all on vape_private.race_acquisition_events from public,anon,authenticated;

create or replace function public.vape_acquisition_claim(p_hash text,p_id bigint,p_race text,p_lease uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_token vape_private.ingest_tokens%rowtype; v_data jsonb; v_event vape_private.race_acquisition_events%rowtype;
begin
    select * into v_token from vape_private.ingest_tokens where token_hash=p_hash for update;
    if not found or not exists(select 1 from auth.users where id=v_token.owner_id and email_confirmed_at is not null and (banned_until is null or banned_until<now())) then raise exception 'INVALID_TOKEN'; end if;
    if v_token.window_started_at<now()-interval '1 minute' then
        update vape_private.ingest_tokens set window_started_at=now(),window_count=0 where owner_id=v_token.owner_id;
        v_token.window_count:=0;
    end if;
    if v_token.window_count>=600 then raise exception 'RATE_LIMIT'; end if;
    update vape_private.ingest_tokens set window_count=window_count+1,last_used_at=now() where owner_id=v_token.owner_id;
    if p_lease is null or p_race is null or p_race not in ('Cyborg','Ghoul') then raise exception 'INVALID_EVENT'; end if;
    if coalesce((select not webhook_enabled from vape_private.workspace_settings where owner_id=v_token.owner_id),false) then return jsonb_build_object('status','disabled'); end if;
    select snapshot into v_data from public.vape_accounts_v2 where owner_id=v_token.owner_id and id=p_id;
    if not found or v_data #> array['acquiredRaces',p_race] is distinct from 'true'::jsonb then raise exception 'UNVERIFIED_RACE'; end if;
    insert into vape_private.race_acquisition_events(owner_id,account_id,race) values(v_token.owner_id,p_id,p_race) on conflict do nothing;
    select * into v_event from vape_private.race_acquisition_events where owner_id=v_token.owner_id and account_id=p_id and race=p_race for update;
    if v_event.status='sent' then return jsonb_build_object('status','sent','duplicate',true); end if;
    if v_event.retry_at>now() then return jsonb_build_object('status','pending','retryAfter',greatest(1,ceil(extract(epoch from v_event.retry_at-now())))); end if;
    update vape_private.race_acquisition_events set status='sending',lease=p_lease,retry_at=now()+interval '90 seconds',attempts=attempts+1
    where owner_id=v_token.owner_id and account_id=p_id and race=p_race;
    return jsonb_build_object('status','claimed','snapshot',v_data,'race',p_race);
end;
$$;

create or replace function public.vape_acquisition_finish(p_hash text,p_id bigint,p_race text,p_lease uuid,p_sent boolean,p_retry integer)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_owner uuid;
begin
    select owner_id into v_owner from vape_private.ingest_tokens where token_hash=p_hash;
    if v_owner is null then raise exception 'INVALID_TOKEN'; end if;
    update vape_private.race_acquisition_events set status=case when p_sent is true then 'sent' else 'pending' end,
        sent_at=case when p_sent is true then now() else null end,lease=null,
        retry_at=now()+make_interval(secs=>greatest(5,least(coalesce(p_retry,30),3600)))
    where owner_id=v_owner and account_id=p_id and race=p_race and status='sending' and lease=p_lease;
    return found;
end;
$$;

revoke all on function public.vape_acquisition_claim(text,bigint,text,uuid),public.vape_acquisition_finish(text,bigint,text,uuid,boolean,integer) from public,anon,authenticated;
grant execute on function public.vape_acquisition_claim(text,bigint,text,uuid),public.vape_acquisition_finish(text,bigint,text,uuid,boolean,integer) to anon;

notify pgrst, 'reload schema';
commit;
