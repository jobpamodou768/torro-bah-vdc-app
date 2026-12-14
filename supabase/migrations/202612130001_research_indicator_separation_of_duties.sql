-- Keep statistical indicator authoring and independent review separated by VDC officer role.
-- The Secretary General prepares indicator definitions; the Chairperson reviews them.
-- Collection/device permissions remain unassigned and fieldwork remains separately gated.
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'manage_research_indicators'
where r.role_code = 'secretary_general'
on conflict (role_id, permission_id) do nothing;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'review_research_indicators'
where r.role_code = 'chairperson'
on conflict (role_id, permission_id) do nothing;
