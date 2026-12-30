begin;

create schema if not exists vape_private;
revoke all on schema vape_private from public, anon, authenticated;

create table if not exists vape_private.ingest_tokens (
    owner_id uuid primary key references auth.users(id) on delete cascade,
    token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
    token_prefix text not null,
    created_at timestamptz not null default now(),
    last_used_at timestamptz,
    window_started_at timestamptz not null default now(),
    window_count integer not null default 0
);
revoke all on table vape_private.ingest_tokens from public, anon, authenticated;

create table if not exists public.vape_accounts_v2 (
    owner_id uuid not null references auth.users(id) on delete cascade,
    id bigint not null check (id > 0),
    snapshot jsonb not null check (jsonb_typeof(snapshot) = 'object'),
    updated_at timestamptz not null default now(),
    primary key (owner_id, id)
);
alter table public.vape_accounts_v2 enable row level security;
revoke all on table public.vape_accounts_v2 from public, anon, authenticated;
grant select on table public.vape_accounts_v2 to authenticated;
drop policy if exists vape_select_own on public.vape_accounts_v2;
create policy vape_select_own on public.vape_accounts_v2
    for select to authenticated using ((select auth.uid()) = owner_id);

create or replace function public.vape_token_status()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_user uuid := auth.uid();
    v_token vape_private.ingest_tokens%rowtype;
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    select * into v_token from vape_private.ingest_tokens where owner_id = v_user;
    if not found then return jsonb_build_object('exists', false); end if;
    return jsonb_build_object('exists', true, 'prefix', v_token.token_prefix,
        'createdAt', v_token.created_at, 'lastUsedAt', v_token.last_used_at);
end;
$$;

create or replace function public.vape_token_rotate(p_hash text, p_prefix text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null or not exists (
        select 1 from auth.users where id = v_user and email_confirmed_at is not null
            and (banned_until is null or banned_until < now())
    ) then raise exception 'AUTH_REQUIRED'; end if;
    if p_hash is null or p_hash !~ '^[0-9a-f]{64}$' or p_prefix is null
       or p_prefix !~ '^vh_[A-Za-z0-9_-]{1,12}$' then raise exception 'INVALID_TOKEN'; end if;
    insert into vape_private.ingest_tokens(owner_id, token_hash, token_prefix)
    values (v_user, p_hash, p_prefix)
    on conflict (owner_id) do update set token_hash = excluded.token_hash,
        token_prefix = excluded.token_prefix, created_at = now(), last_used_at = null,
        window_started_at = now(), window_count = 0;
    return true;
end;
$$;

create or replace function public.vape_token_revoke()
returns boolean language plpgsql security definer set search_path = '' as $$
begin
    if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
    delete from vape_private.ingest_tokens where owner_id = auth.uid();
    return true;
end;
$$;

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
        return jsonb_build_object('accepted', false, 'userId', v_id);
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
    return jsonb_build_object('accepted',true,'userId',v_id);
end;
$$;

revoke all on function public.vape_token_status() from public, anon, authenticated;
revoke all on function public.vape_token_rotate(text,text) from public, anon, authenticated;
revoke all on function public.vape_token_revoke() from public, anon, authenticated;
revoke all on function public.vape_ingest(text,jsonb) from public, anon, authenticated;
grant execute on function public.vape_token_status() to authenticated;
grant execute on function public.vape_token_rotate(text,text) to authenticated;
grant execute on function public.vape_token_revoke() to authenticated;
grant execute on function public.vape_ingest(text,jsonb) to anon;

notify pgrst, 'reload schema';
commit;

begin;

create table if not exists vape_private.groups (
    owner_id uuid not null references auth.users(id) on delete cascade,
    id uuid not null default gen_random_uuid(),
    name text not null check (length(name) between 1 and 40),
    color text not null default '#b69bff' check (color ~ '^#[0-9a-fA-F]{6}$'),
    created_at timestamptz not null default now(),
    primary key (owner_id, id)
);
create unique index if not exists vape_group_name on vape_private.groups(owner_id, lower(name));
create table if not exists vape_private.account_meta (
    owner_id uuid not null,
    account_id bigint not null,
    group_id uuid,
    favorite boolean not null default false,
    note text not null default '' check (length(note) <= 300),
    primary key (owner_id, account_id),
    foreign key (owner_id, account_id) references public.vape_accounts_v2(owner_id,id) on delete cascade,
    foreign key (owner_id, group_id) references vape_private.groups(owner_id,id)
);
create table if not exists vape_private.workspace_settings (
    owner_id uuid primary key references auth.users(id) on delete cascade,
    webhook_enabled boolean not null default true
);
create table if not exists vape_private.webhook_events (
    owner_id uuid not null,
    account_id bigint not null,
    race text not null check (race in ('Human','Mink','Fishman','Skypiea','Ghoul','Cyborg','Draco')),
    status text not null default 'pending' check (status in ('pending','sending','sent')),
    lease uuid,
    retry_at timestamptz not null default now(),
    attempts integer not null default 0,
    sent_at timestamptz,
    primary key (owner_id, account_id, race),
    foreign key (owner_id, account_id) references public.vape_accounts_v2(owner_id,id) on delete cascade
);
alter table vape_private.groups enable row level security;
alter table vape_private.account_meta enable row level security;
alter table vape_private.workspace_settings enable row level security;
alter table vape_private.webhook_events enable row level security;
revoke all on vape_private.groups, vape_private.account_meta, vape_private.workspace_settings, vape_private.webhook_events from public, anon, authenticated;

create or replace function public.vape_workspace()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    return jsonb_build_object(
        'groups', coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'color',color) order by created_at,id) from vape_private.groups where owner_id=v_user),'[]'::jsonb),
        'metadata', coalesce((select jsonb_agg(jsonb_build_object('userId',account_id,'groupId',group_id,'favorite',favorite,'note',note)) from vape_private.account_meta where owner_id=v_user),'[]'::jsonb),
        'webhookEnabled', coalesce((select webhook_enabled from vape_private.workspace_settings where owner_id=v_user),true),
        'notifications', coalesce((select jsonb_agg(to_jsonb(e)) from (select account_id as "userId",race,status,attempts,sent_at as "sentAt" from vape_private.webhook_events where owner_id=v_user order by sent_at desc nulls last,account_id,race limit 30) e),'[]'::jsonb)
    );
