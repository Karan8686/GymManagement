-- Harden RPC permissions/search_path/validation, add atomic update & bulk upsert RPCs,
-- add updated_at triggers, and add missing query indexes.

-- 1. Harden create_member_with_history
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
SET search_path = public, pg_temp
AS $$
DECLARE
  v_member public.members;
  v_sr_no text;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = '' THEN
    RAISE EXCEPTION 'Member name cannot be empty';
  END IF;
  IF p_membership_fees IS NULL OR p_membership_fees < 0 THEN
    RAISE EXCEPTION 'Membership fees must be non-negative';
  END IF;
  IF p_start_date IS NOT NULL AND p_due_date IS NOT NULL AND p_due_date < p_start_date THEN
    RAISE EXCEPTION 'due_date (%) cannot precede start_date (%)', p_due_date, p_start_date;
  END IF;

  v_sr_no := NULLIF(btrim(p_sr_no), '');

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
    v_sr_no,
    btrim(p_name),
    COALESCE(btrim(p_phone_no), ''),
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
      COALESCE(NULLIF(btrim(p_plan_name), ''), 'Initial Plan')
    );
  END IF;

  RETURN v_member;
END;
$$;

REVOKE ALL ON FUNCTION public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) TO authenticated;

-- 2. Harden renew_member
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
SET search_path = public, pg_temp
AS $$
DECLARE
  v_member public.members;
BEGIN
  IF p_start_date IS NULL OR p_due_date IS NULL THEN
    RAISE EXCEPTION 'Renewal requires start_date and due_date';
  END IF;
  IF p_due_date < p_start_date THEN
    RAISE EXCEPTION 'due_date (%) cannot precede start_date (%)', p_due_date, p_start_date;
  END IF;
  IF p_membership_fees IS NULL OR p_membership_fees < 0 THEN
    RAISE EXCEPTION 'Membership fees must be non-negative';
  END IF;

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
    COALESCE(NULLIF(btrim(p_plan_name), ''), 'Membership Renewal'),
    p_notes
  );

  RETURN v_member;
END;
$$;

REVOKE ALL ON FUNCTION public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text
) TO authenticated;

-- 3. Atomic update_member_with_history_sync RPC (replaces 2-step _syncLatestMembershipHistory)
CREATE OR REPLACE FUNCTION public.update_member_with_history_sync(
  p_member_id uuid,
  p_sr_no text,
  p_name text,
  p_phone_no text,
  p_membership_fees numeric,
  p_start_date timestamptz,
  p_due_date timestamptz,
  p_payment_date timestamptz,
  p_image_url text,
  p_raw_data jsonb,
  p_plan_name text DEFAULT NULL
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_member public.members;
  v_latest_history_id uuid;
  v_sr_no text;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = '' THEN
    RAISE EXCEPTION 'Member name cannot be empty';
  END IF;
  IF p_membership_fees IS NULL OR p_membership_fees < 0 THEN
    RAISE EXCEPTION 'Membership fees must be non-negative';
  END IF;
  IF p_start_date IS NOT NULL AND p_due_date IS NOT NULL AND p_due_date < p_start_date THEN
    RAISE EXCEPTION 'due_date (%) cannot precede start_date (%)', p_due_date, p_start_date;
  END IF;

  v_sr_no := NULLIF(btrim(p_sr_no), '');

  UPDATE public.members
  SET
    sr_no = v_sr_no,
    name = btrim(p_name),
    phone_no = COALESCE(btrim(p_phone_no), ''),
    membership_fees = p_membership_fees,
    start_date = p_start_date,
    due_date = p_due_date,
    payment_date = p_payment_date,
    image_url = p_image_url,
    raw_data = COALESCE(p_raw_data, raw_data)
  WHERE id = p_member_id
  RETURNING * INTO v_member;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member % not found', p_member_id;
  END IF;

  SELECT id INTO v_latest_history_id
  FROM public.membership_history
  WHERE member_id = p_member_id
  ORDER BY created_at DESC, start_date DESC
  LIMIT 1;

  IF v_latest_history_id IS NOT NULL THEN
    UPDATE public.membership_history
    SET
      membership_fees = p_membership_fees,
      payment_date = p_payment_date,
      start_date = COALESCE(p_start_date, start_date),
      end_date = COALESCE(p_due_date, end_date),
      plan_name = COALESCE(NULLIF(btrim(p_plan_name), ''), plan_name)
    WHERE id = v_latest_history_id;
  END IF;

  RETURN v_member;
END;
$$;

REVOKE ALL ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text
) TO authenticated;

