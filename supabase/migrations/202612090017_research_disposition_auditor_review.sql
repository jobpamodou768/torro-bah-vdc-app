-- Auditor assessment stage for participant withdrawal cases.
-- This records a recommendation only; it cannot alter or delete respondent data.
begin;

insert into public.permissions(permission_code,permission_name,description)
values(
 'review_research_response_disposition',
 'Review Research Response Disposition',
 'Record an independent Auditor assessment of a participant withdrawal request for existing data.'
) on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='auditor' and p.permission_code='review_research_response_disposition'
on conflict do nothing;

create table if not exists public.research_response_disposition_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 case_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id),
 recommendation text not null check(recommendation in (
  'retain_restricted_pending_data_controller_decision',
  'consider_anonymisation_subject_to_legal_and_ethics_review',
  'consider_deletion_subject_to_legal_and_ethics_review',
  'insufficient_information_request_further_review'
 )),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 reviewed_at timestamptz not null default now(),
 unique(vdc_id,case_id),
 foreign key(case_id,vdc_id) references public.research_response_disposition_cases(id,vdc_id) on delete restrict
);

alter table public.research_response_disposition_events
 drop constraint if exists research_response_disposition_events_event_type_check;
alter table public.research_response_disposition_events
 add constraint research_response_disposition_events_event_type_check
 check(event_type in ('withdrawal_review_opened','auditor_review_recorded'));

alter table public.research_response_disposition_reviews enable row level security;
drop policy if exists research_response_disposition_reviews_read on public.research_response_disposition_reviews;
create policy research_response_disposition_reviews_read
 on public.research_response_disposition_reviews for select to authenticated
 using(public.has_vdc_permission('audit_research_history',vdc_id));

revoke all on public.research_response_disposition_reviews from public,anon,authenticated;
grant select on public.research_response_disposition_reviews to authenticated;

create or replace function public.research_response_disposition_review_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_DISPOSITION_REVIEW_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_disposition_review_immutable() from public,anon,authenticated;
drop trigger if exists research_response_disposition_reviews_immutable on public.research_response_disposition_reviews;
create trigger research_response_disposition_reviews_immutable
before update or delete on public.research_response_disposition_reviews
for each row execute function public.research_response_disposition_review_immutable();

create or replace function public.research_record_response_disposition_review(
 p_vdc_id uuid,p_case_id uuid,p_recommendation text,p_rationale text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_case public.research_response_disposition_cases%rowtype;
 v_review_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_response_disposition',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_AUDITOR_PERMISSION_REQUIRED';
 end if;
 if p_recommendation not in (
  'retain_restricted_pending_data_controller_decision',
  'consider_anonymisation_subject_to_legal_and_ethics_review',
  'consider_deletion_subject_to_legal_and_ethics_review',
  'insufficient_information_request_further_review'
 ) or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_REVIEW_INPUT_INVALID';
 end if;
 select * into v_case from public.research_response_disposition_cases
 where id=p_case_id and vdc_id=p_vdc_id for update;
 if not found or v_case.status<>'pending_review' then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_CASE_NOT_REVIEWABLE';
 end if;
 if v_case.opened_by=v_actor then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_INDEPENDENT_REVIEW_REQUIRED';
 end if;
 insert into public.research_response_disposition_reviews(
  vdc_id,case_id,reviewer_user_id,recommendation,rationale
 ) values(p_vdc_id,p_case_id,v_actor,p_recommendation,btrim(p_rationale))
 returning id into v_review_id;
 insert into public.research_response_disposition_events(
  vdc_id,case_id,actor_user_id,event_type,event_data
 ) values(p_vdc_id,p_case_id,v_actor,'auditor_review_recorded',
  jsonb_build_object('review_id',v_review_id,'recommendation',p_recommendation));
 return v_review_id;
end;$function$;

revoke all on function public.research_record_response_disposition_review(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_record_response_disposition_review(uuid,uuid,text,text) to authenticated;

commit;
