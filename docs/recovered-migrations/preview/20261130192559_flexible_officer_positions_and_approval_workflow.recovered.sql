-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130192559
-- Ledger name: flexible_officer_positions_and_approval_workflow
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.vdc_custom_positions (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete cascade,
  position_name text not null check (length(btrim(position_name)) between 2 and 120),
  description text,
  is_active boolean not null default true,
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now()
);
create unique index if not exists vdc_custom_positions_name_uq
  on public.vdc_custom_positions (vdc_id, lower(btrim(position_name)));

create table if not exists public.vdc_officer_appointments (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete cascade,
  member_id uuid not null references public.members(id),
  role_id uuid references public.roles(id),
  custom_position_id uuid references public.vdc_custom_positions(id),
  start_date date not null default current_date,
  end_date date,
  appointment_reference text,
  notes text,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','ended')),
  appointed_by uuid not null default auth.uid() references auth.users(id),
  appointed_at timestamptz not null default now(),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  approval_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vdc_officer_appointments_one_position
    check ((role_id is not null)::int + (custom_position_id is not null)::int = 1),
  constraint vdc_officer_appointments_dates
    check (end_date is null or end_date >= start_date)
);
create index if not exists vdc_officer_appointments_vdc_status_idx
  on public.vdc_officer_appointments(vdc_id,status,start_date desc);
create index if not exists vdc_officer_appointments_member_idx
  on public.vdc_officer_appointments(member_id,start_date desc);

alter table public.vdc_custom_positions enable row level security;
alter table public.vdc_officer_appointments enable row level security;

drop policy if exists vdc_custom_positions_select on public.vdc_custom_positions;
create policy vdc_custom_positions_select on public.vdc_custom_positions
for select to authenticated using (public.has_vdc_permission('view_members',vdc_id));

drop policy if exists vdc_custom_positions_insert on public.vdc_custom_positions;
create policy vdc_custom_positions_insert on public.vdc_custom_positions
for insert to authenticated with check (
  public.has_vdc_permission('manage_members',vdc_id) and created_by=auth.uid()
);

drop policy if exists vdc_custom_positions_update on public.vdc_custom_positions;
create policy vdc_custom_positions_update on public.vdc_custom_positions
for update to authenticated using (public.has_vdc_permission('manage_members',vdc_id))
with check (public.has_vdc_permission('manage_members',vdc_id));

drop policy if exists vdc_officer_appointments_select on public.vdc_officer_appointments;
create policy vdc_officer_appointments_select on public.vdc_officer_appointments
for select to authenticated using (public.has_vdc_permission('view_members',vdc_id));

drop policy if exists vdc_officer_appointments_insert on public.vdc_officer_appointments;
create policy vdc_officer_appointments_insert on public.vdc_officer_appointments
for insert to authenticated with check (
  public.has_vdc_permission('manage_members',vdc_id)
  and appointed_by=auth.uid()
  and status='pending'
  and approved_by is null
  and approved_at is null
  and exists (select 1 from public.members m where m.id=member_id and m.vdc_id=vdc_id and m.status='approved')
  and (
    (role_id is not null and exists(select 1 from public.roles r where r.id=role_id and r.is_active=true and r.role_code<>'system_admin'))
    or
    (custom_position_id is not null and exists(select 1 from public.vdc_custom_positions p where p.id=custom_position_id and p.vdc_id=vdc_id and p.is_active=true))
  )
);

create or replace function public.record_officer_appointment_decision(
  p_appointment_id uuid,
  p_decision text,
  p_comments text default null
) returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_appointment public.vdc_officer_appointments%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;
  select * into v_appointment
  from public.vdc_officer_appointments
  where id=p_appointment_id
  for update;
  if not found then raise exception 'Appointment request not found'; end if;
  if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then
    raise exception 'You are not authorised to approve officer appointments';
  end if;
  if v_appointment.status <> 'pending' then raise exception 'This appointment is no longer pending'; end if;
  if v_appointment.appointed_by=auth.uid() then raise exception 'You cannot approve your own appointment request'; end if;
  if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then
    raise exception 'A written rejection reason is required';
  end if;
  update public.vdc_officer_appointments
  set status=p_decision, approved_by=auth.uid(), approved_at=now(),
      approval_notes=nullif(btrim(p_comments),''), updated_at=now()
  where id=p_appointment_id;
  if p_decision='approved' and v_appointment.role_id is not null then
    insert into public.member_role_assignments
      (member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
    values
      (v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,
       v_appointment.start_date,v_appointment.end_date,true,
       concat_ws(E'\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text));
  end if;
  return p_decision;
end;
$$;

revoke all on function public.record_officer_appointment_decision(uuid,text,text) from public, anon;
grant execute on function public.record_officer_appointment_decision(uuid,text,text) to authenticated;

grant select, insert, update on public.vdc_custom_positions to authenticated;
grant select, insert on public.vdc_officer_appointments to authenticated;

