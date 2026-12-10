begin;
alter table public.efa_settlement_versions
 add column deleted_at timestamptz,
 add column deleted_by uuid references auth.users(id) on delete set null;
-- Retain the saved snapshot for audit; hide deleted revisions through RLS.
drop policy efa_versions_read on public.efa_settlement_versions;
create policy efa_versions_read on public.efa_settlement_versions for select to authenticated
 using(deleted_at is null and efa_private.is_member());
drop policy efa_artifacts_read on public.efa_settlement_artifacts;
create policy efa_artifacts_read on public.efa_settlement_artifacts for select to authenticated
 using(efa_private.is_member() and exists(select 1 from public.efa_settlement_versions v where v.month=efa_settlement_artifacts.month and v.version=efa_settlement_artifacts.version and v.deleted_at is null));
create function efa_private.delete_settlement_version(p_month date,p_version integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare latest integer; actor uuid:=auth.uid();
begin
 if actor is null or not exists(select 1 from public.efa_members where user_id=actor and active and role='admin') then raise exception 'Admin required' using errcode='42501'; end if;
 if p_month is null or extract(day from p_month)<>1 or p_version is null or p_version<1 then raise exception 'Invalid month/version' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(20261112,(p_month-date '2000-01-01')::integer);
 select version into latest from public.efa_settlements where month=p_month for update;
 if latest is null then raise exception 'Revision missing' using errcode='PT404'; end if;
 if latest=p_version then raise exception 'Latest revision is protected' using errcode='PT409'; end if;
 update public.efa_settlement_versions set deleted_at=now(),deleted_by=actor where month=p_month and version=p_version and deleted_at is null;
 if not found then raise exception 'Revision missing' using errcode='PT404'; end if;
 return jsonb_build_object('ok',true,'month',p_month,'version',p_version);
end; $$;
revoke all on function efa_private.delete_settlement_version(date,integer) from public,anon;
grant execute on function efa_private.delete_settlement_version(date,integer) to authenticated;
create function public.efa_delete_settlement_version(p_month date,p_version integer)
returns jsonb language sql security invoker set search_path='' as $$
 select efa_private.delete_settlement_version(p_month,p_version);
$$;
revoke all on function public.efa_delete_settlement_version(date,integer) from public,anon;
grant execute on function public.efa_delete_settlement_version(date,integer) to authenticated;
commit;