end;
$$;

create or replace function public.vape_group_save(p_id uuid,p_name text,p_color text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid(); v_id uuid := coalesce(p_id,gen_random_uuid());
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    perform 1 from auth.users where id=v_user for update;
    if p_name is null or length(btrim(p_name)) not between 1 and 40 or p_color is null or p_color !~ '^#[0-9a-fA-F]{6}$' then raise exception 'INVALID_GROUP'; end if;
    if p_id is not null and not exists(select 1 from vape_private.groups where owner_id=v_user and id=p_id) then raise exception 'GROUP_NOT_FOUND'; end if;
    if p_id is null and (select count(*) from vape_private.groups where owner_id=v_user)>=50 then raise exception 'GROUP_LIMIT'; end if;
    if exists(select 1 from vape_private.groups where owner_id=v_user and lower(name)=lower(btrim(p_name)) and id<>v_id) then raise exception 'GROUP_DUPLICATE'; end if;
    insert into vape_private.groups(owner_id,id,name,color) values(v_user,v_id,btrim(p_name),lower(p_color))
    on conflict(owner_id,id) do update set name=excluded.name,color=excluded.color;
    return jsonb_build_object('id',v_id);
end;
$$;

create or replace function public.vape_group_delete(p_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    perform 1 from auth.users where id=v_user for update;
    if not exists(select 1 from vape_private.groups where owner_id=v_user and id=p_id) then raise exception 'GROUP_NOT_FOUND'; end if;
    update vape_private.account_meta set group_id=null where owner_id=v_user and group_id=p_id;
    delete from vape_private.groups where owner_id=v_user and id=p_id;
    return true;
end;
$$;

create or replace function public.vape_accounts_assign(p_ids bigint[],p_group_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    perform 1 from auth.users where id=v_user for update;
    if cardinality(p_ids) is null or cardinality(p_ids) not between 1 and 200 or array_position(p_ids,null) is not null then raise exception 'INVALID_ACCOUNTS'; end if;
    if p_group_id is not null and not exists(select 1 from vape_private.groups where owner_id=v_user and id=p_group_id) then raise exception 'GROUP_NOT_FOUND'; end if;
    if exists(select 1 from unnest(p_ids) a where not exists(select 1 from public.vape_accounts_v2 where owner_id=v_user and id=a)) then raise exception 'ACCOUNT_NOT_FOUND'; end if;
    insert into vape_private.account_meta(owner_id,account_id,group_id)
    select v_user,a,p_group_id from (select distinct unnest(p_ids) a) s
    on conflict(owner_id,account_id) do update set group_id=excluded.group_id;
    return true;
end;
$$;

create or replace function public.vape_account_edit(p_id bigint,p_note text,p_favorite boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    if p_note is null or length(p_note)>300 or p_favorite is null then raise exception 'INVALID_ACCOUNT_META'; end if;
    if not exists(select 1 from public.vape_accounts_v2 where owner_id=v_user and id=p_id) then raise exception 'ACCOUNT_NOT_FOUND'; end if;
    insert into vape_private.account_meta(owner_id,account_id,note,favorite) values(v_user,p_id,p_note,p_favorite)
    on conflict(owner_id,account_id) do update set note=excluded.note,favorite=excluded.favorite;
    return true;
end;
$$;

create or replace function public.vape_notifications_set(p_enabled boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
    if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
    if p_enabled is null then raise exception 'INVALID_SETTINGS'; end if;
    insert into vape_private.workspace_settings(owner_id,webhook_enabled) values(v_user,p_enabled)
    on conflict(owner_id) do update set webhook_enabled=excluded.webhook_enabled;
    return true;
end;
$$;

create or replace function public.vape_webhook_claim(p_hash text,p_id bigint,p_race text,p_lease uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_token vape_private.ingest_tokens%rowtype; v_data jsonb; v_event vape_private.webhook_events%rowtype;
begin
    select * into v_token from vape_private.ingest_tokens where token_hash=p_hash for update;
    if not found or not exists(select 1 from auth.users where id=v_token.owner_id and email_confirmed_at is not null and (banned_until is null or banned_until<now())) then raise exception 'INVALID_TOKEN'; end if;
    if v_token.window_started_at<now()-interval '1 minute' then
        update vape_private.ingest_tokens set window_started_at=now(),window_count=0 where owner_id=v_token.owner_id;
        v_token.window_count:=0;
    end if;
    if v_token.window_count>=600 then raise exception 'RATE_LIMIT'; end if;
    update vape_private.ingest_tokens set window_count=window_count+1,last_used_at=now() where owner_id=v_token.owner_id;
    if p_lease is null or p_race is null or p_race not in ('Human','Mink','Fishman','Skypiea','Ghoul','Cyborg','Draco') then raise exception 'INVALID_EVENT'; end if;
    if coalesce((select not webhook_enabled from vape_private.workspace_settings where owner_id=v_token.owner_id),false) then return jsonb_build_object('status','disabled'); end if;
    select snapshot into v_data from public.vape_accounts_v2 where owner_id=v_token.owner_id and id=p_id;
    if not found or not coalesce(v_data->'configuredRaces' ? p_race,false) or v_data #> array['races',p_race,'verified'] is distinct from 'true'::jsonb then raise exception 'UNVERIFIED_RACE'; end if;
    insert into vape_private.webhook_events(owner_id,account_id,race) values(v_token.owner_id,p_id,p_race) on conflict do nothing;
    select * into v_event from vape_private.webhook_events where owner_id=v_token.owner_id and account_id=p_id and race=p_race for update;
    if v_event.status='sent' then return jsonb_build_object('status','sent','duplicate',true); end if;
    if v_event.retry_at>now() then return jsonb_build_object('status','pending','retryAfter',greatest(1,ceil(extract(epoch from v_event.retry_at-now())))); end if;
    update vape_private.webhook_events set status='sending',lease=p_lease,retry_at=now()+interval '90 seconds',attempts=attempts+1
    where owner_id=v_token.owner_id and account_id=p_id and race=p_race;
    return jsonb_build_object('status','claimed','snapshot',v_data,'race',p_race);
end;
$$;

create or replace function public.vape_webhook_finish(p_hash text,p_id bigint,p_race text,p_lease uuid,p_sent boolean,p_retry integer)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_owner uuid;
begin
    select owner_id into v_owner from vape_private.ingest_tokens where token_hash=p_hash;
    if v_owner is null then raise exception 'INVALID_TOKEN'; end if;
    update vape_private.webhook_events set status=case when p_sent is true then 'sent' else 'pending' end,
        sent_at=case when p_sent is true then now() else null end,lease=null,
        retry_at=now()+make_interval(secs=>greatest(5,least(coalesce(p_retry,30),3600)))
    where owner_id=v_owner and account_id=p_id and race=p_race and status='sending' and lease=p_lease;
    return found;
end;
$$;

revoke all on function public.vape_workspace(),public.vape_group_save(uuid,text,text),public.vape_group_delete(uuid),public.vape_accounts_assign(bigint[],uuid),public.vape_account_edit(bigint,text,boolean),public.vape_notifications_set(boolean),public.vape_webhook_claim(text,bigint,text,uuid),public.vape_webhook_finish(text,bigint,text,uuid,boolean,integer) from public,anon,authenticated;
grant execute on function public.vape_workspace(),public.vape_group_save(uuid,text,text),public.vape_group_delete(uuid),public.vape_accounts_assign(bigint[],uuid),public.vape_account_edit(bigint,text,boolean),public.vape_notifications_set(boolean) to authenticated;
grant execute on function public.vape_webhook_claim(text,bigint,text,uuid),public.vape_webhook_finish(text,bigint,text,uuid,boolean,integer) to anon;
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
        return jsonb_build_object('accepted', false, 'userId', v_id);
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
    return jsonb_build_object('accepted',true,'userId',v_id,'pendingRaces',coalesce((select jsonb_agg(race order by race) from vape_private.webhook_events where owner_id=v_owner and account_id=v_id and status<>'sent'),'[]'::jsonb));
end;
$$;

notify pgrst,'reload schema';
commit;
