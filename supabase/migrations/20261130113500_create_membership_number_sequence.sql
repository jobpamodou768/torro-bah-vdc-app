-- Recreate the production membership-number sequence on a fresh environment.
CREATE SEQUENCE IF NOT EXISTS public.membership_number_seq
  AS bigint
  START WITH 1
  INCREMENT BY 1
  MINVALUE 1
  NO MAXVALUE
  CACHE 1;
