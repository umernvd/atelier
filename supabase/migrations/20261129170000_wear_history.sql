-- Wear history logs: one row per item per day
-- Enables calendar heatmap, cost-per-wear, packing lists

CREATE TABLE IF NOT EXISTS public.wear_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_id uuid NOT NULL REFERENCES public.clothing_items(id) ON DELETE CASCADE,
  worn_at date NOT NULL DEFAULT current_date,
  occasion text,
  rating integer CHECK (rating BETWEEN 1 AND 5),
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, item_id, worn_at)
);

ALTER TABLE public.wear_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users manage own wears" ON public.wear_logs;
CREATE POLICY "Users manage own wears"
  ON public.wear_logs
  FOR ALL
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE INDEX IF NOT EXISTS wear_logs_user_date_idx
  ON public.wear_logs (user_id, worn_at DESC);

-- Helper view for cost-per-wear analytics
CREATE OR REPLACE VIEW public.wear_analytics AS
SELECT
  w.user_id,
  w.item_id,
  ci.category,
  ci.color,
  ci.fabric,
  ci.season,
  COUNT(w.id) AS wear_count,
  MIN(w.worn_at) AS first_worn,
  MAX(w.worn_at) AS last_worn,
  AVG(w.rating)::numeric(3,1) AS avg_rating
FROM public.wear_logs w
JOIN public.clothing_items ci ON ci.id = w.item_id
GROUP BY w.user_id, w.item_id, ci.category, ci.color, ci.fabric, ci.season;