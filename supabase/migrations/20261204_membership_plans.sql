-- Admin-configurable membership plans table, RLS policies, and default seed data.

CREATE TABLE IF NOT EXISTS public.membership_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text UNIQUE NOT NULL,
  label text NOT NULL,
  category text NOT NULL,
  fee numeric NOT NULL CHECK (fee >= 0),
  months integer NOT NULL CHECK (months >= 1),
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

ALTER TABLE public.membership_plans ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Allow authenticated select access"
  ON public.membership_plans
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Allow authenticated insert access"
  ON public.membership_plans
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "Allow authenticated update access"
  ON public.membership_plans
  FOR UPDATE
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Allow authenticated delete access"
  ON public.membership_plans
  FOR DELETE
  TO authenticated
  USING (true);

CREATE INDEX IF NOT EXISTS idx_membership_plans_sort_order
  ON public.membership_plans(sort_order, label);

INSERT INTO public.membership_plans (key, label, category, fee, months, is_active, sort_order)
VALUES
  ('Weight_Month', 'Weight Monthly', 'Weight', 600, 1, true, 1),
  ('Weight_Quarterly', 'Weight Quarterly', 'Weight', 1600, 3, true, 2),
  ('Weight_HalfYear', 'Weight Half-Yearly', 'Weight', 3200, 6, true, 3),
  ('Weight_Yearly', 'Weight Yearly', 'Weight', 6500, 12, true, 4),
  ('Cardio_Weight_Month', 'Cardio + Weight Monthly', 'Cardio + Weight', 800, 1, true, 5),
  ('Cardio_Weight_Quarterly', 'Cardio + Weight Quarterly', 'Cardio + Weight', 2100, 3, true, 6),
  ('Cardio_Weight_HalfYear', 'Cardio + Weight Half-Yearly', 'Cardio + Weight', 4400, 6, true, 7),
  ('Cardio_Weight_Yearly', 'Cardio + Weight Yearly', 'Cardio + Weight', 8600, 12, true, 8)
ON CONFLICT (key) DO NOTHING;
