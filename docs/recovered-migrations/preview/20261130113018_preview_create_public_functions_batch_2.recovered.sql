-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113018
-- Ledger name: preview_create_public_functions_batch_2
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- REDACTED: fixed identifiers and/or personal membership details replaced with placeholders.
-- This redacted copy is intentionally NOT executable; consult the secured hosted ledger for controlled review.
CREATE OR REPLACE FUNCTION public.check_membership_verification()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    valid_approvals boolean;
    BEGIN
        IF NEW.application_status = 'approved' THEN
                SELECT EXISTS (
                            SELECT 1
                                        FROM public.membership_verifications s
                                                    JOIN public.membership_verifications c
                                                                  ON c.application_id = s.application_id
                                                                               AND c.verified_by <> s.verified_by
                                                                                           WHERE s.application_id = NEW.id
                                                                                                         AND s.officer_role = 'secretary'
                                                                                                                       AND s.decision = 'approved'
                                                                                                                                     AND c.officer_role = 'chairperson'
                                                                                                                                                   AND c.decision = 'approved'
                                                                                                                                                           ) INTO valid_approvals;
                                                                                                                                                                   IF NOT valid_approvals THEN
                                                                                                                                                                               RAISE EXCEPTION
                                                                                                                                                                                           'Approval requires separate Secretary and Chairperson approvals';
                                                                                                                                                                                                   END IF;
                                                                                                                                                                                                       END IF;
                                                                                                                                                                                                           RETURN NEW;
                                                                                                                                                                                                           END;
                                                                                                                                                                                                           $function$;
CREATE OR REPLACE FUNCTION public.create_financial_decision_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_request public.financial_payment_requests%rowtype;
  v_receipt_id uuid := gen_random_uuid();
  v_event_type text;
begin
  select * into v_request
  from public.financial_payment_requests
  where id = new.payment_request_id;
  if not found then
    raise exception 'Cannot create financial receipt: payment request not found.';
  end if;
  if new.decision = 'rejected' then
    v_event_type := 'request_rejected';
  elsif new.approval_stage = 'verification' then
    v_event_type := 'verification_completed';
  else
    v_event_type := 'approval_completed';
  end if;
  insert into public.financial_action_receipts (
    id, vdc_id, payment_request_id, receipt_number, event_type,
    actor_user_id, recipient_user_id, action_decision, action_comments,
    request_snapshot
  )
  values (
    v_receipt_id, new.vdc_id, new.payment_request_id,
    'TB-RCP-' || to_char(coalesce(new.decision_date, now()), 'YYYY') || '-' || upper(substr(replace(v_receipt_id::text, '-', ''), 1, 8)),
    v_event_type, new.officer_id, v_request.requested_by, new.decision, new.comments,
    jsonb_build_object(
      'request_number', v_request.request_number,
      'request_title', v_request.request_title,
      'purpose', v_request.purpose,
      'amount', v_request.amount,
      'currency', v_request.currency,
      'request_date', v_request.request_date,
      'required_date', v_request.required_date,
      'budget_reference', v_request.budget_reference,
      'requested_by', v_request.requested_by
    )
  );
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.create_financial_request_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_receipt_id uuid := gen_random_uuid();
begin
  insert into public.financial_action_receipts (
    id, vdc_id, payment_request_id, receipt_number, event_type,
    actor_user_id, recipient_user_id, request_snapshot
  )
  values (
    v_receipt_id, new.vdc_id, new.id,
    'TB-RCP-' || to_char(coalesce(new.created_at, now()), 'YYYY') || '-' || upper(substr(replace(v_receipt_id::text, '-', ''), 1, 8)),
    'request_submitted', new.requested_by, new.requested_by,
    jsonb_build_object(
      'request_number', new.request_number,
      'request_title', new.request_title,
      'purpose', new.purpose,
      'amount', new.amount,
      'currency', new.currency,
      'request_date', new.request_date,
      'required_date', new.required_date,
      'budget_reference', new.budget_reference,
      'requested_by', new.requested_by
    )
  );
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.decide_vdc_group_appointment(p_membership_id uuid, p_decision text, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
      DECLARE
        target_vdc uuid;
        BEGIN
          IF (SELECT auth.uid()) IS NULL THEN
              RAISE EXCEPTION 'Authentication required';
                END IF;
                  IF p_decision NOT IN ('approved', 'rejected') THEN
                      RAISE EXCEPTION 'Invalid appointment decision';
                        END IF;
                          SELECT vdc_id
                            INTO target_vdc
                              FROM public.vdc_group_members
                                WHERE id = p_membership_id
                                    AND approval_status = 'pending'
                                      FOR UPDATE;
                                        IF target_vdc IS NULL THEN
                                            RAISE EXCEPTION 'Pending appointment not found';
                                              END IF;
                                                IF NOT public.has_vdc_permission(
                                                    'approve_group_appointments',
                                                        target_vdc
                                                          ) THEN
                                                              RAISE EXCEPTION 'You are not authorised to approve appointments';
                                                                END IF;
                                                                  UPDATE public.vdc_group_members
                                                                    SET approval_status = p_decision,
                                                                          approved_by = (SELECT auth.uid()),
                                                                                approved_at = now(),
                                                                                      approval_notes = p_notes
                                                                                        WHERE id = p_membership_id
                                                                                            AND approval_status = 'pending';
                                                                                            END;
                                                                                            $function$;
CREATE OR REPLACE FUNCTION public.has_active_vdc_role(requested_role_code text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
          SELECT EXISTS (
                  SELECT 1
                          FROM public.member_role_assignments a
                                  JOIN public.members m ON m.id = a.member_id
                                          JOIN public.roles r ON r.id = a.role_id
                                                  WHERE m.user_id = (SELECT auth.uid())
                                                            AND m.vdc_id = a.vdc_id
                                                                      AND a.vdc_id = '[REDACTED_VDC_UUID]'
                                                                                AND m.status = 'approved'
                                                                                          AND a.is_active = true
                                                                                                    AND a.start_date <= CURRENT_DATE
                                                                                                              AND (
                                                                                                                            a.end_date IS NULL
                                                                                                                                          OR a.end_date >= CURRENT_DATE
                                                                                                                                                    )
                                                                                                                                                              AND r.is_active = true
                                                                                                                                                                        AND r.role_code = requested_role_code
                                                                                                                                                                            );
                                                                                                                                                                            $function$;
CREATE OR REPLACE FUNCTION public.has_permission(requested_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT EXISTS (
      SELECT 1
          FROM public.user_accounts ua
              JOIN public.members m ON m.id = ua.member_id
                  JOIN public.member_role_assignments mra
                        ON mra.member_id = ua.member_id
                             AND mra.vdc_id = m.vdc_id
                                 JOIN public.role_permissions rp ON rp.role_id = mra.role_id
                                     JOIN public.permissions p ON p.id = rp.permission_id
                                         WHERE ua.id = auth.uid()
                                               AND ua.account_status = 'active'
                                                     AND mra.is_active = TRUE
                                                           AND (mra.start_date IS NULL OR mra.start_date <= CURRENT_DATE)
                                                                 AND (mra.end_date IS NULL OR mra.end_date >= CURRENT_DATE)
                                                                       AND p.permission_code = requested_permission
                                                                         );
                                                                         $function$;
