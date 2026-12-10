-- Explicit, auditable grace window for uploading encrypted offline batches.
-- This does not extend fieldwork collection authority or create response storage.
begin;

alter table public.research_fieldwork_authorizations
  add column if not exists offline_upload_deadline_at timestamptz;

comment on column public.research_fieldwork_authorizations.offline_upload_deadline_at is
  'Optional explicit UTC deadline for uploading encrypted batches collected within the approved fieldwork and enumerator assignment windows. NULL means no post-expiry upload grace. Does not extend collection authority and does not override revocation or consent withdrawal.';

-- Remove the previous RPC signature so no caller can bypass the explicit-deadline contract.
revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text)
  from public, anon, authenticated;
drop function public.research_decide_fieldwork(uuid,uuid,boolean,text);

create function public.research_decide_fieldwork(
  p_vdc_id uuid,
  p_authorization_id uuid,
  p_authorize boolean,
  p_note text,
  p_offline_upload_deadline_at timestamptz default null
) returns uuid
language plpgsql
security definer
set search_path=''
as $function$
declare
  v_actor uuid:=auth.uid();
  v_request public.research_fieldwork_authorizations%rowtype;
begin
  if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
    raise exception using errcode='42501',message='FIELDWORK_DECISION_NOT_AUTHORISED';
  end if;

  if p_authorize is null
    or (not p_authorize and length(btrim(coalesce(p_note,'')))<5)
    or length(coalesce(p_note,''))>2000 then
    raise exception using errcode='22023',message='FIELDWORK_DECISION_NOTE_REQUIRED';
  end if;

  if not p_authorize and p_offline_upload_deadline_at is not null then
    raise exception using errcode='22023',message='UPLOAD_DEADLINE_NOT_ALLOWED_ON_REJECTION';
  end if;

  select * into v_request
  from public.research_fieldwork_authorizations
  where id=p_authorization_id and vdc_id=p_vdc_id and status='pending_review'
  for update;

  if not found then
    raise exception using errcode='22023',message='FIELDWORK_REQUEST_NOT_PENDING';
  end if;

  if v_request.requested_by=v_actor then
    raise exception using errcode='42501',message='FIELDWORK_SELF_AUTHORIZATION_NOT_ALLOWED';
  end if;

  if p_offline_upload_deadline_at is not null then
    if p_offline_upload_deadline_at <= now()
      or p_offline_upload_deadline_at <= ((v_request.fieldwork_end + 1)::timestamp at time zone 'UTC') then
      raise exception using errcode='22023',message='OFFLINE_UPLOAD_DEADLINE_MUST_BE_FUTURE_AND_AFTER_FIELDWORK_END_UTC';
    end if;
  end if;

  update public.research_fieldwork_authorizations
  set status=case when p_authorize then 'authorized' else 'rejected' end,
      decided_by=v_actor,
      decided_at=now(),
      decision_note=case when p_authorize then nullif(btrim(p_note),'') else null end,
      rejection_reason=case when not p_authorize then btrim(p_note) else null end,
      offline_upload_deadline_at=case when p_authorize then p_offline_upload_deadline_at else null end
  where id=p_authorization_id and vdc_id=p_vdc_id;

  insert into public.research_fieldwork_authorization_events(
    vdc_id,authorization_id,actor_user_id,event_type,event_data
  ) values (
    p_vdc_id,p_authorization_id,v_actor,
    case when p_authorize then 'authorized' else 'rejected' end,
    jsonb_build_object(
      'note',case when p_authorize then nullif(btrim(p_note),'') else null end,
      'reason',case when not p_authorize then btrim(p_note) else null end,
      'offline_upload_deadline_at',case when p_authorize then p_offline_upload_deadline_at else null end
    )
  );

  return p_authorization_id;
end;
$function$;

revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text,timestamptz)
  from public,anon,authenticated;
grant execute on function public.research_decide_fieldwork(uuid,uuid,boolean,text,timestamptz)
  to authenticated;

commit;
