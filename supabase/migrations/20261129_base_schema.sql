-- Base schema for core gym management tables (idempotent for fresh environments).

CREATE TABLE IF NOT EXISTS public.members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sr_no text UNIQUE,
  name text NOT NULL,
  phone_no text NOT NULL DEFAULT '',
  membership_fees numeric NOT NULL DEFAULT 0,
  start_date timestamptz,
  due_date timestamptz,
  payment_date timestamptz,
  image_url text,
  raw_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.membership_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  start_date timestamptz NOT NULL,
  end_date timestamptz NOT NULL,
  payment_date timestamptz,
  membership_fees numeric NOT NULL DEFAULT 0,
  plan_name text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.whatsapp_auth_state (
  id text PRIMARY KEY,
  data jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.due_reminder_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id uuid REFERENCES public.members(id) ON DELETE SET NULL,
  member_name text,
  phone text,
  due_date date,
  status text NOT NULL DEFAULT 'pending',
  error text,
  channel text,
  sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_auth_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.due_reminder_log ENABLE ROW LEVEL SECURITY;
