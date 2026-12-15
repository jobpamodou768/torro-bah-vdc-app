-- Synthetic-only fixture for the public membership-card privacy regression.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

create table public.vdcs (id uuid primary key, vdc_name text not null);
create table public.members (
  id uuid primary key,
  status text not null,
  full_name text not null,
  membership_id text not null
);
create table public.membership_card_issues (
  id uuid primary key,
  card_serial text not null,
  vdc_id uuid not null references public.vdcs(id),
  member_id uuid not null references public.members(id),
  status text not null,
  verification_token uuid not null unique,
  issued_at timestamptz not null
);

insert into public.vdcs(id,vdc_name)
values ('10000000-0000-0000-0000-000000000001','Synthetic VDC');
insert into public.members(id,status,full_name,membership_id)
values ('20000000-0000-0000-0000-000000000002','approved','Private Synthetic Member','SYNTH-MEMBER-001');
insert into public.membership_card_issues(id,card_serial,vdc_id,member_id,status,verification_token,issued_at)
values ('30000000-0000-0000-0000-000000000003','SYNTH-CARD-001',
        '10000000-0000-0000-0000-000000000001',
        '20000000-0000-0000-0000-000000000002','active',
        '40000000-0000-0000-0000-000000000004',
        '2026-12-15 12:00:00+00');

grant usage on schema public to anon, authenticated, service_role;
