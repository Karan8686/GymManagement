-- Secure RLS policies, remove legacy Supabase Storage bucket, and add due_date index.

-- 1. Enable RLS on internal WhatsApp/reminder tables (service-role only by default)
ALTER TABLE public.whatsapp_auth_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.due_reminder_log ENABLE ROW LEVEL SECURITY;

-- 2. Replace public policies on public.members with authenticated-only policies
DROP POLICY IF EXISTS "Allow public read access" ON public.members;
DROP POLICY IF EXISTS "Allow public select access" ON public.members;
DROP POLICY IF EXISTS "Allow public insert access" ON public.members;
DROP POLICY IF EXISTS "Allow public update access" ON public.members;
DROP POLICY IF EXISTS "Allow public delete access" ON public.members;

CREATE POLICY "Allow authenticated select access"
  ON public.members
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Allow authenticated insert access"
  ON public.members
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "Allow authenticated update access"
  ON public.members
  FOR UPDATE
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Allow authenticated delete access"
  ON public.members
  FOR DELETE
  TO authenticated
  USING (true);

-- 3. Replace public policies on public.membership_history with authenticated-only policies
DROP POLICY IF EXISTS "Allow public read access" ON public.membership_history;
DROP POLICY IF EXISTS "Allow public select access" ON public.membership_history;
DROP POLICY IF EXISTS "Allow public insert access" ON public.membership_history;
DROP POLICY IF EXISTS "Allow public update access" ON public.membership_history;
DROP POLICY IF EXISTS "Allow public delete access" ON public.membership_history;

CREATE POLICY "Allow authenticated select access"
  ON public.membership_history
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Allow authenticated insert access"
  ON public.membership_history
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "Allow authenticated update access"
  ON public.membership_history
  FOR UPDATE
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Allow authenticated delete access"
  ON public.membership_history
  FOR DELETE
  TO authenticated
  USING (true);

-- 4. Add index on members(due_date) for expiry queries
-- (Note: Delete the empty 'member-images' bucket from Dashboard -> Storage UI; Supabase blocks direct SQL deletes on storage.buckets)
CREATE INDEX IF NOT EXISTS idx_members_due_date ON public.members(due_date);
