-- Security and data-integrity hardening:
-- 1. Table-level CHECK constraints on members and membership_history (NOT VALID for safe rollout)
-- 2. Harden bulk_upsert_members against date inversion and client-id PK collisions
-- 3. Prevent direct client-forged inserts into audit_logs
-- 4. Constrain app_config keys (single-tenant authenticated access is intentional for this owner-operated app)

-- 1. Table-level CHECK constraints
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_members_fees_non_negative'
  ) THEN
    ALTER TABLE public.members
      ADD CONSTRAINT chk_members_fees_non_negative
      CHECK (membership_fees >= 0) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_members_dates_valid'
  ) THEN
    ALTER TABLE public.members
      ADD CONSTRAINT chk_members_dates_valid
      CHECK (due_date IS NULL OR start_date IS NULL OR due_date >= start_date) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_membership_history_fees_non_negative'
  ) THEN
    ALTER TABLE public.membership_history
      ADD CONSTRAINT chk_membership_history_fees_non_negative
      CHECK (membership_fees >= 0) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_membership_history_dates_valid'
  ) THEN
    ALTER TABLE public.membership_history
      ADD CONSTRAINT chk_membership_history_dates_valid
      CHECK (end_date >= start_date) NOT VALID;
  END IF;
END
$$;

-- 2. Harden bulk_upsert_members RPC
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
  v_resolved_id uuid;
  v_plan_id uuid;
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
    v_plan_id := NULLIF(btrim(v_elem->>'plan_id'), '')::uuid;
    v_name := COALESCE(NULLIF(btrim(v_elem->>'name'), ''), 'Unknown');
    v_phone := public.normalize_phone(v_elem->>'phone_no');
    v_fees := GREATEST(COALESCE((v_elem->>'membership_fees')::numeric, 0), 0);
    v_start := NULLIF(v_elem->>'start_date', '')::timestamptz;
    v_due := NULLIF(v_elem->>'due_date', '')::timestamptz;
    v_payment := NULLIF(v_elem->>'payment_date', '')::timestamptz;
    v_image := NULLIF(v_elem->>'image_url', '');
    v_raw := COALESCE(v_elem->'raw_data', '{}'::jsonb);

    IF v_start IS NOT NULL AND v_due IS NOT NULL AND v_due < v_start THEN
      RAISE EXCEPTION 'due_date (%) cannot precede start_date (%) for member %', v_due, v_start, v_name;
    END IF;

    IF v_sr_no IS NOT NULL THEN
      -- Resolve target ID cleanly so a client-supplied v_id never collides with another row's PK
      SELECT id INTO v_resolved_id FROM public.members WHERE sr_no = v_sr_no;
      IF v_resolved_id IS NULL THEN
        IF v_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.members WHERE id = v_id) THEN
          v_resolved_id := v_id;
        ELSE
          v_resolved_id := gen_random_uuid();
        END IF;
      END IF;

      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data, plan_id
      )
      VALUES (
        v_resolved_id, v_sr_no, v_name, v_phone, v_fees,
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

REVOKE ALL ON FUNCTION public.bulk_upsert_members(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.bulk_upsert_members(jsonb) TO authenticated;

-- 3. Prevent direct client-forged inserts into public.audit_logs;
--    only SECURITY DEFINER functions/triggers or service_role may write audit rows.
DROP POLICY IF EXISTS "Allow authenticated insert on audit_logs" ON public.audit_logs;

-- 4. Restrict app_config keys to known configuration keys (single-tenant authenticated access
--    is intentional for this single-owner gym management application).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'chk_app_config_allowed_keys'
  ) THEN
    ALTER TABLE public.app_config
      ADD CONSTRAINT chk_app_config_allowed_keys
      CHECK (
        key IN (
          'whatsapp_backend_url',
          'default_sheet_url',
          'cloudinary_cloud_name',
          'cloudinary_upload_preset'
        )
      ) NOT VALID;
  END IF;
END
$$;

-- 5. Normalize phone helper: strip 00 IDD prefix and non-digits on <10-digit inputs
CREATE OR REPLACE FUNCTION public.normalize_phone(p_phone text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, pg_temp
AS $$
DECLARE
  v_digits text;
BEGIN
  v_digits := regexp_replace(COALESCE(p_phone, ''), '[^0-9]', '', 'g');
  IF length(v_digits) > 10 AND left(v_digits, 2) = '00' THEN
    v_digits := substr(v_digits, 3);
  END IF;
  IF length(v_digits) = 11 AND left(v_digits, 1) = '0' THEN
    v_digits := substr(v_digits, 2);
  END IF;
  IF length(v_digits) = 10 THEN
    RETURN '91' || v_digits;
  END IF;
  RETURN v_digits;
END;
$$;

-- 6. Deterministic ORDER BY is_active DESC, sort_order ASC on v_plan_id lookups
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
  p_id uuid DEFAULT NULL,
  p_plan_id uuid DEFAULT NULL
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_member public.members;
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

  INSERT INTO public.members (
    id, sr_no, name, phone_no, membership_fees,
    start_date, due_date, payment_date, image_url, raw_data, plan_id
  )
  VALUES (
    COALESCE(p_id, gen_random_uuid()),
    v_sr_no,
    btrim(p_name),
    public.normalize_phone(p_phone_no),
    p_membership_fees,
    p_start_date,
    p_due_date,
    p_payment_date,
    p_image_url,
    COALESCE(p_raw_data, '{}'::jsonb),
    v_plan_id
  )
  RETURNING * INTO v_member;

  IF p_start_date IS NOT NULL AND p_due_date IS NOT NULL THEN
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

CREATE OR REPLACE FUNCTION public.renew_member(
  p_member_id uuid,
  p_start_date timestamptz,
  p_due_date timestamptz,
  p_payment_date timestamptz,
  p_membership_fees numeric,
  p_plan_name text,
  p_raw_data jsonb,
  p_notes text DEFAULT NULL,
  p_plan_id uuid DEFAULT NULL
)
RETURNS public.members
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_member public.members;
  v_plan_id uuid;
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
    start_date = p_start_date,
    due_date = p_due_date,
    payment_date = p_payment_date,
    membership_fees = p_membership_fees,
    raw_data = COALESCE(p_raw_data, raw_data),
    plan_id = COALESCE(v_plan_id, plan_id)
  WHERE id = p_member_id
  RETURNING * INTO v_member;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member % not found', p_member_id;
  END IF;

  INSERT INTO public.membership_history (
    member_id, start_date, end_date, payment_date,
    membership_fees, plan_name, notes, plan_id
  )
  VALUES (
    v_member.id,
    p_start_date,
    p_due_date,
    p_payment_date,
    p_membership_fees,
    COALESCE(NULLIF(btrim(p_plan_name), ''), 'Membership Renewal'),
    p_notes,
    v_plan_id
  );

  RETURN v_member;
END;
$$;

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
    plan_id = COALESCE(v_plan_id, plan_id)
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
      plan_id = COALESCE(v_plan_id, plan_id)
    WHERE id = v_latest_history_id;
  END IF;

  RETURN v_member;
END;
$$;
