-- Runtime application configuration table (replaces hardcoded non-secret URLs/presets in client source).

CREATE TABLE IF NOT EXISTS public.app_config (
  key text PRIMARY KEY,
  value text NOT NULL DEFAULT '',
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow authenticated select on app_config" ON public.app_config;
CREATE POLICY "Allow authenticated select on app_config"
  ON public.app_config
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "Allow authenticated insert on app_config" ON public.app_config;
CREATE POLICY "Allow authenticated insert on app_config"
  ON public.app_config
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

DROP POLICY IF EXISTS "Allow authenticated update on app_config" ON public.app_config;
CREATE POLICY "Allow authenticated update on app_config"
  ON public.app_config
  FOR UPDATE
  TO authenticated
  USING (true)
  WITH CHECK (true);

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

DROP TRIGGER IF EXISTS trg_app_config_set_updated_at ON public.app_config;
CREATE TRIGGER trg_app_config_set_updated_at
  BEFORE UPDATE ON public.app_config
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

INSERT INTO public.app_config (key, value)
VALUES
  ('whatsapp_backend_url', ''),
  ('default_sheet_url', ''),
  ('cloudinary_cloud_name', ''),
  ('cloudinary_upload_preset', '')
ON CONFLICT (key) DO NOTHING;
