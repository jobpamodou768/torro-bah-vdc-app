-- Reject NULL request types and decisions explicitly.
-- SQL three-valued logic would otherwise allow NULL through a simple NOT IN test.

create or replace function public.request_officer_appointment_termination(
 p_appointment_id uuid,p_request_type text,p_reason text
)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_appointment public.vdc_officer_appointments%rowtype;
 v_request_id uuid;
 v_is_candidate boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_request_type is null or p_request_type not in ('resignation','removal') then raise exception 'Invalid termination request type.'; end if;
 if length(btrim(coalesce(p_reason,''))) < 10 then raise exception 'Please provide a meaningful written reason of at least 10 characters.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=p_appointment_id for update;
 if not found then raise exception 'Officer appointment not found.'; end if;
 if v_appointment.record_scope <> 'official' then raise exception 'Only official officer appointments can use this termination workflow.'; end if;
 if v_appointment.status <> 'approved' then raise exception 'Only an active approved appointment can be ended.'; end if;
 select exists(select 1 from public.user_accounts ua where ua.id=auth.uid() and ua.member_id=v_appointment.member_id and ua.account_status='active') into v_is_candidate;
 if p_request_type='resignation' then
   if not v_is_candidate then raise exception 'A resignation request must be submitted by the appointed officer.'; end if;
 else
   if v_is_candidate then raise exception 'The appointed officer cannot submit a removal request against their own appointment.'; end if;
   if not public.has_vdc_permission('manage_members',v_appointment.vdc_id) then raise exception 'You are not authorised to request an officer removal.'; end if;
 end if;
 if exists(select 1 from public.vdc_officer_termination_requests tr where tr.appointment_id=v_appointment.id and tr.status='pending') then raise exception 'A termination request is already awaiting a decision.'; end if;
 insert into public.vdc_officer_termination_requests(vdc_id,appointment_id,request_type,reason,original_appointment_end_date,requested_by)
 values(v_appointment.vdc_id,v_appointment.id,p_request_type,btrim(p_reason),v_appointment.end_date,auth.uid())
 returning id into v_request_id;
 return v_request_id;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,p_decision text,p_decision_reason text default null
)
returns text language plpgsql security definer set search_path=''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_candidate_user uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,''))) < 10 then raise exception 'A written reason of at least 10 characters is required for rejection.'; end if;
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
     where mra.member_id=v_appointment.member_id and mra.vdc_id=v_appointment.vdc_id and mra.role_id=v_appointment.role_id and mra.is_active=true
       and position(('Approved appointment: ' || v_appointment.id::text) in coalesce(mra.notes,'')) > 0;
   end if;
 end if;
 return p_decision;
end;
$function$;
