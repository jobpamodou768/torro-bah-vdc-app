-- Stable option identifiers and question-answer validation contract.
-- Disposable PostgreSQL only; no response tables or capture RPC are created.
do $test$
declare
 v_legacy jsonb := '[{"id":"water_source","label":"Main water source?","type":"single_choice","required":true,"options":["Piped","Well","Borehole"]}]'::jsonb;
 v_explicit jsonb := '[{"id":"water_source","label":"Main water source?","type":"single_choice","required":true,"options":[{"id":"piped_network","label":"Piped"},{"id":"protected_well","label":"Well"}]}]'::jsonb;
 v_normalized jsonb; v_question jsonb; v_option_id text; v_digest_a text; v_digest_b text;
begin
 v_normalized:=public.research_normalize_question_schema(v_legacy);
 v_question:=v_normalized->0;
 if jsonb_typeof(v_question->'options'->0)<>'object'
  or v_question->'options'->0->>'id' is distinct from 'opt_'||substr(md5('Piped'),1,24)
  or v_question->'options'->0->>'label' is distinct from 'Piped' then
  raise exception 'Legacy option labels were not converted to deterministic stable option identifiers';
 end if;
 if not public.research_validate_question_schema(v_legacy) then
  raise exception 'Legacy string options did not pass safe normalization and validation';
 end if;

 if public.research_validate_question_schema(
  '[{"id":"missing_type","label":"Question without a type","required":true}]'::jsonb) then
  raise exception 'Missing question type was accepted'; end if;
 if public.research_validate_question_schema(
  '[{"id":"missing_required","label":"Question without required flag","type":"text"}]'::jsonb) then
  raise exception 'Missing required flag was accepted'; end if;
 if public.research_validate_question_schema(
  '[{"id":"null_type","label":"Question with null type","type":null,"required":true}]'::jsonb) then
  raise exception 'NULL question type was accepted'; end if;
 if public.research_validate_question_schema(
  '[{"id":"null_required","label":"Question with null required flag","type":"text","required":null}]'::jsonb) then
  raise exception 'NULL required flag was accepted'; end if;
 if public.research_validate_question_schema(
  '[{"id":"null_allow_decline","label":"Question with null decline flag","type":"text","required":true,"allow_decline":null}]'::jsonb) then
  raise exception 'NULL allow_decline flag was accepted'; end if;

 if not public.research_validate_question_answer(
  jsonb_build_object('type','single_choice','required',true,'options',v_legacy->0->'options'),
  to_jsonb('opt_'||substr(md5('Piped'),1,24))) then
  raise exception 'Immutable legacy string-option instrument could not validate its deterministic compatibility identifier';
 end if;
 if not public.research_validate_question_schema(v_explicit) then
  raise exception 'Explicit stable option identifiers were rejected';
 end if;
 v_question:=public.research_normalize_question_schema(v_explicit)->0;
 if v_question->'options'->0->>'id' is distinct from 'piped_network' then
  raise exception 'Explicit option identifier was not preserved';
 end if;
 v_option_id:=v_question->'options'->0->>'id';

 -- Explicit option IDs survive wording changes, while the immutable instrument
 -- digest changes to identify the changed approved questionnaire content.
 v_normalized:=public.research_normalize_question_schema(
  '[{"id":"water_source","label":"Main water source?","type":"single_choice","required":true,"options":[{"id":"piped_network","label":"Tap water"},{"id":"protected_well","label":"Well"}]}]'::jsonb);
 if v_normalized->0->'options'->0->>'id' is distinct from v_option_id then
  raise exception 'An explicit option identifier changed when its display label changed';
 end if;
 v_digest_a:=public.research_instrument_content_digest('OPT-CI','1.0','Option test',
  'Synthetic option identity digest test.',jsonb_build_array(v_question));
 v_digest_b:=public.research_instrument_content_digest('OPT-CI','1.0','Option test',
  'Synthetic option identity digest test.',jsonb_build_array(v_normalized->0));
 if v_digest_a=v_digest_b then
  raise exception 'Instrument digest did not change when a stable option display label changed';
 end if;
 v_normalized:=public.research_normalize_question_schema(
  '[{"id":"water_source","label":"Main water source?","type":"single_choice","required":true,"options":[{"id":"network_piped","label":"Piped"},{"id":"protected_well","label":"Well"}]}]'::jsonb);
 v_digest_b:=public.research_instrument_content_digest('OPT-CI','1.0','Option test',
  'Synthetic option identity digest test.',v_normalized->0);
 if v_digest_a=v_digest_b then
  raise exception 'Instrument digest did not change when a stable option identifier changed';
 end if;

 if public.research_validate_question_schema(
  '[{"id":"q_choice","label":"Choose one","type":"single_choice","required":true,"options":[{"id":"same","label":"A"},{"id":"same","label":"B"}]}]'::jsonb) then
  raise exception 'Duplicate option identifiers were accepted';
 end if;
 if public.research_validate_question_schema(
  '[{"id":"q_choice","label":"Choose one","type":"single_choice","required":true,"options":[{"id":"first","label":"Same"},{"id":"second","label":"Same"}]}]'::jsonb) then
  raise exception 'Duplicate option labels were accepted';
 end if;
 if public.research_validate_question_schema(
  '[{"id":"q_choice","label":"Choose one","type":"single_choice","required":true,"options":[{"id":"not valid","label":"A"},{"id":"second","label":"B"}]}]'::jsonb) then
  raise exception 'Malformed stable option identifier was accepted';
 end if;
 if public.research_validate_question_schema(
  '[{"id":"q_choice","label":"Choose one","type":"single_choice","required":true,"options":[{"id":"first","label":"A","value":"hidden"},{"id":"second","label":"B"}]}]'::jsonb) then
  raise exception 'Unrecognised option object property was accepted';
 end if;

 if not public.research_validate_question_answer(
  '{"id":"water_source","type":"single_choice","required":true,"options":[{"id":"piped_network","label":"Piped"}]}'::jsonb,
  '"piped_network"'::jsonb) then
  raise exception 'Valid single-choice option identifier was rejected';
 end if;
 if public.research_validate_question_answer(
  '{"id":"water_source","type":"single_choice","required":true,"options":[{"id":"piped_network","label":"Piped"}]}'::jsonb,
  '"Piped"'::jsonb) then
  raise exception 'Display label was accepted in place of stable option identifier';
 end if;
 if not public.research_validate_question_answer(
  '{"id":"water_sources","type":"multi_choice","required":true,"options":[{"id":"well","label":"Well"},{"id":"borehole","label":"Borehole"}]}'::jsonb,
  '["well","borehole"]'::jsonb) then
  raise exception 'Valid multi-choice option identifiers were rejected';
 end if;
 if public.research_validate_question_answer(
  '{"id":"water_sources","type":"multi_choice","required":true,"options":[{"id":"well","label":"Well"},{"id":"borehole","label":"Borehole"}]}'::jsonb,
  '["well","well"]'::jsonb) then
  raise exception 'Duplicate multi-choice answer was accepted';
 end if;
 if public.research_validate_question_answer(
  '{"id":"water_sources","type":"multi_choice","required":true,"options":[{"id":"well","label":"Well"}]}'::jsonb,
  '["unlisted"]'::jsonb) then
  raise exception 'Unlisted multi-choice answer was accepted';
 end if;
 if not public.research_validate_question_answer(
  '{"id":"count","type":"integer","required":true}'::jsonb,'12'::jsonb) then
  raise exception 'Valid integer answer was rejected';
 end if;
 if public.research_validate_question_answer(
  '{"id":"count","type":"integer","required":true}'::jsonb,'12.5'::jsonb) then
  raise exception 'Fractional integer answer was accepted';
 end if;
 if not public.research_validate_question_answer(
  '{"id":"service_date","type":"date","required":true}'::jsonb,'"2026-12-10"'::jsonb) then
  raise exception 'Valid ISO date answer was rejected';
 end if;
 if public.research_validate_question_answer(
  '{"id":"service_date","type":"date","required":true}'::jsonb,'"2026-02-30"'::jsonb) then
  raise exception 'Invalid calendar date was accepted';
 end if;
 if public.research_validate_question_answer(
  '{"id":"required_note","type":"text","required":true}'::jsonb,'""'::jsonb) then
  raise exception 'Blank required text answer was accepted';
 end if;
 if not public.research_validate_question_answer(
  '{"id":"optional_note","type":"text","required":false}'::jsonb,'""'::jsonb) then
  raise exception 'Blank optional text answer was rejected';
 end if;
end
$test$;

do $contract$
begin
 if to_regclass('public.research_response_submissions') is not null
  or to_regclass('public.research_response_answers') is not null
  or to_regclass('public.research_response_events') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb,text)') is not null then
  raise exception 'Questionnaire contract test must not create respondent-response storage or capture endpoints';
 end if;
end
$contract$;
