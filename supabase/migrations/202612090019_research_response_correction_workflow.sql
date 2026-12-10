-- Controlled, versioned corrections. Original answer rows remain immutable.
-- Requester: original assigned enumerator. Independent Auditor reviews.
-- Secretary General makes the final approval/rejection; approval appends a revision.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('request_research_response_correction','Request Research Response Correction',
  'Original assigned enumerator requests a reasoned correction to their own captured response.'),
 ('review_research_response_correction','Review Research Response Correction',
  'Auditor independently assesses a proposed respondent-answer correction.'),
 ('approve_research_response_correction','Approve Research Response Correction',
  'Secretary General independently approves or rejects a correction after Auditor review.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where (r.role_code='research_enumerator' and p.permission_code='request_research_response_correction')
   or (r.role_code='auditor' and p.permission_code='review_research_response_correction')
   or (r.role_code='secretary_general' and p.permission_code='approve_research_response_correction')
on conflict do nothing;

create table if not exists public.research_response_correction_requests (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 submission_id uuid not null,
 answer_id uuid not null,
 requester_user_id uuid not null references auth.users(id),
 proposed_answer jsonb not null check(jsonb_typeof(proposed_answer)<>'null'),
 reason text not null check(length(btrim(reason)) between 20 and 2000),
 requested_at timestamptz not null default now(),
 unique(id,vdc_id),
 foreign key(submission_id,vdc_id)
  references public.research_response_submissions(id,vdc_id) on delete restrict,
 foreign key(answer_id)
  references public.research_response_answers(id) on delete restrict
);

create table if not exists public.research_response_correction_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 request_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id),
 recommendation text not null check(recommendation in ('recommend_approval','recommend_rejection')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 reviewed_at timestamptz not null default now(),
 unique(vdc_id,request_id),
 foreign key(request_id,vdc_id)
  references public.research_response_correction_requests(id,vdc_id) on delete restrict
);

create table if not exists public.research_response_correction_decisions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 request_id uuid not null,
 decided_by uuid not null references auth.users(id),
 outcome text not null check(outcome in ('approved','rejected')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 decided_at timestamptz not null default now(),
 unique(vdc_id,request_id),
 foreign key(request_id,vdc_id)
  references public.research_response_correction_requests(id,vdc_id) on delete restrict
);

create table if not exists public.research_response_answer_revisions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 submission_id uuid not null,
 answer_id uuid not null,
 correction_request_id uuid not null,
 revision_number integer not null check(revision_number>0),
 answer_value jsonb not null check(jsonb_typeof(answer_value)<>'null'),
 applied_by uuid not null references auth.users(id),
 applied_at timestamptz not null default now(),
 unique(answer_id,revision_number),
 unique(correction_request_id),
 foreign key(submission_id,vdc_id)
  references public.research_response_submissions(id,vdc_id) on delete restrict,
 foreign key(answer_id)
  references public.research_response_answers(id) on delete restrict,
 foreign key(correction_request_id,vdc_id)
  references public.research_response_correction_requests(id,vdc_id) on delete restrict
);

create table if not exists public.research_response_correction_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 request_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in (
  'correction_requested','correction_reviewed','correction_approved',
  'correction_rejected','answer_revision_appended'
 )),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(request_id,vdc_id)
  references public.research_response_correction_requests(id,vdc_id) on delete restrict
);

create index if not exists research_response_correction_requests_submission_idx
 on public.research_response_correction_requests(vdc_id,submission_id,requested_at desc);
create index if not exists research_response_answer_revisions_answer_idx
 on public.research_response_answer_revisions(vdc_id,answer_id,revision_number desc);
create index if not exists research_response_correction_events_request_idx
 on public.research_response_correction_events(vdc_id,request_id,occurred_at);

alter table public.research_response_correction_requests enable row level security;
alter table public.research_response_correction_reviews enable row level security;
alter table public.research_response_correction_decisions enable row level security;
alter table public.research_response_answer_revisions enable row level security;
alter table public.research_response_correction_events enable row level security;

