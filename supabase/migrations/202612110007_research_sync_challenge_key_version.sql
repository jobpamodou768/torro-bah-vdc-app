-- Bind every signed sync challenge to the exact server-held device key version.
-- Additive only: existing version-1 devices and challenges remain valid.
begin;

alter table public.research_device_sync_challenges
 add column if not exists key_version integer;

update public.research_device_sync_challenges c
set key_version=d.key_version
from public.research_device_registrations d
where d.id=c.device_registration_id
 and d.vdc_id=c.vdc_id
 and c.key_version is null;

do $block$
begin
 if exists(select 1 from public.research_device_sync_challenges where key_version is null or key_version<1) then
  raise exception 'RESEARCH_SYNC_CHALLENGE_KEY_VERSION_BACKFILL_FAILED';
 end if;
end;
$block$;

alter table public.research_device_sync_challenges
 alter column key_version set not null;
alter table public.research_device_sync_challenges
 add constraint research_device_sync_challenges_key_version_positive
 check(key_version>0);

create index if not exists research_device_sync_challenges_device_key_version_idx
 on public.research_device_sync_challenges(device_registration_id,key_version,created_at desc);

create or replace function public.research_bind_sync_challenge_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
 v_key_version integer;
begin
 if tg_op='UPDATE' then
  if new.key_version is distinct from old.key_version then
   raise exception using errcode='55000',message='SYNC_CHALLENGE_KEY_VERSION_IMMUTABLE';
  end if;
  return new;
 end if;

 select d.key_version into v_key_version
 from public.research_device_registrations d
 where d.id=new.device_registration_id
  and d.vdc_id=new.vdc_id and d.user_id=new.user_id
  and d.status='active'
 for share;
 if not found or v_key_version is null or v_key_version<1 then
  raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
 end if;
 if new.key_version is not null and new.key_version<>v_key_version then
  raise exception using errcode='42501',message='CLIENT_KEY_VERSION_MISMATCH';
 end if;
 new.key_version:=v_key_version;
 return new;
end;
$function$;

revoke all on function public.research_bind_sync_challenge_key_version() from public,anon,authenticated;
drop trigger if exists research_sync_challenge_key_version_binding on public.research_device_sync_challenges;
create trigger research_sync_challenge_key_version_binding
 before insert or update of key_version on public.research_device_sync_challenges
 for each row execute function public.research_bind_sync_challenge_key_version();

comment on column public.research_device_sync_challenges.key_version is
 'Immutable server-selected device key version captured when the signed sync challenge is issued.';

commit;
