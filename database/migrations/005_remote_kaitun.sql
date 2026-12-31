begin;

create table if not exists vape_private.race_configs (
    owner_id uuid not null references auth.users(id) on delete cascade,
    account_id bigint not null check (account_id>=0),
    revision bigint not null,
    races text[] not null,
    paused boolean not null default false,
    updated_at timestamptz not null default now(),
    primary key(owner_id,account_id)
);
alter table vape_private.race_configs enable row level security;
revoke all on vape_private.race_configs from public,anon,authenticated;

create or replace function vape_private.config_for(p_owner uuid,p_id bigint)
returns jsonb language sql stable security definer set search_path='' as $$
    select coalesce((select jsonb_build_object('revision',revision,'races',to_jsonb(races),'paused',paused,'source',case when account_id=0 then 'default' else 'account' end)
    from vape_private.race_configs where owner_id=p_owner and account_id in (0,p_id)
    order by account_id desc limit 1),jsonb_build_object('source','script','revision',0,'paused',false));
$$;
revoke all on function vape_private.config_for(uuid,bigint) from public,anon,authenticated;

create or replace function public.vape_config_list()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_owner uuid:=auth.uid();
begin
    if v_owner is null then raise exception 'AUTH_REQUIRED'; end if;
    return jsonb_build_object('configs',coalesce((select jsonb_agg(jsonb_build_object('userId',account_id,'revision',revision,'races',to_jsonb(races),'paused',paused,'updatedAt',extract(epoch from updated_at)*1000) order by account_id) from vape_private.race_configs where owner_id=v_owner),'[]'::jsonb));
end;
$$;

