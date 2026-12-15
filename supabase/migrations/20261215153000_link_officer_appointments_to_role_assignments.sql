-- Link each official officer appointment to the exact role-assignment row created
-- when that appointment is approved. Termination must never guess by member/role.

alter table public.vdc_officer_appointments add column if not exists role_assignment_id uuid;
do $$ begin
 if not exists(select 1 from pg_constraint where conrelid='public.vdc_officer_appointments'::regclass and conname='vdc_officer_appointments_role_assignment_id_fkey') then
  alter table public.vdc_officer_appointments add constraint vdc_officer_appointments_role_assignment_id_fkey foreign key(role_assignment_id) references public.member_role_assignments(id) on delete restrict;
 end if;
end $$;
create unique index if not exists vdc_officer_appointments_role_assignment_id_uidx on public.vdc_officer_appointments(role_assignment_id) where role_assignment_id is not null;

with matches as (
 select a.id appointment_id,(array_agg(mra.id))[1] role_assignment_id,count(*) match_count
 from public.vdc_officer_appointments a join public.member_role_assignments mra
 on mra.member_id=a.member_id and mra.role_id=a.role_id and mra.vdc_id=a.vdc_id
 and position(('Approved appointment: '||a.id::text) in coalesce(mra.notes,''))>0
 where a.record_scope='official' and a.status='approved' and a.role_id is not null and a.role_assignment_id is null
 group by a.id having count(*)=1
)
update public.vdc_officer_appointments a set role_assignment_id=m.role_assignment_id from matches m where a.id=m.appointment_id;

create or replace function public.record_officer_appointment_decision(p_appointment_id uuid,p_decision text,p_comments text default null)
returns text language plpgsql security definer set search_path=''
as $function$
declare v_appointment public.vdc_officer_appointments%rowtype; v_role_assignment_id uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=p_appointment_id for update;
 if not found then raise exception 'Appointment request not found'; end if;
 if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then raise exception 'You are not authorised to approve officer appointments'; end if;
 if v_appointment.status<>'pending' then raise exception 'This appointment is no longer pending'; end if;
 if v_appointment.appointed_by=auth.uid() then raise exception 'You cannot approve your own appointment request'; end if;
 if exists(select 1 from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.id=auth.uid()) then raise exception 'The appointed candidate cannot approve their own appointment'; end if;
 if p_decision='approved' then
  if not exists(select 1 from public.members m where m.id=v_appointment.member_id and m.vdc_id=v_appointment.vdc_id and m.status='approved') then raise exception 'The candidate is no longer an approved member of this VDC'; end if;
  if v_appointment.role_id is not null and not exists(select 1 from public.roles r where r.id=v_appointment.role_id and r.is_active=true and r.role_code<>'system_admin') then raise exception 'The selected application role is no longer eligible for appointment'; end if;
  if v_appointment.custom_position_id is not null and not exists(select 1 from public.vdc_custom_positions cp where cp.id=v_appointment.custom_position_id and cp.vdc_id=v_appointment.vdc_id and cp.is_active=true) then raise exception 'The selected custom position is no longer active in this VDC'; end if;
 end if;
 if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then raise exception 'A written rejection reason is required'; end if;
 update public.vdc_officer_appointments set status=p_decision,approved_by=auth.uid(),approved_at=now(),approval_notes=nullif(btrim(p_comments),''),updated_at=now() where id=p_appointment_id;
 if p_decision='approved' and v_appointment.role_id is not null and v_appointment.record_scope='official' then
  insert into public.member_role_assignments(member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
  values(v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,v_appointment.start_date,v_appointment.end_date,true,
   concat_ws(E'\\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text))
  returning id into v_role_assignment_id;
  update public.vdc_officer_appointments set role_assignment_id=v_role_assignment_id,updated_at=now() where id=v_appointment.id;
 end if;
 return p_decision;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(p_request_id uuid,p_decision text,p_decision_reason text default null)
returns text language plpgsql security definer set search_path=''
as $function$
declare v_request public.vdc_officer_termination_requests%rowtype; v_appointment public.vdc_officer_appointments%rowtype; v_candidate_user uuid; v_updated_rows integer;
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
 select ua.id into v_candidate_user from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.account_status='active' limit 1;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if v_candidate_user=auth.uid() then raise exception 'The appointed officer cannot decide their own termination.'; end if;
 if p_decision='approved' then
  if v_appointment.role_id is not null then
   if v_appointment.role_assignment_id is null then raise exception 'The linked role assignment is missing. An administrator must reconcile the appointment before it can be ended.'; end if;
   update public.member_role_assignments set is_active=false,end_date=least(coalesce(end_date,current_date),current_date)
   where id=v_appointment.role_assignment_id and member_id=v_appointment.member_id and role_id=v_appointment.role_id and vdc_id=v_appointment.vdc_id;
   get diagnostics v_updated_rows=row_count;
   if v_updated_rows<>1 then raise exception 'The linked role assignment could not be safely deactivated. No termination was recorded.'; end if;
  end if;
  update public.vdc_officer_appointments set status='ended',end_date=least(coalesce(end_date,current_date),current_date),updated_at=now() where id=v_appointment.id and status='approved';
 end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'') where id=v_request.id and status='pending';
 return p_decision;
end;
$function$;

revoke all on function public.record_officer_appointment_decision(uuid,text,text) from public,anon;
grant execute on function public.record_officer_appointment_decision(uuid,text,text) to authenticated;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;
