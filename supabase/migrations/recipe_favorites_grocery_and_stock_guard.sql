-- ==============================================================================
-- Cook-Ed Migration: Recipe Favorites, Grocery List & Strict Atomic Stock Guard
-- 1. Adds is_favorite to public.recipes
-- 2. Creates public.grocery_items with household-aware RLS policies
-- 3. Updates public.deduct_pantry_stock to support pantry_id mapping and block
--    deduction atomically when any ingredient is missing or insufficient.
-- Safe to run on an existing Supabase project (idempotent).
-- ==============================================================================

-- 1. Add favorite flag to recipes
ALTER TABLE public.recipes
    ADD COLUMN IF NOT EXISTS is_favorite BOOLEAN NOT NULL DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_recipes_user_favorite
    ON public.recipes(user_id, is_favorite);

-- 2. Create grocery_items table (personal or household-shared)
CREATE TABLE IF NOT EXISTS public.grocery_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    household_id UUID REFERENCES public.households(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    normalized_name TEXT NOT NULL,
    quantity NUMERIC(10, 2) NOT NULL DEFAULT 1,
    unit TEXT NOT NULL DEFAULT 'pcs',
    category TEXT NOT NULL DEFAULT 'Other',
    is_checked BOOLEAN NOT NULL DEFAULT FALSE,
    source_recipe_title TEXT,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    updated_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

CREATE INDEX IF NOT EXISTS idx_grocery_user_id
    ON public.grocery_items(user_id);
CREATE INDEX IF NOT EXISTS idx_grocery_household_id
    ON public.grocery_items(household_id);
CREATE INDEX IF NOT EXISTS idx_grocery_normalized_name
    ON public.grocery_items(user_id, normalized_name);

ALTER TABLE public.grocery_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users and household members can manage grocery items" ON public.grocery_items;
CREATE POLICY "Users and household members can manage grocery items"
ON public.grocery_items FOR ALL
USING (
    auth.uid() = user_id
    OR (household_id IS NOT NULL AND public.is_household_member(household_id))
)
WITH CHECK (
    auth.uid() = user_id
    OR (household_id IS NOT NULL AND public.is_household_member(household_id))
);

-- 3. Strict atomic deduct_pantry_stock:
--    - Supports optional pantry_id inside p_items elements (for manual ingredient swaps)
--    - Pass 1 validates ALL items have adequate stock; if ANY is missing or short,
--      aborts immediately with success=false and deducts NOTHING.
--    - Pass 2 deducts all items and writes meal_cooking_logs.
CREATE OR REPLACE FUNCTION public.deduct_pantry_stock(
    p_user_id UUID,
    p_recipe_id UUID,
    p_recipe_title TEXT,
    p_servings INT,
    p_items JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    item RECORD;
    v_item_name TEXT;
    v_norm_name TEXT;
    v_deduct_amount NUMERIC;
    v_unit TEXT;
    v_pantry_id UUID;
    v_pantry_rec RECORD;
    v_deducted_count INT := 0;
    v_results JSONB := '[]'::jsonb;
    v_shortages JSONB := '[]'::jsonb;
    v_new_qty NUMERIC;
    v_household_id UUID;
    v_safe_recipe_id UUID := NULL;
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() <> p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: User ID mismatch';
    END IF;

    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RETURN jsonb_build_object(
            'success', false,
            'message', 'No ingredients provided for deduction.'
        );
    END IF;

    SELECT household_id INTO v_household_id
    FROM public.household_members
    WHERE user_id = p_user_id
    LIMIT 1;

    -- Pass 1: Validate every required item has sufficient stock (lock matched rows)
    FOR item IN
        SELECT *
        FROM jsonb_to_recordset(p_items) AS x(
            pantry_id UUID,
            name TEXT,
            amount NUMERIC,
            unit TEXT
        )
    LOOP
        v_pantry_id := item.pantry_id;
        v_item_name := COALESCE(item.name, 'Ingredient');
        v_norm_name := lower(trim(v_item_name));
        v_deduct_amount := COALESCE(item.amount, 0);
        v_unit := COALESCE(item.unit, 'pcs');

        IF v_deduct_amount <= 0 THEN
            CONTINUE;
        END IF;

        IF v_pantry_id IS NOT NULL THEN
            SELECT * INTO v_pantry_rec
            FROM public.pantry_items
            WHERE id = v_pantry_id
              AND (
                user_id = p_user_id
                OR (v_household_id IS NOT NULL AND household_id = v_household_id)
              )
            LIMIT 1
            FOR UPDATE;
        ELSE
            SELECT * INTO v_pantry_rec
            FROM public.pantry_items
            WHERE (
                user_id = p_user_id
                OR (v_household_id IS NOT NULL AND household_id = v_household_id)
            )
              AND (
                normalized_name = v_norm_name
                OR v_norm_name ILIKE '%' || normalized_name || '%'
                OR normalized_name ILIKE '%' || v_norm_name || '%'
              )
            ORDER BY (normalized_name = v_norm_name) DESC
            LIMIT 1
            FOR UPDATE;
        END IF;

        IF NOT FOUND THEN
            v_shortages := v_shortages || jsonb_build_object(
                'item_name', v_item_name,
                'required_amount', v_deduct_amount,
                'available_amount', 0,
                'unit', v_unit,
                'reason', 'missing'
            );
        ELSIF v_pantry_rec.quantity + 0.0001 < v_deduct_amount THEN
            v_shortages := v_shortages || jsonb_build_object(
                'item_name', v_item_name,
                'pantry_name', v_pantry_rec.name,
                'required_amount', v_deduct_amount,
                'available_amount', v_pantry_rec.quantity,
                'unit', v_pantry_rec.unit,
                'reason', 'insufficient'
            );
        END IF;
    END LOOP;

    -- Abort atomically if any item is missing or insufficient
    IF jsonb_array_length(v_shortages) > 0 THEN
        RETURN jsonb_build_object(
            'success', false,
            'blocked', true,
            'message', 'Cannot cook yet: some ingredients are missing or insufficient in your pantry.',
            'shortages', v_shortages
        );
    END IF;

    -- Pass 2: Deduct all validated items
    FOR item IN
        SELECT *
        FROM jsonb_to_recordset(p_items) AS x(
            pantry_id UUID,
            name TEXT,
            amount NUMERIC,
            unit TEXT
        )
    LOOP
        v_pantry_id := item.pantry_id;
        v_item_name := COALESCE(item.name, 'Ingredient');
        v_norm_name := lower(trim(v_item_name));
        v_deduct_amount := COALESCE(item.amount, 0);
        v_unit := COALESCE(item.unit, 'pcs');

        IF v_deduct_amount <= 0 THEN
            CONTINUE;
        END IF;

        IF v_pantry_id IS NOT NULL THEN
            SELECT * INTO v_pantry_rec
            FROM public.pantry_items
            WHERE id = v_pantry_id
              AND (
                user_id = p_user_id
                OR (v_household_id IS NOT NULL AND household_id = v_household_id)
              )
            LIMIT 1;
        ELSE
            SELECT * INTO v_pantry_rec
            FROM public.pantry_items
            WHERE (
                user_id = p_user_id
                OR (v_household_id IS NOT NULL AND household_id = v_household_id)
            )
              AND (
                normalized_name = v_norm_name
                OR v_norm_name ILIKE '%' || normalized_name || '%'
                OR normalized_name ILIKE '%' || v_norm_name || '%'
              )
            ORDER BY (normalized_name = v_norm_name) DESC
            LIMIT 1;
        END IF;

        IF FOUND THEN
            v_new_qty := GREATEST(0, ROUND((v_pantry_rec.quantity - v_deduct_amount)::numeric, 2));

            UPDATE public.pantry_items
            SET quantity = v_new_qty,
                updated_at = TIMEZONE('utc', NOW())
            WHERE id = v_pantry_rec.id;

            v_deducted_count := v_deducted_count + 1;

            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'pantry_id', v_pantry_rec.id,
                'pantry_name', v_pantry_rec.name,
                'previous_quantity', v_pantry_rec.quantity,
                'deducted_amount', v_deduct_amount,
                'remaining_quantity', v_new_qty,
                'unit', v_pantry_rec.unit,
                'status', 'deducted'
            );
        END IF;
    END LOOP;

    -- Keep recipe_id only if it exists in public.recipes (allows cooking unsaved recipes safely)
    IF p_recipe_id IS NOT NULL THEN
        SELECT id INTO v_safe_recipe_id
        FROM public.recipes
        WHERE id = p_recipe_id
        LIMIT 1;
    END IF;

    INSERT INTO public.meal_cooking_logs (
        user_id,
        recipe_id,
        recipe_title,
        servings_cooked,
        deducted_items
    ) VALUES (
        p_user_id,
        v_safe_recipe_id,
        p_recipe_title,
        p_servings,
        v_results
    );

    RETURN jsonb_build_object(
        'success', true,
        'deducted_items_count', v_deducted_count,
        'details', v_results
    );
END;
$$;

REVOKE ALL ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) TO authenticated;
