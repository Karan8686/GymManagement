-- Allow authenticated users to read and reset (delete) sent reminder logs.

ALTER TABLE public.due_reminder_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow authenticated select on due_reminder_log" ON public.due_reminder_log;
CREATE POLICY "Allow authenticated select on due_reminder_log"
  ON public.due_reminder_log
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "Allow authenticated delete on due_reminder_log" ON public.due_reminder_log;
CREATE POLICY "Allow authenticated delete on due_reminder_log"
  ON public.due_reminder_log
  FOR DELETE
  TO authenticated
  USING (true);
