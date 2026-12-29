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