create policy research_response_correction_requests_read
 on public.research_response_correction_requests for select to authenticated using (
  requester_user_id=auth.uid()
  or public.has_vdc_permission('review_research_response_correction',vdc_id)
  or public.has_vdc_permission('approve_research_response_correction',vdc_id)
);
create policy research_response_correction_reviews_read
 on public.research_response_correction_reviews for select to authenticated using (
  public.has_vdc_permission('review_research_response_correction',vdc_id)
  or public.has_vdc_permission('approve_research_response_correction',vdc_id)
  or exists(select 1 from public.research_response_correction_requests r
   where r.id=request_id and r.vdc_id=research_response_correction_reviews.vdc_id
    and r.requester_user_id=auth.uid())
);
create policy research_response_correction_decisions_read
 on public.research_response_correction_decisions for select to authenticated using (
  public.has_vdc_permission('review_research_response_correction',vdc_id)
  or public.has_vdc_permission('approve_research_response_correction',vdc_id)
  or exists(select 1 from public.research_response_correction_requests r
   where r.id=request_id and r.vdc_id=research_response_correction_decisions.vdc_id
    and r.requester_user_id=auth.uid())
);
create policy research_response_answer_revisions_read
 on public.research_response_answer_revisions for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('review_research_response_correction',vdc_id)
  or exists(select 1 from public.research_response_submissions s
   join public.research_enumerator_assignments a
    on a.vdc_id=s.vdc_id and a.study_id=s.study_id
    and a.fieldwork_authorization_id=s.fieldwork_authorization_id
   join public.research_participant_consents c
    on c.id=s.consent_id and c.vdc_id=s.vdc_id
   where s.id=research_response_answer_revisions.submission_id
    and s.vdc_id=research_response_answer_revisions.vdc_id
    and s.enumerator_user_id=auth.uid() and a.enumerator_user_id=auth.uid()
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and c.consent_decision='agreed' and c.withdrawn_at is null
    and exists(select 1 from public.research_fieldwork_authorizations fw
     where fw.id=a.fieldwork_authorization_id and fw.vdc_id=a.vdc_id
      and fw.status='authorized' and current_date between fw.fieldwork_start and fw.fieldwork_end))
);
create policy research_response_correction_events_read
 on public.research_response_correction_events for select to authenticated using (
  public.has_vdc_permission('review_research_response_correction',vdc_id)
  or public.has_vdc_permission('approve_research_response_correction',vdc_id)
  or exists(select 1 from public.research_response_correction_requests r
   where r.id=request_id and r.vdc_id=research_response_correction_events.vdc_id
    and r.requester_user_id=auth.uid())
);

-- Do not grant access to the proposed answer column through ordinary table reads.
revoke all on public.research_response_correction_requests,
 public.research_response_correction_reviews,public.research_response_correction_decisions,
 public.research_response_answer_revisions,public.research_response_correction_events
 from public,anon,authenticated;
grant select(vdc_id,id,submission_id,answer_id,requester_user_id,reason,requested_at)
 on public.research_response_correction_requests to authenticated;
grant select on public.research_response_correction_reviews,
 public.research_response_correction_decisions,public.research_response_answer_revisions,
 public.research_response_correction_events to authenticated;

create or replace function public.research_response_correction_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_CORRECTION_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_correction_immutable() from public,anon,authenticated;
create trigger research_response_correction_requests_immutable
 before update or delete on public.research_response_correction_requests
 for each row execute function public.research_response_correction_immutable();
create trigger research_response_correction_reviews_immutable
 before update or delete on public.research_response_correction_reviews
 for each row execute function public.research_response_correction_immutable();
create trigger research_response_correction_decisions_immutable
 before update or delete on public.research_response_correction_decisions
 for each row execute function public.research_response_correction_immutable();
create trigger research_response_answer_revisions_immutable
 before update or delete on public.research_response_answer_revisions
 for each row execute function public.research_response_correction_immutable();
