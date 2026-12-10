-- Allow optional client-generated p_id in create_member_with_history RPC
-- so image uploads can use the exact member UUID in a single roundtrip.
DROP FUNCTION IF EXISTS public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text
);

CREATE OR REPLACE FUNCTION public.create_member_with_history(
  p_sr_no text,
  p_name text,
  p_phone_no text,
  p_membership_fees numeric,
  p_start_date timestamptz,
  p_due_date timestamptz,
  p_payment_date timestamptz,
  p_image_url text,
  p_raw_data jsonb,
  p_plan_name text DEFAULT NULL,
  p_id uuid DEFAULT NULL
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_member public.members;
BEGIN
  INSERT INTO public.members (
    id,
    sr_no,
    name,
    phone_no,
    membership_fees,
    start_date,
    due_date,
    payment_date,
    image_url,
    raw_data
  )
  VALUES (
    COALESCE(p_id, gen_random_uuid()),
    p_sr_no,
    p_name,
    p_phone_no,
    p_membership_fees,
    p_start_date,
    p_due_date,
    p_payment_date,
    p_image_url,
    COALESCE(p_raw_data, '{}'::jsonb)
  )
  RETURNING * INTO v_member;

  IF p_start_date IS NOT NULL AND p_due_date IS NOT NULL THEN
    INSERT INTO public.membership_history (
      member_id,
      start_date,
      end_date,
      payment_date,
      membership_fees,
      plan_name
    )
    VALUES (
      v_member.id,
      p_start_date,
      p_due_date,
      p_payment_date,
      p_membership_fees,
      COALESCE(NULLIF(trim(p_plan_name), ''), 'Initial Plan')
    );
  END IF;

  RETURN v_member;
END;
$$;
