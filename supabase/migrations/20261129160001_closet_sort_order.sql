-- Add sort_order column to clothing_items for manual reordering
-- Default 0 means newest-first (created_at DESC) when sort_order is equal

ALTER TABLE public.clothing_items
  ADD COLUMN IF NOT EXISTS sort_order integer NOT NULL DEFAULT 0;

-- Composite index for user_id + sort_order (primary sort) + created_at (tiebreaker)
DROP INDEX IF EXISTS public.clothing_items_user_sort_idx;
CREATE INDEX clothing_items_user_sort_idx
  ON public.clothing_items (user_id, sort_order ASC, created_at DESC);