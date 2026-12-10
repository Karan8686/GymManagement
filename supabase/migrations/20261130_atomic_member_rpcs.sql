-- Atomic Postgres RPCs for member creation and renewal with membership_history.

CREATE OR REPLACE FUNCTION public.create_member_with_history(
  p_sr_no text,
  p_name text,
  p_phone_no text,
  p_membership_fees numeric,
  p_start_date timestamptz,
  p_due_date timestamptz,
  p_payment_date timestamptz,
  p_image_url text,
  p_raw_data jsonb
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_member public.members;
BEGIN
  INSERT INTO public.members (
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
      'Initial Plan'
    );
  END IF;

  RETURN v_member;
END;
$$;

CREATE OR REPLACE FUNCTION public.renew_member(
  p_member_id uuid,
  p_start_date timestamptz,
  p_due_date timestamptz,
  p_payment_date timestamptz,
  p_membership_fees numeric,
  p_plan_name text,
  p_raw_data jsonb,
  p_notes text DEFAULT NULL
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_member public.members;
BEGIN
  UPDATE public.members
  SET
    start_date = p_start_date,
    due_date = p_due_date,
    payment_date = p_payment_date,
    membership_fees = p_membership_fees,
    raw_data = COALESCE(p_raw_data, raw_data)
  WHERE id = p_member_id
  RETURNING * INTO v_member;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member % not found', p_member_id;
  END IF;

  INSERT INTO public.membership_history (
    member_id,
    start_date,
    end_date,
    payment_date,
    membership_fees,
    plan_name,
    notes
  )
  VALUES (
    v_member.id,
    p_start_date,
    p_due_date,
    p_payment_date,
    p_membership_fees,
    COALESCE(p_plan_name, 'Membership Renewal'),
    p_notes
  );

  RETURN v_member;
END;
$$;

GRANT EXECUTE ON FUNCTION public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb
) TO authenticated;

GRANT EXECUTE ON FUNCTION public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text
) TO authenticated;
