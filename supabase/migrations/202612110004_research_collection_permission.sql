-- Explicit Research collection capability for formally assigned enumerators.
-- Possessing this role permission is necessary but never sufficient: every
-- collection operation also rechecks the active assignment, authorised
-- fieldwork window, approved instrument, consent and approved device.
begin;

insert into public.permissions(permission_code,permission_name,description)
values (
 'collect_research',
 'Collect Research',
 'Collect responses only under an active, approved enumerator assignment and fieldwork authorisation.'
)
on conflict(permission_code) do update
 set permission_name=excluded.permission_name,
     description=excluded.description;

insert into public.roles(role_code,is_active)
values ('research_enumerator',true)
on conflict(role_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from public.roles r
join public.permissions p on p.permission_code='collect_research'
where r.role_code='research_enumerator'
on conflict do nothing;

commit;
