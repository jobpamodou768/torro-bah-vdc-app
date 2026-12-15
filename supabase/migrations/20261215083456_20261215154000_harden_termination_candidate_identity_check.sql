-- Use EXISTS for candidate identity checks so multiple linked login records
-- cannot make the self-approval guard depend on an arbitrary first row.

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,p_decision text,p_decision_reason text default null
)
returns text language plpgsql security definer set search_path=''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_updated_rows integer;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,'')))<10 then raise exception 'A written reason of at least 10 characters is required for rejection.'; end if;
 select * into v_request from public.vdc_officer_termination_requests where id=p_request_id for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status<>'pending' then raise exception 'This termination request has already been decided.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=v_request.appointment_id for update;
 if not found or v_appointment.status<>'approved' then raise exception 'The officer appointment is no longer active.'; end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then raise exception 'You are not authorised to decide officer termination requests.'; end if;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if exists(select 1 from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.id=auth.uid() and ua.account_status='active') then
  raise exception 'The appointed officer cannot decide their own termination.';
 end if;
 if p_decision='approved' then
  if v_appointment.role_id is not null then
   if v_appointment.role_assignment_id is null then raise exception 'The linked role assignment is missing. An administrator must reconcile the appointment before it can be ended.'; end if;
   update public.member_role_assignments set is_active=false,end_date=least(coalesce(end_date,current_date),current_date)
   where id=v_appointment.role_assignment_id and member_id=v_appointment.member_id and role_id=v_appointment.role_id and vdc_id=v_appointment.vdc_id;
   get diagnostics v_updated_rows=row_count;
   if v_updated_rows<>1 then raise exception 'The linked role assignment could not be safely deactivated. No termination was recorded.'; end if;
  end if;
  update public.vdc_officer_appointments set status='ended',end_date=least(coalesce(end_date,current_date),current_date),updated_at=now()
  where id=v_appointment.id and status='approved';
 end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'')
 where id=v_request.id and status='pending';
 return p_decision;
end;
$function$;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;