create or replace function public.vape_config_save(p_ids bigint[],p_races text[],p_paused boolean,p_inherit boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_owner uuid:=auth.uid(); v_id bigint; v_revision bigint;
begin
    if v_owner is null then raise exception 'AUTH_REQUIRED'; end if;
    if p_ids is null or cardinality(p_ids) not between 1 and 200 or p_races is null or cardinality(p_races)>7 or p_paused is null or p_inherit is null then raise exception 'INVALID_CONFIG'; end if;
    if coalesce(array_ndims(p_ids),1)<>1 or coalesce(array_ndims(p_races),1)<>1 then raise exception 'INVALID_CONFIG'; end if;
    if exists(select 1 from unnest(p_races) r where r is null or r not in ('Human','Mink','Fishman','Skypiea','Ghoul','Cyborg','Draco')) or cardinality(p_races)<>(select count(distinct r) from unnest(p_races) r) then raise exception 'INVALID_CONFIG'; end if;
    if exists(select 1 from unnest(p_ids) i where i is null or i<0 or i>10000000000000 or (i=0 and p_inherit) or (i<>0 and not exists(select 1 from public.vape_accounts_v2 a where a.owner_id=v_owner and a.id=i))) then raise exception 'ACCOUNT_NOT_FOUND'; end if;
    perform pg_advisory_xact_lock(hashtextextended(v_owner::text,7105));
    v_revision:=greatest((extract(epoch from clock_timestamp())*1000)::bigint,coalesce((select max(revision)+1 from vape_private.race_configs where owner_id=v_owner),1));
    foreach v_id in array p_ids loop
        if p_inherit then
            delete from vape_private.race_configs where owner_id=v_owner and account_id=v_id;
        else
            insert into vape_private.race_configs(owner_id,account_id,revision,races,paused) values(v_owner,v_id,v_revision,p_races,p_paused)
            on conflict(owner_id,account_id) do update set revision=excluded.revision,races=excluded.races,paused=excluded.paused,updated_at=now();
        end if;
    end loop;
    return jsonb_build_object('revision',v_revision,'updated',cardinality(p_ids));
end;
$$;

revoke all on function public.vape_config_list(),public.vape_config_save(bigint[],text[],boolean,boolean) from public,anon,authenticated;
grant execute on function public.vape_config_list(),public.vape_config_save(bigint[],text[],boolean,boolean) to authenticated;

create or replace function public.vape_ingest(p_hash text, p_snapshot jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_token vape_private.ingest_tokens%rowtype;
    v_owner uuid;
    v_id bigint;
    v_old jsonb;
    v_data jsonb;
    v_races jsonb := '{}'::jsonb;
    v_entry jsonb;
    v_name text;
    v_names text[] := array['Human','Mink','Fishman','Skypiea','Ghoul','Cyborg','Draco'];
    v_required integer;
    v_done integer := 0;
    v_all integer := 0;
    v_verified boolean;
    v_events jsonb := '[]'::jsonb;
    v_fresh jsonb := '[]'::jsonb;
    v_history jsonb := '[]'::jsonb;
    v_now double precision := extract(epoch from clock_timestamp());
    v_value jsonb;
begin
    if p_hash is null or p_hash !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_TOKEN'; end if;
    select * into v_token from vape_private.ingest_tokens where token_hash = p_hash for update;
    if not found then raise exception 'INVALID_TOKEN'; end if;
    v_owner := v_token.owner_id;
    if not exists(select 1 from auth.users where id = v_owner and email_confirmed_at is not null
        and (banned_until is null or banned_until < now())) then raise exception 'INVALID_TOKEN'; end if;
    if v_token.window_started_at < now() - interval '1 minute' then
        update vape_private.ingest_tokens set window_started_at = now(), window_count = 0 where owner_id = v_owner;
        v_token.window_count := 0;
    end if;
    if v_token.window_count >= 600 then raise exception 'RATE_LIMIT'; end if;
    update vape_private.ingest_tokens set window_count = window_count + 1, last_used_at = now() where owner_id = v_owner;
    if p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object'
        or octet_length(p_snapshot::text) > 65536 then raise exception 'INVALID_SNAPSHOT'; end if;
    if coalesce(p_snapshot #>> '{account,userId}', '') !~ '^[1-9][0-9]{0,12}$'
       or coalesce(p_snapshot #>> '{account,username}', '') !~ '^[A-Za-z0-9_]{1,32}$'
       or coalesce(p_snapshot #>> '{session,sequence}', '') !~ '^[0-9]{1,13}$'
       or length(coalesce(p_snapshot #>> '{session,runId}', '')) not between 1 and 80
       or jsonb_typeof(p_snapshot -> 'configuredRaces') is distinct from 'array'
       or jsonb_typeof(p_snapshot -> 'races') is distinct from 'object'
       or jsonb_typeof(p_snapshot -> 'stats') is distinct from 'object'
       or coalesce(p_snapshot ->> 'state', '') not in ('running','waiting','stopped','completed')
    then raise exception 'INVALID_SNAPSHOT'; end if;
    if jsonb_array_length(p_snapshot -> 'configuredRaces') > 7
        or exists(select 1 from jsonb_array_elements_text(p_snapshot -> 'configuredRaces') n where not n = any(v_names))
        or (select count(*) <> count(distinct n) from jsonb_array_elements_text(p_snapshot -> 'configuredRaces') n)
    then raise exception 'INVALID_SNAPSHOT'; end if;
    foreach v_name in array array['beli','fragments','level','bounty','honor','health','maxHealth','energy','maxEnergy','ping','exp'] loop
        v_value := p_snapshot #> array['stats', v_name];
        if v_value is not null and v_value <> 'null'::jsonb then
            if jsonb_typeof(v_value) <> 'number' then raise exception 'INVALID_SNAPSHOT'; end if;
            if (v_value::text)::numeric < 0 or (v_value::text)::numeric > 1000000000000000 then raise exception 'INVALID_SNAPSHOT'; end if;
        end if;
    end loop;
    v_id := (p_snapshot #>> '{account,userId}')::bigint;
    select snapshot into v_old from public.vape_accounts_v2 where owner_id = v_owner and id = v_id;
    if not found and (select count(*) from public.vape_accounts_v2 where owner_id = v_owner) >= 200 then
        raise exception 'ACCOUNT_LIMIT';
    end if;
    if v_old is not null and v_old #>> '{session,runId}' = p_snapshot #>> '{session,runId}'
       and (p_snapshot #>> '{session,sequence}')::bigint <= (v_old #>> '{session,sequence}')::bigint then
        return jsonb_build_object('accepted', false, 'userId', v_id, 'control',vape_private.config_for(v_owner,v_id));
    end if;
    v_data := p_snapshot - 'owner_id' - 'ownerId' - 'events' - 'history' - 'updatedAt' - 'online';
    foreach v_name in array v_names loop
        v_entry := coalesce(p_snapshot #> array['races',v_name], '{}'::jsonb);
        if jsonb_typeof(v_entry) <> 'object' then raise exception 'INVALID_SNAPSHOT'; end if;
        v_verified := coalesce(v_old #> array['races',v_name,'verified'] = 'true'::jsonb, false)
                      or coalesce(v_entry -> 'verified' = 'true'::jsonb, false);
        if v_verified then
            v_races := jsonb_set(v_races, array[v_name], jsonb_build_object('verified',true,'level',3));
            v_all := v_all + 1;
            if p_snapshot -> 'configuredRaces' ? v_name then v_done := v_done + 1; end if;
            if not coalesce(v_old #> array['races',v_name,'verified'] = 'true'::jsonb,false) then
                v_fresh := jsonb_build_array(jsonb_build_object('time',v_now,'kind','race','message',v_name || ' V3 đã xác nhận')) || v_fresh;
            end if;
        else
            if v_entry -> 'level' is not null and v_entry -> 'level' <> 'null'::jsonb
               and v_entry -> 'level' not in ('1'::jsonb,'2'::jsonb,'3'::jsonb,'4'::jsonb) then raise exception 'INVALID_SNAPSHOT'; end if;
            v_races := jsonb_set(v_races,array[v_name],jsonb_build_object('verified',false,
                'level',case when v_entry -> 'level' in ('1'::jsonb,'2'::jsonb) then v_entry -> 'level' else 'null'::jsonb end));
        end if;
    end loop;
    v_required := jsonb_array_length(p_snapshot -> 'configuredRaces');
    v_data := jsonb_set(v_data,'{races}',v_races);
    v_data := jsonb_set(v_data,'{progress}',jsonb_build_object('completed',v_done,'required',v_required,
        'remaining',v_required-v_done,'allVerified',v_all));
    if v_data ->> 'state' <> 'stopped' then
        v_data := jsonb_set(v_data,'{state}',to_jsonb(case when v_required > 0 and v_done = v_required then 'completed'
            when v_data ->> 'state' = 'completed' then 'running' else v_data ->> 'state' end));
    end if;
    if v_old is null then
        v_fresh := jsonb_build_array(jsonb_build_object('time',v_now,'kind','connected','message','Account kết nối với Vape Hub')) || v_fresh;
    elsif v_old ->> 'phase' is distinct from v_data ->> 'phase' then
        v_fresh := jsonb_build_array(jsonb_build_object('time',v_now,'kind','phase','message',left(coalesce(v_data ->> 'phase','Đang xử lý'),80))) || v_fresh;
    end if;
    select coalesce(jsonb_agg(item order by position),'[]'::jsonb) into v_events
        from (select value as item, ordinality as position from jsonb_array_elements(v_fresh || coalesce(v_old -> 'events','[]'::jsonb)) with ordinality limit 50) e;
    v_history := coalesce(v_old -> 'history','[]'::jsonb);
    if jsonb_array_length(v_history) = 0 or v_now - (v_history -> -1 ->> 'time')::double precision >= 30 then
        v_history := v_history || jsonb_build_array(jsonb_build_object('time',v_now,'beli',p_snapshot #> '{stats,beli}',
            'fragments',p_snapshot #> '{stats,fragments}','completed',v_done));
    end if;
    select coalesce(jsonb_agg(item order by position),'[]'::jsonb) into v_history
        from (select value as item, ordinality as position from jsonb_array_elements(v_history) with ordinality
              order by ordinality desc limit 120) h;
    v_data := v_data || jsonb_build_object('events',v_events,'history',v_history,'updatedAt',v_now*1000);
    insert into public.vape_accounts_v2(owner_id,id,snapshot) values(v_owner,v_id,v_data)
        on conflict(owner_id,id) do update set snapshot = excluded.snapshot, updated_at = now();
    return jsonb_build_object('accepted',true,'userId',v_id,'pendingRaces',coalesce((select jsonb_agg(race order by race) from vape_private.webhook_events where owner_id=v_owner and account_id=v_id and status<>'sent'),'[]'::jsonb),'control',vape_private.config_for(v_owner,v_id));
end;
$$;

notify pgrst, 'reload schema';
commit;