create trigger research_response_correction_events_immutable
 before update or delete on public.research_response_correction_events
 for each row execute function public.research_response_correction_immutable();

create or replace function public.research_response_correction_value_valid(
 p_question jsonb,p_value jsonb
) returns boolean language plpgsql immutable set search_path=''
as $function$
declare v_type text; v_options jsonb;
begin
 if p_question is null or p_value is null or jsonb_typeof(p_value)='null' then return false; end if;
 v_type:=p_question->>'type'; v_options:=p_question->'options';
 if v_type='text' then
  return jsonb_typeof(p_value)='string' and length(p_value#>>'{}')<=4000
   and (not coalesce((p_question->>'required')::boolean,false) or length(btrim(p_value#>>'{}'))>0);
 elsif v_type='integer' then
  return jsonb_typeof(p_value)='number' and (p_value#>>'{}') ~ '^-?(0|[1-9][0-9]*)$';
 elsif v_type='decimal' then
  return jsonb_typeof(p_value)='number';
 elsif v_type='boolean' then
  return jsonb_typeof(p_value)='boolean';
 elsif v_type='single_choice' then
  return jsonb_typeof(p_value)='string' and exists(
   select 1 from jsonb_array_elements(v_options) o where o#>>'{}'=p_value#>>'{}');
 elsif v_type='multi_choice' then
  return jsonb_typeof(p_value)='array' and jsonb_array_length(p_value) between 1 and 30
   and not exists(select 1 from jsonb_array_elements(p_value) a
    where jsonb_typeof(a)<>'string' or not exists(
     select 1 from jsonb_array_elements(v_options) o where o#>>'{}'=a#>>'{}'))
   and (select count(*) from jsonb_array_elements(p_value))=
       (select count(distinct a#>>'{}') from jsonb_array_elements(p_value) a);
 elsif v_type='date' then
  if jsonb_typeof(p_value)<>'string' or (p_value#>>'{}') !~ '^([0-9]{4})-([0-9]{2})-([0-9]{2})$' then return false; end if;
  begin perform (p_value#>>'{}')::date; return true; exception when others then return false; end;
 end if;
 return false;
end;$function$;
revoke all on function public.research_response_correction_value_valid(jsonb,jsonb) from public,anon,authenticated;

create or replace function public.research_request_response_correction(
 p_vdc_id uuid,p_submission_id uuid,p_answer_id uuid,p_proposed_answer jsonb,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid(); v_submission public.research_response_submissions%rowtype;
 v_answer public.research_response_answers%rowtype; v_auth public.research_fieldwork_authorizations%rowtype;
 v_assignment public.research_enumerator_assignments%rowtype; v_consent public.research_participant_consents%rowtype;
 v_question jsonb; v_request_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('request_research_response_correction',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_REQUEST_PERMISSION_REQUIRED';
 end if;
 if length(btrim(coalesce(p_reason,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_CORRECTION_REASON_INVALID';
 end if;
 select * into v_submission from public.research_response_submissions
 where id=p_submission_id and vdc_id=p_vdc_id and enumerator_user_id=v_actor for update;
 if not found then raise exception using errcode='42501',message='ONLY_ORIGINAL_ENUMERATOR_MAY_REQUEST_CORRECTION'; end if;
 select * into v_answer from public.research_response_answers
 where id=p_answer_id and submission_id=v_submission.id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_CORRECTION_ANSWER_NOT_FOUND'; end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=v_submission.fieldwork_authorization_id and vdc_id=p_vdc_id
  and status='authorized' and v_submission.submitted_at::date between fieldwork_start and fieldwork_end for share;
 if not found then raise exception using errcode='42501',message='RESEARCH_CORRECTION_FIELDWORK_NOT_ACTIVE'; end if;
 select * into v_assignment from public.research_enumerator_assignments
 where vdc_id=p_vdc_id and study_id=v_submission.study_id
  and fieldwork_authorization_id=v_submission.fieldwork_authorization_id
  and enumerator_user_id=v_actor and status='active'
  and v_submission.submitted_at::date between assignment_start and assignment_end for share;
 if not found then raise exception using errcode='42501',message='RESEARCH_CORRECTION_ENUMERATOR_ASSIGNMENT_NOT_ACTIVE'; end if;
 select * into v_consent from public.research_participant_consents
 where id=v_submission.consent_id and vdc_id=p_vdc_id
  and consent_decision='agreed' and withdrawn_at is null for share;
 if not found then raise exception using errcode='42501',message='RESEARCH_CORRECTION_ACTIVE_CONSENT_REQUIRED'; end if;
 select q.value into v_question from public.research_instruments i,
  lateral jsonb_array_elements(i.question_schema) as q(value)
 where i.id=v_submission.instrument_id and i.vdc_id=p_vdc_id
  and i.study_id=v_submission.study_id and i.instrument_version=v_submission.instrument_version
  and i.content_digest=v_submission.instrument_digest and q.value->>'id'=v_answer.question_id;
 if not found or v_answer.question_type is distinct from v_question->>'type'
  or not public.research_response_correction_value_valid(v_question,p_proposed_answer) then
  raise exception using errcode='22023',message='RESEARCH_CORRECTION_VALUE_DOES_NOT_MATCH_APPROVED_INSTRUMENT';
 end if;
 if exists(select 1 from public.research_response_correction_requests r
  where r.answer_id=v_answer.id and not exists(
   select 1 from public.research_response_correction_decisions d
   where d.request_id=r.id and d.vdc_id=r.vdc_id)) then
  raise exception using errcode='23505',message='RESEARCH_CORRECTION_ALREADY_PENDING';
 end if;
 insert into public.research_response_correction_requests(
  vdc_id,submission_id,answer_id,requester_user_id,proposed_answer,reason
 ) values(p_vdc_id,v_submission.id,v_answer.id,v_actor,p_proposed_answer,btrim(p_reason))
 returning id into v_request_id;
 insert into public.research_response_correction_events(vdc_id,request_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_request_id,v_actor,'correction_requested',
  jsonb_build_object('submission_id',v_submission.id,'question_id',v_answer.question_id));
 return v_request_id;
end;$function$;

create or replace function public.research_get_response_correction_value(p_vdc_id uuid,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_response_correction_requests%rowtype;
begin
 select * into v_request from public.research_response_correction_requests
 where id=p_request_id and vdc_id=p_vdc_id;
 if not found then raise exception using errcode='22023',message='RESEARCH_CORRECTION_REQUEST_NOT_FOUND'; end if;
 if v_actor<>v_request.requester_user_id
  and not public.has_vdc_permission('review_research_response_correction',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_VALUE_ACCESS_DENIED';
 end if;
 return v_request.proposed_answer;
end;$function$;

create or replace function public.research_review_response_correction(
 p_vdc_id uuid,p_request_id uuid,p_recommendation text,p_rationale text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_response_correction_requests%rowtype;
 v_review_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_response_correction',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_AUDITOR_PERMISSION_REQUIRED';
 end if;
 if p_recommendation not in ('recommend_approval','recommend_rejection')
  or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_CORRECTION_REVIEW_INPUT_INVALID';
 end if;
 select * into v_request from public.research_response_correction_requests
 where id=p_request_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_CORRECTION_REQUEST_NOT_FOUND'; end if;
 if v_actor=v_request.requester_user_id then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_INDEPENDENT_AUDITOR_REQUIRED';
 end if;
 insert into public.research_response_correction_reviews(vdc_id,request_id,reviewer_user_id,recommendation,rationale)
 values(p_vdc_id,p_request_id,v_actor,p_recommendation,btrim(p_rationale))
 returning id into v_review_id;
 insert into public.research_response_correction_events(vdc_id,request_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_request_id,v_actor,'correction_reviewed',
  jsonb_build_object('review_id',v_review_id,'recommendation',p_recommendation));
 return v_review_id;
end;$function$;

create or replace function public.research_decide_response_correction(
 p_vdc_id uuid,p_request_id uuid,p_outcome text,p_rationale text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid(); v_request public.research_response_correction_requests%rowtype;
 v_review public.research_response_correction_reviews%rowtype;
 v_answer public.research_response_answers%rowtype; v_decision_id uuid;
 v_revision_no integer; v_revision_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_response_correction',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_SECRETARY_GENERAL_PERMISSION_REQUIRED';
 end if;
 if p_outcome not in ('approved','rejected')
  or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_CORRECTION_DECISION_INPUT_INVALID';
 end if;
 select * into v_request from public.research_response_correction_requests
 where id=p_request_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_CORRECTION_REQUEST_NOT_FOUND'; end if;
 select * into v_review from public.research_response_correction_reviews
 where request_id=p_request_id and vdc_id=p_vdc_id;
 if not found then raise exception using errcode='22023',message='RESEARCH_CORRECTION_AUDITOR_REVIEW_REQUIRED'; end if;
 if v_actor in (v_request.requester_user_id,v_review.reviewer_user_id) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_INDEPENDENT_CONTROLLER_REQUIRED';
 end if;
 if p_outcome='approved' and v_review.recommendation<>'recommend_approval' then
  raise exception using errcode='42501',message='AUDITOR_MUST_RECOMMEND_APPROVAL_BEFORE_CONTROLLER_APPROVAL';
 end if;
 if p_outcome='approved' and not exists(
  select 1 from public.research_response_submissions s
  join public.research_participant_consents c
   on c.id=s.consent_id and c.vdc_id=s.vdc_id
  join public.research_fieldwork_authorizations fw
   on fw.id=s.fieldwork_authorization_id and fw.vdc_id=s.vdc_id
  join public.research_enumerator_assignments a
   on a.vdc_id=s.vdc_id and a.study_id=s.study_id
    and a.fieldwork_authorization_id=s.fieldwork_authorization_id
    and a.enumerator_user_id=s.enumerator_user_id
  where s.id=v_request.submission_id and s.vdc_id=p_vdc_id
   and c.consent_decision='agreed' and c.withdrawn_at is null
   and fw.status='authorized' and a.status='active'
   and s.submitted_at::date between fw.fieldwork_start and fw.fieldwork_end
   and s.submitted_at::date between a.assignment_start and a.assignment_end
 ) then
  raise exception using errcode='42501',message='RESEARCH_CORRECTION_APPROVAL_BLOCKED_BY_WITHDRAWAL_OR_REVOKED_AUTHORITY';
 end if;
 insert into public.research_response_correction_decisions(vdc_id,request_id,decided_by,outcome,rationale)
 values(p_vdc_id,p_request_id,v_actor,p_outcome,btrim(p_rationale))
 returning id into v_decision_id;
 if p_outcome='approved' then
  select * into v_answer from public.research_response_answers
  where id=v_request.answer_id and submission_id=v_request.submission_id and vdc_id=p_vdc_id for update;
  select coalesce(max(revision_number),0)+1 into v_revision_no
  from public.research_response_answer_revisions where answer_id=v_answer.id;
  insert into public.research_response_answer_revisions(
   vdc_id,submission_id,answer_id,correction_request_id,revision_number,answer_value,applied_by
  ) values(p_vdc_id,v_request.submission_id,v_answer.id,p_request_id,v_revision_no,
   v_request.proposed_answer,v_actor) returning id into v_revision_id;
  insert into public.research_response_correction_events(vdc_id,request_id,actor_user_id,event_type,event_data)
  values(p_vdc_id,p_request_id,v_actor,'answer_revision_appended',
   jsonb_build_object('revision_id',v_revision_id,'revision_number',v_revision_no,'question_id',v_answer.question_id));
 end if;
 insert into public.research_response_correction_events(vdc_id,request_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_request_id,v_actor,
  case when p_outcome='approved' then 'correction_approved' else 'correction_rejected' end,
  jsonb_build_object('decision_id',v_decision_id,'outcome',p_outcome));
 return v_decision_id;
end;$function$;

create or replace view public.research_response_effective_answers
with (security_invoker=true) as
select a.id,a.vdc_id,a.submission_id,a.question_id,a.question_label,a.question_type,
 coalesce(latest.answer_value,a.answer_value) as answer_value,
 coalesce(latest.revision_number,0) as revision_number,
 coalesce(latest.applied_at,a.created_at) as last_updated_at
from public.research_response_answers a
left join lateral (
 select r.answer_value,r.revision_number,r.applied_at
 from public.research_response_answer_revisions r
 where r.answer_id=a.id and r.vdc_id=a.vdc_id
 order by r.revision_number desc limit 1
) latest on true;

grant select on public.research_response_effective_answers to authenticated;

revoke all on function public.research_request_response_correction(uuid,uuid,uuid,jsonb,text) from public,anon,authenticated;
revoke all on function public.research_get_response_correction_value(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_review_response_correction(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_decide_response_correction(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_request_response_correction(uuid,uuid,uuid,jsonb,text) to authenticated;
grant execute on function public.research_get_response_correction_value(uuid,uuid) to authenticated;
grant execute on function public.research_review_response_correction(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_decide_response_correction(uuid,uuid,text,text) to authenticated;


-- Allow the original enumerator to retrieve their own validly captured records
-- for correction after the fieldwork date window closes. Consent must remain
-- active; revoked authorization and suspended/revoked assignment still block it.
create or replace function public.research_response_correction_enumerator_scope(
 p_vdc_id uuid,p_submission_id uuid
) returns boolean language sql stable security definer set search_path=''
as $function$
 select public.has_vdc_permission('request_research_response_correction',p_vdc_id)
  and exists(
   select 1 from public.research_response_submissions s
   join public.research_enumerator_assignments a
    on a.vdc_id=s.vdc_id and a.study_id=s.study_id
    and a.fieldwork_authorization_id=s.fieldwork_authorization_id
   join public.research_fieldwork_authorizations fw
    on fw.id=s.fieldwork_authorization_id and fw.vdc_id=s.vdc_id
   join public.research_participant_consents c
    on c.id=s.consent_id and c.vdc_id=s.vdc_id
   where s.id=p_submission_id and s.vdc_id=p_vdc_id
    and s.enumerator_user_id=auth.uid() and a.enumerator_user_id=auth.uid()
    and a.status='active'
    and s.submitted_at::date between a.assignment_start and a.assignment_end
    and fw.status='authorized'
    and s.submitted_at::date between fw.fieldwork_start and fw.fieldwork_end
    and c.consent_decision='agreed' and c.withdrawn_at is null
  );
$function$;
revoke all on function public.research_response_correction_enumerator_scope(uuid,uuid) from public,anon;
grant execute on function public.research_response_correction_enumerator_scope(uuid,uuid) to authenticated;

-- Replace the current-window enumerator read predicate with the historical,
-- submission-date predicate for the correction permission. Auditors retain
-- their existing read-only scope. This does not grant the Secretary General
-- or Chairperson raw response access.
drop policy if exists research_response_submissions_read on public.research_response_submissions;
create policy research_response_submissions_read on public.research_response_submissions
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.research_response_correction_enumerator_scope(vdc_id,id)
);
drop policy if exists research_response_answers_read on public.research_response_answers;
create policy research_response_answers_read on public.research_response_answers
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.research_response_correction_enumerator_scope(vdc_id,submission_id)
);
drop policy if exists research_response_events_read on public.research_response_events;
create policy research_response_events_read on public.research_response_events
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.research_response_correction_enumerator_scope(vdc_id,submission_id)
);
drop policy if exists research_response_answer_revisions_read on public.research_response_answer_revisions;
create policy research_response_answer_revisions_read
 on public.research_response_answer_revisions for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('review_research_response_correction',vdc_id)
  or public.research_response_correction_enumerator_scope(vdc_id,submission_id)
);

commit;
