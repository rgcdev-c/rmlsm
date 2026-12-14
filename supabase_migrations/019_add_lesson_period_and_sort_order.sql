-- Group lesson weeks by grading period (prelim, midterm, finalPeriod) and persist drag-and-drop week order.
ALTER TABLE public.lessons ADD COLUMN IF NOT EXISTS period TEXT DEFAULT 'prelim';
ALTER TABLE public.lessons ADD COLUMN IF NOT EXISTS sort_order INTEGER DEFAULT 0;
