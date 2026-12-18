-- Lessons can be linked to more than one classwork activity.
ALTER TABLE public.lessons ADD COLUMN IF NOT EXISTS related_activity_ids TEXT[] DEFAULT '{}'::TEXT[];
UPDATE public.lessons
SET related_activity_ids = ARRAY[related_activity_id]
WHERE related_activity_id IS NOT NULL
  AND related_activity_id <> ''
  AND (related_activity_ids IS NULL OR cardinality(related_activity_ids) = 0);
