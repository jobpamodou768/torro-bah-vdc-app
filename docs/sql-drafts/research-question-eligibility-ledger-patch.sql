-- DESIGN PATCH ONLY — NOT A DEPLOYMENT MIGRATION.
-- Question eligibility ledger for Research & Statistics.
-- Apply only after reviewing the base schema/RPC drafts and testing on an
-- isolated Supabase branch. This file is intentionally outside supabase/migrations.
--
-- Purpose:
-- Preserve the server-evaluated conditional eligibility of each non-sensitive
-- question at the exact interview revision that is submitted. Missing response
-- rows must never be interpreted as hidden or as a zero-valued answer.
--
-- Important limitation:
-- The current route evaluator can establish whether a question is eligible by
-- conditional rules. It cannot prove that an enumerator actually displayed or
-- read an optional question. Therefore this patch records "eligible" rather
-- than claiming physical exposure. "not_reached" and "not_applicable_by_rule"
-- are deliberately not fabricated.

begin;

create table public.research_question_exposures (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 questionnaire_version_id uuid not null,
 question_id uuid not null,
 interview_revision_number integer not null check (interview_revision_number > 0),
 eligibility_status text not null
  check (eligibility_status in ('eligible','hidden_by_rule')),
 route_evaluator text not null default 'research_question_is_visible:v1',
 evaluated_at timestamptz not null default now(),
 created_at timestamptz not null default now(),
 unique (interview_id, question_id, interview_revision_number),
 foreign key (interview_id, vdc_id)
  references public.research_interviews(id, vdc_id) on delete restrict,
 foreign key (question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict
);

create index research_question_exposures_study_lookup
 on public.research_question_exposures
 (vdc_id, questionnaire_version_id, interview_revision_number, eligibility_status);

alter table public.research_question_exposures enable row level security;

comment on table public.research_question_exposures is
 'Append-only server-evaluated question eligibility ledger. Does not store answers or respondent identity.';

comment on column public.research_question_exposures.eligibility_status is
 'eligible means conditional rules allowed the question at submission; it does not prove the enumerator physically displayed it.';

-- This function is intended to be called only by the trusted submit RPC.
-- Do not grant EXECUTE to authenticated, anon or public. The caller must pass
-- the revision that submit_interview will commit (current revision + 1).
create or replace function public.research_capture_question_eligibility(
 p_interview_id uuid,
 p_submission_revision integer
)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
 v_inserted integer := 0;
begin
 if v_actor is null then
  raise exception using errcode='28000',message='AUTH_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;

 if not found then
  raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND';
 end if;

 if v_interview.enumerator_user_id<>v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;

 if v_interview.status not in ('draft','returned')
   or p_submission_revision<>v_interview.revision_number+1 then
  raise exception using errcode='40001',message='INVALID_ELIGIBILITY_CAPTURE_REVISION';
 end if;

 -- Only non-sensitive questions enter the general-purpose statistics ledger.
 -- Sensitive responses are never read or joined by this function.
 insert into public.research_question_exposures(
  vdc_id,interview_id,questionnaire_version_id,question_id,
  interview_revision_number,eligibility_status,route_evaluator,evaluated_at
 )
 select
  q.vdc_id,v_interview.id,q.questionnaire_version_id,q.id,
  p_submission_revision,
  case when public.research_question_is_visible(v_interview.id,q.id)
   then 'eligible' else 'hidden_by_rule' end,
  'research_question_is_visible:v1',now()
 from public.research_questions q
 where q.vdc_id=v_interview.vdc_id
  and q.questionnaire_version_id=v_interview.questionnaire_version_id
  and not q.is_sensitive
 on conflict (interview_id,question_id,interview_revision_number) do nothing;

 get diagnostics v_inserted = row_count;
 return v_inserted;
end;
$function$;

revoke all on public.research_question_exposures from public, anon, authenticated;
revoke execute on function public.research_capture_question_eligibility(uuid,integer)
 from public, anon, authenticated;

-- Required integration point inside public.research_submit_interview:
-- after all current consent, assignment, questionnaire and required-question
-- validations pass, but BEFORE the UPDATE that increments revision_number:
--
--   perform public.research_capture_question_eligibility(
--     v_interview.id, v_interview.revision_number + 1
--   );
--
-- Keep the exposure insert and interview status/revision update in the same
-- transaction. If submission fails, both must roll back. Add this call to the
-- submit RPC definition itself before promoting this patch.
--
-- Do not infer an exposure row for a question from a missing research_responses
-- row. For statistics, use the exposure ledger as the eligibility denominator
-- and the response row only to classify the answer/disposition.
--
-- Remaining release gates:
-- 1. Integrate the call into submit_interview and test rollback/idempotency.
-- 2. Add explicit revision history if returned interviews can change answers
--    after a prior submission; each submission revision must retain its own
--    exposure ledger.
-- 3. Test conditional show/hide/follow_up/skip_to and required-rule combinations.
-- 4. Confirm table ownership, RLS posture, grants and SECURITY DEFINER ownership
--    against the actual Supabase project before deployment.
-- 5. Implement the aggregate calculator using only verified interviews and
--    matching exposure revision; exclude sensitive questions and responses.
-- 6. Keep aggregate creation separate from disclosure review, approval and
--    publication. This patch does not publish or approve any statistics.

commit;
