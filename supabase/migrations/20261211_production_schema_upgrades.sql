-- Production schema upgrades:
-- 1. plan_id FK + backfill (and image_url backfill)
-- 2. Phone normalization helper + backfill + RPC integration
-- 3. Updated RPCs with p_plan_id and phone normalization
-- 4. due_reminder_log deduplication + partial unique index
-- 5. Durable append-only public.audit_logs table

-- 1. Add plan_id FK to members and membership_history
ALTER TABLE public.members
  ADD COLUMN IF NOT EXISTS plan_id uuid REFERENCES public.membership_plans(id) ON DELETE SET NULL;

ALTER TABLE public.membership_history
  ADD COLUMN IF NOT EXISTS plan_id uuid REFERENCES public.membership_plans(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_members_plan_id ON public.members (plan_id);
CREATE INDEX IF NOT EXISTS idx_membership_history_plan_id ON public.membership_history (plan_id);

-- Backfill image_url from raw_data->>'Image' before list queries exclude raw_data
UPDATE public.members
SET image_url = NULLIF(btrim(raw_data->>'Image'), '')
WHERE (image_url IS NULL OR btrim(image_url) = '')
  AND NULLIF(btrim(raw_data->>'Image'), '') IS NOT NULL;

-- Backfill members.plan_id from raw_data keys first, then by fee match
UPDATE public.members m
SET plan_id = COALESCE(
  (
    SELECT p.id
    FROM public.membership_plans p
    WHERE (m.raw_data->>p.key) IS NOT NULL
      AND btrim(m.raw_data->>p.key) ~ '^[0-9]+(\.[0-9]+)?$'
      AND (btrim(m.raw_data->>p.key))::numeric > 0
    ORDER BY p.sort_order ASC, p.label ASC
    LIMIT 1
  ),
  (
    SELECT p.id
    FROM public.membership_plans p
    WHERE m.membership_fees > 0
      AND p.fee = m.membership_fees
    ORDER BY p.is_active DESC, p.sort_order ASC, p.label ASC
    LIMIT 1
  )
)
WHERE m.plan_id IS NULL;

-- Backfill membership_history.plan_id from plan_name, then by fee match
UPDATE public.membership_history h
SET plan_id = COALESCE(
  (
    SELECT p.id
    FROM public.membership_plans p
    WHERE h.plan_name IS NOT NULL
      AND (
        lower(btrim(p.label)) = lower(btrim(h.plan_name))
        OR lower(btrim(p.key)) = lower(btrim(h.plan_name))
      )
    ORDER BY p.sort_order ASC
    LIMIT 1
  ),
  (
    SELECT p.id
    FROM public.membership_plans p
    WHERE h.membership_fees > 0
      AND p.fee = h.membership_fees
    ORDER BY p.is_active DESC, p.sort_order ASC, p.label ASC
    LIMIT 1
  )
)
WHERE h.plan_id IS NULL;

-- 2. Phone normalization helper matching SharingUtils.normalizePhone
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
  IF length(v_digits) = 11 AND left(v_digits, 1) = '0' THEN
    v_digits := substr(v_digits, 2);
  END IF;
  IF length(v_digits) = 10 THEN
    RETURN '91' || v_digits;
  END IF;
  IF length(v_digits) > 10 THEN
    RETURN v_digits;
  END IF;
  RETURN COALESCE(btrim(p_phone), '');
END;
$$;

UPDATE public.members
SET phone_no = public.normalize_phone(phone_no)
WHERE length(regexp_replace(COALESCE(phone_no, ''), '[^0-9]', '', 'g')) >= 10
  AND phone_no IS DISTINCT FROM public.normalize_phone(phone_no);

-- 3. Update RPCs to accept p_plan_id and normalize phone_no
DROP FUNCTION IF EXISTS public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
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

REVOKE ALL ON FUNCTION public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid, uuid
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_member_with_history(
  text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid, uuid
) TO authenticated;

DROP FUNCTION IF EXISTS public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text
);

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

REVOKE ALL ON FUNCTION public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text, uuid
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.renew_member(
  uuid, timestamptz, timestamptz, timestamptz, numeric, text, jsonb, text, uuid
) TO authenticated;

DROP FUNCTION IF EXISTS public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text
);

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

REVOKE ALL ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_member_with_history_sync(
  uuid, text, text, text, numeric, timestamptz, timestamptz, timestamptz, text, jsonb, text, uuid
) TO authenticated;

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

    IF v_sr_no IS NOT NULL THEN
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
    ELSE
      INSERT INTO public.members (
        id, sr_no, name, phone_no, membership_fees,
        start_date, due_date, payment_date, image_url, raw_data, plan_id
      )
      VALUES (
        COALESCE(v_id, gen_random_uuid()), NULL, v_name, v_phone, v_fees,
        v_start, v_due, v_payment, v_image, v_raw, v_plan_id
      );
    END IF;

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- 4. Deduplicate existing sent reminder logs & add partial unique index
WITH ranked AS (
  SELECT
    id,
    ROW_NUMBER() OVER (
      PARTITION BY member_id, due_date
      ORDER BY sent_at DESC NULLS LAST, created_at DESC, id DESC
    ) AS rn
  FROM public.due_reminder_log
  WHERE status = 'sent'
    AND member_id IS NOT NULL
    AND due_date IS NOT NULL
)
DELETE FROM public.due_reminder_log d
USING ranked r
WHERE d.id = r.id
  AND r.rn > 1;

CREATE UNIQUE INDEX IF NOT EXISTS idx_due_reminder_log_sent_unique
  ON public.due_reminder_log (member_id, due_date)
  WHERE status = 'sent' AND member_id IS NOT NULL AND due_date IS NOT NULL;

-- 5. Durable append-only public.audit_logs table
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid NOT NULL DEFAULT auth.uid(),
  action text NOT NULL,
  details text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow authenticated select on audit_logs" ON public.audit_logs;
CREATE POLICY "Allow authenticated select on audit_logs"
  ON public.audit_logs
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "Allow authenticated insert on audit_logs" ON public.audit_logs;
CREATE POLICY "Allow authenticated insert on audit_logs"
  ON public.audit_logs
  FOR INSERT
  TO authenticated
  WITH CHECK (actor_id = auth.uid());

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at_desc
  ON public.audit_logs (created_at DESC);