-- 4. Atomic bulk_upsert_members RPC
CREATE OR REPLACE FUNCTION public.bulk_upsert_members(p_members jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_elem jsonb;
  v_count integer := 0;
  v_sr_no text;
  v_id uuid;
  v_name text;
  v_phone text;
  v_fees numeric;
  v_start timestamptz;
  v_due timestamptz;
  v_payment timestamptz;
  v_image text;
  v_raw jsonb;
BEGIN
  IF p_members IS NULL OR jsonb_typeof(p_members) <> 'array' THEN
    RETURN 0;
  END IF;

  FOR v_elem IN SELECT * FROM jsonb_array_elements(p_members)
  LOOP
    v_sr_no := NULLIF(btrim(v_elem->>'sr_no'), '');
    v_id := NULLIF(btrim(v_elem->>'id'), '')::uuid;
    v_name := COALESCE(NULLIF(btrim(v_elem->>'name'), ''), 'Unknown');
    v_phone := COALESCE(btrim(v_elem->>'phone_no'), '');
    v_fees := GREATEST(COALESCE((v_elem->>'membership_fees')::numeric, 0), 0);
    v_start := NULLIF(v_elem->>'start_date', '')::timestamptz;
    v_due := NULLIF(v_elem->>'due_date', '')::timestamptz;
    v_payment := NULLIF(v_elem->>'payment_date', '')::timestamptz;
    v_image := NULLIF(v_elem->>'image_url', '');
    v_raw := COALESCE(v_elem->'raw_data', '{}'::jsonb);

    IF v_sr_no IS NOT NULL THEN
      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data
      )
      VALUES (
        COALESCE(v_id, gen_random_uuid()), v_sr_no, v_name, v_phone, v_fees,
        v_start, v_due, v_payment, v_image, v_raw
      )
      ON CONFLICT (sr_no) DO UPDATE SET
        name = EXCLUDED.name,
        phone_no = EXCLUDED.phone_no,
        membership_fees = EXCLUDED.membership_fees,
        start_date = EXCLUDED.start_date,
        due_date = EXCLUDED.due_date,
        payment_date = EXCLUDED.payment_date,
        image_url = COALESCE(EXCLUDED.image_url, public.members.image_url),
        raw_data = EXCLUDED.raw_data;
    ELSE
      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data
      )
      VALUES (
        COALESCE(v_id, gen_random_uuid()), NULL, v_name, v_phone, v_fees,
        v_start, v_due, v_payment, v_image, v_raw
      );
    END IF;

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.bulk_upsert_members(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.bulk_upsert_members(jsonb) TO authenticated;

-- 5. Reusable updated_at trigger function and triggers
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_members_set_updated_at ON public.members;
CREATE TRIGGER trg_members_set_updated_at
  BEFORE UPDATE ON public.members
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_membership_plans_set_updated_at ON public.membership_plans;
CREATE TRIGGER trg_membership_plans_set_updated_at
  BEFORE UPDATE ON public.membership_plans
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 6. Missing query indexes
CREATE INDEX IF NOT EXISTS idx_members_created_at_desc
  ON public.members (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_membership_history_member_dates
  ON public.membership_history (member_id, start_date DESC, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_due_reminder_log_status_member
  ON public.due_reminder_log (status, member_id, due_date);
