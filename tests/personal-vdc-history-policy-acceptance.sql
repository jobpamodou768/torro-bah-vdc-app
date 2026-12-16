do $test$
declare
  v_name text;
  v_expr text;
  v_expected text[] := array[
    'membership_applications_scoped_select',
    'vdc_officer_position_applications_select',
    'vdc_officer_termination_requests_select',
    'vdc_officer_vacancy_notifications_select_own'
  ];
begin
  foreach v_name in array v_expected loop
    select qual into v_expr from pg_policies
    where schemaname='public' and policyname=v_name and cmd='SELECT';
    if v_expr is null then
      raise exception 'FAIL: missing SELECT policy %',v_name;
    end if;
    if v_name='membership_applications_scoped_select' then
      if position('account_status' in v_expr)=0 or position('active' in v_expr)=0 then
        raise exception 'FAIL: membership application self-read lacks active account guard';
      end if;
    else
      if position('is_approved_vdc_member' in v_expr)=0 then
        raise exception 'FAIL: policy % lacks active approved VDC membership guard',v_name;
      end if;
    end if;
  end loop;
  raise notice 'PASS: all four personal VDC history SELECT policies enforce active account/VDC scope';
end;
$test$;
