-- DESIGN DRAFT ONLY — apply only after the research schema draft in a disposable database.
-- Fail-closed question storage classification and plaintext/ciphertext row guards.

begin;

alter table public.research_questions
 add column if not exists storage_classification text not null default 'protected_encrypted'
 check (storage_classification in ('aggregate_safe','protected_encrypted','sensitive_encrypted'));

-- Existing sensitive questions are always classified as sensitive-encrypted.
update public.research_questions
set storage_classification='sensitive_encrypted'
where is_sensitive=true and storage_classification<>'sensitive_encrypted';

create or replace function public.research_enforce_question_storage_classification()
returns trigger
language plpgsql
set search_path=''
as $function$
declare
 v_version_status text;
begin
 select qv.status into v_version_status
 from public.research_questionnaire_versions qv
 where qv.id=new.questionnaire_version_id and qv.vdc_id=new.vdc_id
 for share;

 if not found then
  raise exception using errcode='23503',message='QUESTIONNAIRE_VERSION_NOT_FOUND';
 end if;

 if tg_op='UPDATE' and v_version_status='published'
   and (new.storage_classification is distinct from old.storage_classification
     or new.is_sensitive is distinct from old.is_sensitive) then
  raise exception using errcode='55000',message='PUBLISHED_STORAGE_CLASSIFICATION_IMMUTABLE';
 end if;

 if new.is_sensitive then
  new.storage_classification := 'sensitive_encrypted';
 end if;

 if new.storage_classification='aggregate_safe'
   and (new.is_sensitive or new.response_type not in ('boolean','single_choice','multiple_choice')) then
  raise exception using errcode='23514',message='QUESTION_NOT_ELIGIBLE_FOR_AGGREGATE_SAFE_STORAGE';
 end if;

 if new.storage_classification='sensitive_encrypted' and not new.is_sensitive then
  raise exception using errcode='23514',message='SENSITIVE_CLASSIFICATION_REQUIRES_SENSITIVE_FLAG';
 end if;

 return new;
end;
$function$;

drop trigger if exists research_question_storage_classification_guard on public.research_questions;
create trigger research_question_storage_classification_guard
before insert or update of storage_classification,is_sensitive,response_type,questionnaire_version_id,vdc_id
on public.research_questions
for each row execute function public.research_enforce_question_storage_classification();

create or replace function public.research_guard_plaintext_response_storage()
returns trigger
language plpgsql
set search_path=''
as $function$
declare
 v_classification text;
begin
 select q.storage_classification into v_classification
 from public.research_questions q
 where q.id=new.question_id
  and q.vdc_id=new.vdc_id
  and q.questionnaire_version_id=new.questionnaire_version_id;

 if not found then
  raise exception using errcode='23503',message='RESPONSE_QUESTION_NOT_FOUND';
 end if;

 -- A status-only row for a non-answered protected/sensitive question
 -- contains no respondent answer. Actual answers remain ciphertext-only.
 if v_classification<>'aggregate_safe'
   and not (new.answer_status<>'answered' and new.answer_value is null) then
  raise exception using errcode='23514',message='PLAINTEXT_RESPONSE_STORAGE_FORBIDDEN';
 end if;

 return new;
end;
$function$;

drop trigger if exists research_plaintext_response_storage_guard on public.research_responses;
create trigger research_plaintext_response_storage_guard
before insert or update on public.research_responses
for each row execute function public.research_guard_plaintext_response_storage();

create or replace function public.research_guard_encrypted_response_storage()
returns trigger
language plpgsql
set search_path=''
as $function$
declare
 v_classification text;
begin
 select q.storage_classification into v_classification
 from public.research_questions q
 where q.id=new.question_id
  and q.vdc_id=new.vdc_id
  and q.questionnaire_version_id=new.questionnaire_version_id;

 if not found then
  raise exception using errcode='23503',message='RESPONSE_QUESTION_NOT_FOUND';
 end if;

 if v_classification not in ('protected_encrypted','sensitive_encrypted') then
  raise exception using errcode='23514',message='ENCRYPTED_RESPONSE_CLASSIFICATION_MISMATCH';
 end if;

 if v_classification='sensitive_encrypted'
   and (new.consent_confirmed is distinct from true or nullif(btrim(new.consent_purpose),'') is null
     or nullif(btrim(new.consent_scope),'') is null) then
  raise exception using errcode='23514',message='SENSITIVE_RESPONSE_CONSENT_REQUIRED';
 end if;

 return new;
end;
$function$;

drop trigger if exists research_encrypted_response_storage_guard on public.research_sensitive_responses;
create trigger research_encrypted_response_storage_guard
before insert or update on public.research_sensitive_responses
for each row execute function public.research_guard_encrypted_response_storage();

revoke all on function public.research_enforce_question_storage_classification() from public,anon,authenticated;
revoke all on function public.research_guard_plaintext_response_storage() from public,anon,authenticated;
revoke all on function public.research_guard_encrypted_response_storage() from public,anon,authenticated;

commit;
