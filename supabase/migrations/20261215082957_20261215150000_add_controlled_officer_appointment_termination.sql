-- Controlled, independently decided officer appointment termination.
-- Requests are retained as audit history; direct authenticated writes are not allowed.

create table if not exists public.vdc_officer_termination_requests (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete cascade,
  appointment_id uuid not null references public.vdc_officer_appointments(id),
  request_type text not null check (request_type in ('resignation','removal')),
  reason text not null check (length(btrim(reason)) >= 10),
  original_appointment_end_date date,
  requested_by uuid not null references auth.users(id),
  requested_at timestamptz not null default now(),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  decided_by uuid references auth.users(id),
  decided_at timestamptz,
  decision_reason text,
  constraint vdc_officer_termination_decision_consistency check (
    (status = 'pending' and decided_by is null and decided_at is null)
    or
    (status in ('approved','rejected') and decided_by is not null and decided_at is not null)
  )
);

create index if not exists vdc_officer_termination_requests_vdc_status_idx
 on public.vdc_officer_termination_requests(vdc_id,status,requested_at desc);
create index if not exists vdc_officer_termination_requests_appointment_idx
 on public.vdc_officer_termination_requests(appointment_id,requested_at desc);

alter table public.vdc_officer_termination_requests enable row level security;
revoke all on public.vdc_officer_termination_requests from anon, authenticated;
grant select on public.vdc_officer_termination_requests to authenticated;

drop policy if exists vdc_officer_termination_requests_select on public.vdc_officer_termination_requests;
create policy vdc_officer_termination_requests_select
on public.vdc_officer_termination_requests
for select to authenticated
using (
 requested_by = (select auth.uid())
 or public.has_vdc_permission('view_members',vdc_id)
);

create or replace function public.request_officer_appointment_termination(
 p_appointment_id uuid,
 p_request_type text,
 p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_appointment public.vdc_officer_appointments%rowtype;
 v_request_id uuid;
 v_is_candidate boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_request_type not in ('resignation','removal') then raise exception 'Invalid termination request type.'; end if;
 if length(btrim(coalesce(p_reason,''))) < 10 then raise exception 'Please provide a meaningful written reason of at least 10 characters.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=p_appointment_id for update;
 if not found then raise exception 'Officer appointment not found.'; end if;
 if v_appointment.record_scope <> 'official' then raise exception 'Only official officer appointments can use this termination workflow.'; end if;
 if v_appointment.status <> 'approved' then raise exception 'Only an active approved appointment can be ended.'; end if;
 select exists (select 1 from public.user_accounts ua where ua.id=auth.uid() and ua.member_id=v_appointment.member_id and ua.account_status='active') into v_is_candidate;
 if p_request_type='resignation' then
   if not v_is_candidate then raise exception 'A resignation request must be submitted by the appointed officer.'; end if;
 else
   if v_is_candidate then raise exception 'The appointed officer cannot submit a removal request against their own appointment.'; end if;
   if not public.has_vdc_permission('manage_members',v_appointment.vdc_id) then raise exception 'You are not authorised to request an officer removal.'; end if;
 end if;
 if exists (select 1 from public.vdc_officer_termination_requests tr where tr.appointment_id=v_appointment.id and tr.status='pending') then
   raise exception 'A termination request is already awaiting a decision.';
 end if;
 insert into public.vdc_officer_termination_requests(vdc_id,appointment_id,request_type,reason,original_appointment_end_date,requested_by)
 values (v_appointment.vdc_id,v_appointment.id,p_request_type,btrim(p_reason),v_appointment.end_date,auth.uid())
 returning id into v_request_id;
 return v_request_id;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,
 p_decision text,
 p_decision_reason text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_candidate_user uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,''))) < 10 then
   raise exception 'A written reason of at least 10 characters is required for rejection.';
 end if;
 select * into v_request from public.vdc_officer_termination_requests where id=p_request_id for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status <> 'pending' then raise exception 'This termination request has already been decided.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=v_request.appointment_id for update;
 if not found or v_appointment.status <> 'approved' then raise exception 'The officer appointment is no longer active.'; end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then raise exception 'You are not authorised to decide officer termination requests.'; end if;
 select ua.id into v_candidate_user from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.account_status='active' limit 1;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if v_candidate_user=auth.uid() then raise exception 'The appointed officer cannot decide their own termination.'; end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'') where id=v_request.id and status='pending';
 if p_decision='approved' then
   update public.vdc_officer_appointments set status='ended',updated_at=now() where id=v_appointment.id and status='approved';
   if v_appointment.role_id is not null then
     update public.member_role_assignments mra set is_active=false
     where mra.member_id=v_appointment.member_id and mra.vdc_id=v_appointment.vdc_id
       and mra.role_id=v_appointment.role_id and mra.is_active=true
       and position(('Approved appointment: ' || v_appointment.id::text) in coalesce(mra.notes,'')) > 0;
   end if;
 end if;
 return p_decision;
end;
$function$;

revoke all on function public.request_officer_appointment_termination(uuid,text,text) from public,anon;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.request_officer_appointment_termination(uuid,text,text) to authenticated;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;
