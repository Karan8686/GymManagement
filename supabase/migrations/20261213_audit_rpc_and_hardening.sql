-- Audit RPC write path, RPC hardening (bulk_upsert_members & update_member_with_history_sync),
-- query indexes, and due_reminder_log status constraint.

-- 1. SECURITY DEFINER RPC for authenticated clients to append audit_logs
--    (direct client INSERTs were removed in 20261212_security_and_constraints_hardening.sql).
CREATE OR REPLACE FUNCTION public.log_audit_event(
  p_action text,
  p_details text DEFAULT ''
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor_id uuid;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to log audit events';
  END IF;

  IF p_action IS NULL OR btrim(p_action) = '' THEN
    RAISE EXCEPTION 'Audit action cannot be empty';
  END IF;

  INSERT INTO public.audit_logs (actor_id, action, details)
  VALUES (v_actor_id, btrim(p_action), COALESCE(p_details, ''));
END;
$$;

REVOKE ALL ON FUNCTION public.log_audit_event(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_audit_event(text, text) TO authenticated;

-- 2. Harden bulk_upsert_members:
--    - Reject negative membership_fees instead of clamping to 0
--    - Guard invalid casts (uuid, numeric, timestamptz) with clear error messages
--    - Avoid TOCTOU SELECT+NOT EXISTS race before INSERT ... ON CONFLICT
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
  v_plan_id uuid;
  v_name text;
  v_phone text;
  v_fees numeric;
  v_fees_raw text;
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
    v_name := COALESCE(NULLIF(btrim(v_elem->>'name'), ''), 'Unknown');
    v_phone := public.normalize_phone(v_elem->>'phone_no');
    v_image := NULLIF(v_elem->>'image_url', '');
    v_raw := COALESCE(v_elem->'raw_data', '{}'::jsonb);

    BEGIN
      v_id := NULLIF(btrim(v_elem->>'id'), '')::uuid;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'Invalid id "%" for member %', v_elem->>'id', v_name;
    END;

    BEGIN
      v_plan_id := NULLIF(btrim(v_elem->>'plan_id'), '')::uuid;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'Invalid plan_id "%" for member %', v_elem->>'plan_id', v_name;
    END;

    v_fees_raw := NULLIF(btrim(v_elem->>'membership_fees'), '');
    IF v_fees_raw IS NULL THEN
      v_fees := 0;
    ELSE
      BEGIN
        v_fees := v_fees_raw::numeric;
      EXCEPTION
        WHEN invalid_text_representation OR numeric_value_out_of_range THEN
          RAISE EXCEPTION 'Invalid membership_fees "%" for member %', v_fees_raw, v_name;
      END;
      IF v_fees < 0 THEN
        RAISE EXCEPTION 'Membership fees must be non-negative (got %) for member %', v_fees, v_name;
      END IF;
    END IF;

    BEGIN
      v_start := NULLIF(btrim(v_elem->>'start_date'), '')::timestamptz;
    EXCEPTION
      WHEN invalid_text_representation OR datetime_field_overflow OR invalid_datetime_format THEN
        RAISE EXCEPTION 'Invalid start_date "%" for member %', v_elem->>'start_date', v_name;
    END;

    BEGIN
      v_due := NULLIF(btrim(v_elem->>'due_date'), '')::timestamptz;
    EXCEPTION
      WHEN invalid_text_representation OR datetime_field_overflow OR invalid_datetime_format THEN
        RAISE EXCEPTION 'Invalid due_date "%" for member %', v_elem->>'due_date', v_name;
    END;

    BEGIN
      v_payment := NULLIF(btrim(v_elem->>'payment_date'), '')::timestamptz;
    EXCEPTION
      WHEN invalid_text_representation OR datetime_field_overflow OR invalid_datetime_format THEN
        RAISE EXCEPTION 'Invalid payment_date "%" for member %', v_elem->>'payment_date', v_name;
    END;

    IF v_start IS NOT NULL AND v_due IS NOT NULL AND v_due < v_start THEN
      RAISE EXCEPTION 'due_date (%) cannot precede start_date (%) for member %', v_due, v_start, v_name;
    END IF;

    IF v_sr_no IS NOT NULL THEN
      BEGIN
        INSERT INTO public.members (
          id, sr_no, name, phone_no, membership_fees,
          start_date, due_date, payment_date, image_url, raw_data, plan_id
        )
        VALUES (
          COALESCE(v_id, gen_random_uuid()), v_sr_no, v_name, v_phone, v_fees,
          v_start, v_due, v_payment, v_image, v_raw, v_plan_id
        )
        ON CONFLICT (sr_no) DO UPDATE SET
          name = EXCLUDED.name,
          phone_no = EXCLUDED.phone_no,
          membership_fees = EXCLUDED.membership_fees,
          start_date = EXCLUDED.start_date,
          due_date = EXCLUDED.due_date,
          payment_date = EXCLUDED.payment_date,
          image_url = COALESCE(EXCLUDED.image_url, public.members.image_url),
          raw_data = EXCLUDED.raw_data,
          plan_id = COALESCE(EXCLUDED.plan_id, public.members.plan_id);
      EXCEPTION
        WHEN unique_violation THEN
          -- Client-supplied v_id collided with another row's PK for a new sr_no; retry with a fresh UUID.
          INSERT INTO public.members (
            id, sr_no, name, phone_no, membership_fees,
            start_date, due_date, payment_date, image_url, raw_data, plan_id
          )
          VALUES (
            gen_random_uuid(), v_sr_no, v_name, v_phone, v_fees,
            v_start, v_due, v_payment, v_image, v_raw, v_plan_id
          )
          ON CONFLICT (sr_no) DO UPDATE SET
            name = EXCLUDED.name,
            phone_no = EXCLUDED.phone_no,
            membership_fees = EXCLUDED.membership_fees,
            start_date = EXCLUDED.start_date,
            due_date = EXCLUDED.due_date,
            payment_date = EXCLUDED.payment_date,
            image_url = COALESCE(EXCLUDED.image_url, public.members.image_url),
            raw_data = EXCLUDED.raw_data,
            plan_id = COALESCE(EXCLUDED.plan_id, public.members.plan_id);
      END;
    ELSIF v_id IS NOT NULL THEN
      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data, plan_id
      )
      VALUES (
        v_id, NULL, v_name, v_phone, v_fees,
        v_start, v_due, v_payment, v_image, v_raw, v_plan_id
      )
      ON CONFLICT (id) DO UPDATE SET
        name = EXCLUDED.name,
        phone_no = EXCLUDED.phone_no,
        membership_fees = EXCLUDED.membership_fees,
        start_date = EXCLUDED.start_date,
        due_date = EXCLUDED.due_date,
        payment_date = EXCLUDED.payment_date,
        image_url = COALESCE(EXCLUDED.image_url, public.members.image_url),
        raw_data = EXCLUDED.raw_data,
        plan_id = COALESCE(EXCLUDED.plan_id, public.members.plan_id);
    ELSE
      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data, plan_id
      )
      VALUES (
        gen_random_uuid(), NULL, v_name, v_phone, v_fees,
        v_start, v_due, v_payment, v_image, v_raw, v_plan_id
      );
    END IF;

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.bulk_upsert_members(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.bulk_upsert_members(jsonb) TO authenticated;

-- 3. Fix update_member_with_history_sync:
--    - Do not preserve stale plan_id when switching to a custom/unlisted fee
--    - Create a membership_history row if none existed (when dates are present)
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
  p_plan_name text DEFAULT NULL,
  p_plan_id uuid DEFAULT NULL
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
  v_plan_id uuid;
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
  v_plan_id := COALESCE(
    p_plan_id,
    (
      SELECT id FROM public.membership_plans
      WHERE p_plan_name IS NOT NULL
        AND (lower(btrim(label)) = lower(btrim(p_plan_name))
             OR lower(btrim(key)) = lower(btrim(p_plan_name)))
      ORDER BY is_active DESC, sort_order ASC
      LIMIT 1
    )
  );

  UPDATE public.members
  SET
    sr_no = v_sr_no,
    name = btrim(p_name),
    phone_no = public.normalize_phone(p_phone_no),
    membership_fees = p_membership_fees,
    start_date = p_start_date,
    due_date = p_due_date,
    payment_date = p_payment_date,
    image_url = p_image_url,
    raw_data = COALESCE(p_raw_data, raw_data),
    plan_id = v_plan_id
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
      plan_name = COALESCE(NULLIF(btrim(p_plan_name), ''), plan_name),
      plan_id = v_plan_id
    WHERE id = v_latest_history_id;
  ELSIF p_start_date IS NOT NULL AND p_due_date IS NOT NULL THEN
    INSERT INTO public.membership_history (
      member_id, start_date, end_date, payment_date,
      membership_fees, plan_name, plan_id
    )
    VALUES (
      v_member.id,
      p_start_date,
      p_due_date,
      p_payment_date,
      p_membership_fees,
      COALESCE(NULLIF(btrim(p_plan_name), ''), 'Initial Plan'),
      v_plan_id
    );
  END IF;

  RETURN v_member;
END;
$$;

REVOKE ALL ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) TO authenticated;

-- 4. Missing query indexes & due_reminder_log.status CHECK constraint
CREATE INDEX IF NOT EXISTS idx_membership_history_member_created_start
  ON public.membership_history (member_id, created_at DESC, start_date DESC);

CREATE INDEX IF NOT EXISTS idx_members_name
  ON public.members (name);

CREATE INDEX IF NOT EXISTS idx_members_phone_no
  ON public.members (phone_no);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_due_reminder_log_status'
  ) THEN
    ALTER TABLE public.due_reminder_log
      ADD CONSTRAINT chk_due_reminder_log_status
      CHECK (status IN ('pending', 'sent', 'failed', 'skipped', 'cancelled')) NOT VALID;
  END IF;
END
$$;
