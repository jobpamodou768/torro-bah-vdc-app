-- DRAFT ONLY: exact production function definitions, split batch 4.
-- Review SECURITY DEFINER, search_path, ownership and EXECUTE grants before applying.

CREATE OR REPLACE FUNCTION public.validate_payment_request_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    IF NEW.requested_for_member_id IS NOT NULL
           AND NOT EXISTS (
                      SELECT 1
                                 FROM public.members m
                                            WHERE m.id = NEW.requested_for_member_id
                                                         AND m.vdc_id = NEW.vdc_id
                                                                      AND m.status = 'approved'
                                                                             )
                                                                                 THEN
                                                                                         RAISE EXCEPTION
                                                                                                     'Selected member must be approved and belong to the same VDC.';
                                                                                                         END IF;

                                                                                                             RETURN NEW;
                                                                                                             END;
                                                                                                             $function$;

CREATE OR REPLACE FUNCTION public.validate_vdc_document_links()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
    IF NEW.payment_request_id IS NOT NULL
           AND NOT EXISTS (
                      SELECT 1
                                 FROM public.financial_payment_requests p
                                            WHERE p.id = NEW.payment_request_id
                                                         AND p.vdc_id = NEW.vdc_id
                                                                )
                                                                    THEN
                                                                            RAISE EXCEPTION 'Payment request must belong to the same VDC';
                                                                                END IF;

                                                                                    IF NEW.financial_transaction_id IS NOT NULL
                                                                                           AND NOT EXISTS (
                                                                                                      SELECT 1
                                                                                                                 FROM public.financial_transactions t
                                                                                                                            WHERE t.id = NEW.financial_transaction_id
                                                                                                                                         AND t.vdc_id = NEW.vdc_id
                                                                                                                                                )
                                                                                                                                                    THEN
                                                                                                                                                            RAISE EXCEPTION 'Financial transaction must belong to the same VDC';
                                                                                                                                                                END IF;

                                                                                                                                                                    RETURN NEW;
                                                                                                                                                                    END;
                                                                                                                                                                    $function$;

CREATE OR REPLACE FUNCTION public.validate_vdc_group_member_scope()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
                                                         DECLARE
                                                           group_vdc uuid;
                                                             member_vdc uuid;
                                                             BEGIN
                                                               SELECT g.vdc_id
                                                                 INTO group_vdc
                                                                   FROM public.vdc_groups g
                                                                     WHERE g.id = NEW.group_id;

                                                                       IF group_vdc IS NULL OR group_vdc <> NEW.vdc_id THEN
                                                                           RAISE EXCEPTION 'Group and membership VDC do not match';
                                                                             END IF;

                                                                               IF NEW.member_id IS NOT NULL THEN
                                                                                   SELECT m.vdc_id
                                                                                       INTO member_vdc
                                                                                           FROM public.members m
                                                                                               WHERE m.id = NEW.member_id;

                                                                                                   IF member_vdc IS NULL OR member_vdc <> NEW.vdc_id THEN
                                                                                                         RAISE EXCEPTION 'Member and group VDC do not match';
                                                                                                             END IF;
                                                                                                               END IF;

                                                                                                                 RETURN NEW;
                                                                                                                 END;
                                                                                                                 $function$;
