begin;
create table if not exists vape_private.account_archive (
    owner_id uuid not null,
    account_id bigint not null,
    archived_at timestamptz not null default now(),
    primary key(owner_id,account_id),
    foreign key(owner_id,account_id) references public.vape_accounts_v2(owner_id,id) on delete cascade
);
alter table vape_private.account_archive enable row level security;
revoke all on vape_private.account_archive from public,anon,authenticated;

create or replace function public.vape_archive_list()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_owner uuid:=auth.uid();
begin
    if v_owner is null then raise exception 'AUTH_REQUIRED'; end if;
    return jsonb_build_object('accounts',coalesce((select jsonb_agg(jsonb_build_object('userId',account_id,'archivedAt',extract(epoch from archived_at)*1000)) from vape_private.account_archive where owner_id=v_owner),'[]'::jsonb));
end;
$$;

create or replace function public.vape_account_visibility(p_ids bigint[],p_hidden boolean)
returns integer language plpgsql security definer set search_path='' as $$
declare v_owner uuid:=auth.uid();v_id bigint;
begin
    if v_owner is null then raise exception 'AUTH_REQUIRED'; end if;
    if p_hidden is null or p_ids is null or cardinality(p_ids) not between 1 and 200 or coalesce(array_ndims(p_ids),1)<>1 then raise exception 'INVALID_ACCOUNTS'; end if;
    if exists(select 1 from unnest(p_ids) i where i is null or not exists(select 1 from public.vape_accounts_v2 a where a.owner_id=v_owner and a.id=i)) then raise exception 'ACCOUNT_NOT_FOUND'; end if;
    foreach v_id in array p_ids loop
        if p_hidden then
            insert into vape_private.account_archive(owner_id,account_id) values(v_owner,v_id) on conflict(owner_id,account_id) do update set archived_at=now();
        else
            delete from vape_private.account_archive where owner_id=v_owner and account_id=v_id;
        end if;
    end loop;
    return cardinality(p_ids);
end;
$$;

revoke all on function public.vape_archive_list(),public.vape_account_visibility(bigint[],boolean) from public,anon,authenticated;
grant execute on function public.vape_archive_list(),public.vape_account_visibility(bigint[],boolean) to authenticated;
notify pgrst, 'reload schema';
commit;
