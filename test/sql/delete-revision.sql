begin;
do $$
declare a uuid; e uuid; m date; old_version integer; latest integer; denied boolean;
begin
 select user_id into a from public.efa_members where role='admin' and active limit 1;
 select user_id into e from public.efa_members where role='editor' limit 1;
 select v.month,v.version,s.version into m,old_version,latest from public.efa_settlement_versions v join public.efa_settlements s using(month) where v.version<s.version and v.deleted_at is null limit 1;
 if a is null or m is null then raise exception 'Test requires an admin and a historical revision'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 execute 'set local role authenticated';
 denied:=false;
 begin perform public.efa_delete_settlement_version(m,latest); exception when sqlstate 'PT409' then denied:=true; end;
 if not denied then raise exception 'Latest revision was not protected'; end if;
 perform public.efa_delete_settlement_version(m,old_version);
 if exists(select 1 from public.efa_settlement_versions where month=m and version=old_version) then raise exception 'Deleted revision is still readable'; end if;
 if exists(select 1 from public.efa_settlement_artifacts where month=m and version=old_version) then raise exception 'Deleted Excel metadata is still readable'; end if;
 denied:=false;
 begin perform public.efa_delete_settlement_version(m,old_version); exception when sqlstate 'PT404' then denied:=true; end;
 if not denied then raise exception 'Repeated deletion did not return missing'; end if;
 execute 'reset role';
 if not exists(select 1 from public.efa_settlement_versions where month=m and version=old_version and deleted_at is not null and deleted_by=a) then raise exception 'Deletion audit missing'; end if;
 if not exists(select 1 from public.efa_settlements where month=m and version=latest) then raise exception 'Current settlement changed'; end if;
 if has_function_privilege('anon','public.efa_delete_settlement_version(date,integer)','EXECUTE') then raise exception 'Anonymous RPC access'; end if;
 if e is not null then
  perform set_config('request.jwt.claim.sub',e::text,true);execute 'set local role authenticated';denied:=false;
  begin perform public.efa_delete_settlement_version(m,old_version); exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'Editor deletion was allowed'; end if;
  execute 'reset role';
 end if;
end $$;
select 'Deletion, audit, hidden metadata, latest protection, repeated delete, and access checks passed; all changes rolled back' as verification;
rollback;
