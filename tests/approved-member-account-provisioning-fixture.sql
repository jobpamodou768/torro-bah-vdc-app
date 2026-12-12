-- Disposable schema fixture for the approved-member account provisioning migration.
create schema if not exists auth;
create table auth.users (id uuid primary key);

create table public.members (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text,
  email text,
  category text,
  status text,
  residential_status text,
  current_residence text,
  registration_date date,
  source_application_id uuid,
  vdc_id uuid,
  user_id uuid
);
create unique index members_source_application_id_uidx
  on public.members(source_application_id)
  where source_application_id is not null;

create table public.user_accounts (
  id uuid primary key,
  member_id uuid unique,
  account_status text not null,
  status_reason text
);

create table public.membership_applications (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text,
  email text,
  category text not null,
  application_status text not null,
  residential_status text,
  current_residence text,
  applicant_user_id uuid,
  vdc_id uuid not null
);

-- Model the existing trigger binding; the migration under test replaces this function.
create or replace function public.register_approved_applicant()
returns trigger language plpgsql as $stub$
begin
  return new;
end;
$stub$;

create trigger applications_register_approved_member
after update of application_status on public.membership_applications
for each row execute function public.register_approved_applicant();

insert into auth.users(id) values
 ('00000000-0000-0000-0000-000000000101'),
 ('00000000-0000-0000-0000-000000000102');

-- Existing approved member used to verify the idempotent account backfill.
insert into public.members
  (id, full_name, status, user_id, vdc_id)
values
  ('00000000-0000-0000-0000-000000000201',
   'Existing approved member', 'approved',
   '00000000-0000-0000-0000-000000000101',
   '00000000-0000-0000-0000-000000000301');
