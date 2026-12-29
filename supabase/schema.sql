-- ==============================================================================
-- Cook-Ed: Supabase Database Schema & Atomic Functions
-- Modules Covered:
-- 1. Account & Pantry Management
-- 2. Recipe Storage & Ingestion
-- 3. Portion Scaling & Stock Checking
-- 4. Meal Confirmation with Atomic Stock Deduction
-- ==============================================================================

-- 1. Create profiles table (extends auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT,
    full_name TEXT,
    avatar_url TEXT,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    updated_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

-- Enable RLS for profiles
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own profile" 
ON public.profiles FOR SELECT 
USING (auth.uid() = id);

CREATE POLICY "Users can update own profile" 
ON public.profiles FOR UPDATE 
USING (auth.uid() = id);

-- 2. Create pantry_items table
CREATE TABLE IF NOT EXISTS public.pantry_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    normalized_name TEXT NOT NULL, -- Lowercase, trimmed for fuzzy and standard matching
    category TEXT NOT NULL DEFAULT 'Other', -- 'Produce', 'Meat & Seafood', 'Dairy & Eggs', 'Pantry & Dry Goods', 'Spices & Seasonings', 'Canned Goods', 'Other'
    quantity NUMERIC(10, 2) NOT NULL DEFAULT 0,
    unit TEXT NOT NULL DEFAULT 'pcs', -- 'g', 'kg', 'ml', 'l', 'pcs', 'cloves', 'tbsp', 'tsp', 'pack', etc.
    expiry_date DATE,
    receipt_scan_id TEXT, -- Reference if added via receipt OCR
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    updated_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

-- Index for fast user pantry lookup and case-insensitive matching
CREATE INDEX IF NOT EXISTS idx_pantry_user_id ON public.pantry_items(user_id);
CREATE INDEX IF NOT EXISTS idx_pantry_normalized_name ON public.pantry_items(user_id, normalized_name);

-- Enable RLS for pantry_items
ALTER TABLE public.pantry_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can manage own pantry items" 
ON public.pantry_items FOR ALL 
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- 3. Create recipes table (ingested from videos or created)
CREATE TABLE IF NOT EXISTS public.recipes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    description TEXT,
    video_url TEXT,
    source_platform TEXT, -- 'TikTok', 'Instagram Reels', 'YouTube Shorts', 'Manual'
    default_servings INT NOT NULL DEFAULT 2,
    prep_time_minutes INT DEFAULT 15,
    cook_time_minutes INT DEFAULT 20,
    -- JSON structure: [{"name": "Chicken Breast", "amount": 500, "unit": "g", "category": "Meat & Seafood"}]
    ingredients JSONB NOT NULL DEFAULT '[]'::jsonb,
    -- JSON structure: [{"step_number": 1, "instruction": "Dice the chicken breast..."}]
    instructions JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    updated_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

CREATE INDEX IF NOT EXISTS idx_recipes_user_id ON public.recipes(user_id);
CREATE INDEX IF NOT EXISTS idx_recipes_user_favorite ON public.recipes(user_id, is_favorite);

-- Enable RLS for recipes
ALTER TABLE public.recipes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can manage own recipes" 
ON public.recipes FOR ALL 
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- 4. Create meal_cooking_logs table
CREATE TABLE IF NOT EXISTS public.meal_cooking_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    recipe_id UUID REFERENCES public.recipes(id) ON DELETE SET NULL,
    recipe_title TEXT NOT NULL,
    servings_cooked INT NOT NULL,
    deducted_items JSONB NOT NULL DEFAULT '[]'::jsonb,
    cooked_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

CREATE INDEX IF NOT EXISTS idx_meal_logs_user_id ON public.meal_cooking_logs(user_id);

-- Enable RLS for cooking logs
ALTER TABLE public.meal_cooking_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own meal logs" 
ON public.meal_cooking_logs FOR ALL 
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- ==============================================================================
-- 5. SHARED UNIT CONVERSION, NAME MATCHING & ATOMIC deduct_pantry_stock
-- Matches StockCalculator in lib/core/services/stock_calculator.dart
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.normalize_unit(p_unit TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_u TEXT := replace(lower(trim(COALESCE(p_unit, ''))), '.', '');
BEGIN
    RETURN CASE v_u
        WHEN 'gram' THEN 'g'
        WHEN 'grams' THEN 'g'
        WHEN 'gm' THEN 'g'
        WHEN 'kilogram' THEN 'kg'
        WHEN 'kilograms' THEN 'kg'
        WHEN 'kgs' THEN 'kg'
        WHEN 'milligram' THEN 'mg'
        WHEN 'milligrams' THEN 'mg'
        WHEN 'ounce' THEN 'oz'
        WHEN 'ounces' THEN 'oz'
        WHEN 'pound' THEN 'lb'
        WHEN 'pounds' THEN 'lb'
        WHEN 'lbs' THEN 'lb'
        WHEN 'milliliter' THEN 'ml'
        WHEN 'milliliters' THEN 'ml'
        WHEN 'millilitre' THEN 'ml'
        WHEN 'millilitres' THEN 'ml'
        WHEN 'liter' THEN 'l'
        WHEN 'liters' THEN 'l'
        WHEN 'litre' THEN 'l'
        WHEN 'litres' THEN 'l'
        WHEN 'ltr' THEN 'l'
        WHEN 'teaspoon' THEN 'tsp'
        WHEN 'teaspoons' THEN 'tsp'
        WHEN 'tsps' THEN 'tsp'
        WHEN 'tablespoon' THEN 'tbsp'
        WHEN 'tablespoons' THEN 'tbsp'
        WHEN 'tbsps' THEN 'tbsp'
        WHEN 'cups' THEN 'cup'
        WHEN 'pc' THEN 'pcs'
        WHEN 'piece' THEN 'pcs'
        WHEN 'pieces' THEN 'pcs'
        WHEN 'unit' THEN 'pcs'
        WHEN 'units' THEN 'pcs'
        WHEN 'clove' THEN 'cloves'
        ELSE v_u
    END;
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_unit(
    p_amount NUMERIC,
    p_from_unit TEXT,
    p_to_unit TEXT
)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_from TEXT := public.normalize_unit(p_from_unit);
    v_to TEXT := public.normalize_unit(p_to_unit);
    v_from_factor NUMERIC;
    v_to_factor NUMERIC;
BEGIN
    IF v_from = v_to THEN
        RETURN p_amount;
    END IF;

    -- Mass -> base unit (g)
    v_from_factor := CASE v_from
        WHEN 'mg' THEN 0.001
        WHEN 'g'  THEN 1.0
        WHEN 'kg' THEN 1000.0
        WHEN 'oz' THEN 28.3495
        WHEN 'lb' THEN 453.592
        ELSE NULL
    END;
    v_to_factor := CASE v_to
        WHEN 'mg' THEN 0.001
        WHEN 'g'  THEN 1.0
        WHEN 'kg' THEN 1000.0
        WHEN 'oz' THEN 28.3495
        WHEN 'lb' THEN 453.592
        ELSE NULL
    END;
    IF v_from_factor IS NOT NULL AND v_to_factor IS NOT NULL THEN
        RETURN (p_amount * v_from_factor) / v_to_factor;
    END IF;

    -- Volume -> base unit (ml)
    v_from_factor := CASE v_from
        WHEN 'ml'   THEN 1.0
        WHEN 'l'    THEN 1000.0
        WHEN 'tsp'  THEN 5.0
        WHEN 'tbsp' THEN 15.0
        WHEN 'cup'  THEN 240.0
        ELSE NULL
    END;
    v_to_factor := CASE v_to
        WHEN 'ml'   THEN 1.0
        WHEN 'l'    THEN 1000.0
        WHEN 'tsp'  THEN 5.0
        WHEN 'tbsp' THEN 15.0
        WHEN 'cup'  THEN 240.0
        ELSE NULL
    END;
    IF v_from_factor IS NOT NULL AND v_to_factor IS NOT NULL THEN
        RETURN (p_amount * v_from_factor) / v_to_factor;
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.ingredient_name_tokens(p_name TEXT)
RETURNS TEXT[]
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_cleaned TEXT;
    v_raw TEXT[];
    v_word TEXT;
    v_tokens TEXT[] := ARRAY[]::TEXT[];
BEGIN
    v_cleaned := trim(regexp_replace(lower(COALESCE(p_name, '')), '[^a-z0-9]+', ' ', 'g'));
    IF v_cleaned = '' THEN
        RETURN v_tokens;
    END IF;

    v_raw := regexp_split_to_array(v_cleaned, '\s+');
    FOREACH v_word IN ARRAY v_raw LOOP
        IF length(v_word) > 3 AND right(v_word, 3) = 'ies' THEN
            v_word := left(v_word, length(v_word) - 3) || 'y';
        ELSIF length(v_word) > 3 AND right(v_word, 3) = 'oes' THEN
            v_word := left(v_word, length(v_word) - 2);
        ELSIF length(v_word) > 2 AND right(v_word, 1) = 's' AND right(v_word, 2) <> 'ss' THEN
            v_word := left(v_word, length(v_word) - 1);
        END IF;

        IF v_word <> '' AND NOT (v_word = ANY(v_tokens)) THEN
            v_tokens := array_append(v_tokens, v_word);
        END IF;
    END LOOP;

    RETURN v_tokens;
END;
$$;

-- Atomic meal confirmation & stock deduction RPC:
-- - Rejects signed-out calls (auth.uid() IS NULL) and user ID mismatches
-- - Locks matching pantry rows FOR UPDATE in deterministic id order
-- - Converts units before subtracting (e.g. 400 g from 2 kg -> 1.6 kg)
-- - Uses whole-word singularized token matching (exact matches win over subsets)
-- - Supports shared household pantry items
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
SET search_path = public, pg_temp
AS $$
DECLARE
    item RECORD;
    v_item_name TEXT;
    v_ing_tokens TEXT[];
    v_deduct_amount NUMERIC;
    v_unit TEXT;
    v_household_id UUID;
    v_has_exact BOOLEAN;
    v_pantry_rec RECORD;
    v_found_any BOOLEAN;
    v_any_convertible BOOLEAN;
    v_remaining_in_recipe_unit NUMERIC;
    v_avail_in_recipe_unit NUMERIC;
    v_take_in_recipe_unit NUMERIC;
    v_take_in_pantry_unit NUMERIC;
    v_new_qty NUMERIC;
    v_deducted_count INT := 0;
    v_not_found_count INT := 0;
    v_unit_mismatch_count INT := 0;
    v_insufficient_count INT := 0;
    v_results JSONB := '[]'::jsonb;
    v_first_mismatch_unit TEXT;
    v_first_mismatch_qty NUMERIC;
    v_item_deducted_any BOOLEAN;
    v_row_start_qty NUMERIC;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Authentication required';
    END IF;
    IF auth.uid() <> p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: User ID mismatch';
    END IF;

    SELECT household_id INTO v_household_id
    FROM public.household_members
    WHERE user_id = p_user_id
    LIMIT 1;

    -- Process items in deterministic name order to minimize deadlock risk
    FOR item IN
        SELECT name, amount, unit
        FROM jsonb_to_recordset(COALESCE(p_items, '[]'::jsonb)) AS x(name TEXT, amount NUMERIC, unit TEXT)
        ORDER BY lower(trim(COALESCE(x.name, '')))
    LOOP
        v_item_name := COALESCE(item.name, '');
        v_ing_tokens := public.ingredient_name_tokens(v_item_name);
        v_deduct_amount := COALESCE(item.amount, 0);
        v_unit := public.normalize_unit(COALESCE(item.unit, 'pcs'));

        IF cardinality(v_ing_tokens) = 0 OR v_deduct_amount <= 0 THEN
            CONTINUE;
        END IF;

        -- Prefer exact (same token set) matches over whole-word subset matches
        SELECT EXISTS (
            SELECT 1
            FROM public.pantry_items p
            WHERE (
                p.user_id = p_user_id
                OR (v_household_id IS NOT NULL AND p.household_id = v_household_id)
            )
              AND public.ingredient_name_tokens(p.name) <@ v_ing_tokens
              AND v_ing_tokens <@ public.ingredient_name_tokens(p.name)
        ) INTO v_has_exact;

        v_found_any := FALSE;
        v_any_convertible := FALSE;
        v_item_deducted_any := FALSE;
        v_first_mismatch_unit := NULL;
        v_first_mismatch_qty := NULL;
        v_remaining_in_recipe_unit := v_deduct_amount;

        -- Lock all matching rows in deterministic id order before updating
        FOR v_pantry_rec IN
            SELECT p.*
            FROM public.pantry_items p
            WHERE (
                p.user_id = p_user_id
                OR (v_household_id IS NOT NULL AND p.household_id = v_household_id)
            )
              AND (
                (v_has_exact
                    AND public.ingredient_name_tokens(p.name) <@ v_ing_tokens
                    AND v_ing_tokens <@ public.ingredient_name_tokens(p.name))
                OR (NOT v_has_exact
                    AND cardinality(public.ingredient_name_tokens(p.name)) > 0
                    AND (
                        v_ing_tokens <@ public.ingredient_name_tokens(p.name)
                        OR public.ingredient_name_tokens(p.name) <@ v_ing_tokens
                    ))
              )
            ORDER BY p.id
            FOR UPDATE
        LOOP
            v_found_any := TRUE;
            v_row_start_qty := v_pantry_rec.quantity;

            v_avail_in_recipe_unit := public.convert_unit(v_row_start_qty, v_pantry_rec.unit, v_unit);
            IF v_avail_in_recipe_unit IS NULL THEN
                IF v_first_mismatch_unit IS NULL THEN
                    v_first_mismatch_unit := v_pantry_rec.unit;
                    v_first_mismatch_qty := v_row_start_qty;
                END IF;
                CONTINUE;
            END IF;

            v_any_convertible := TRUE;

            IF v_remaining_in_recipe_unit <= 0.0001 OR v_row_start_qty <= 0 THEN
                CONTINUE;
            END IF;

            IF v_avail_in_recipe_unit <= v_remaining_in_recipe_unit + 0.0001 THEN
                v_take_in_recipe_unit := v_avail_in_recipe_unit;
                v_take_in_pantry_unit := v_row_start_qty;
                v_new_qty := 0;
            ELSE
                v_take_in_recipe_unit := v_remaining_in_recipe_unit;
                v_take_in_pantry_unit := ROUND(public.convert_unit(v_take_in_recipe_unit, v_unit, v_pantry_rec.unit), 4);
                v_new_qty := ROUND(GREATEST(0, v_row_start_qty - v_take_in_pantry_unit), 2);
            END IF;

            UPDATE public.pantry_items
            SET quantity = v_new_qty,
                updated_at = TIMEZONE('utc', NOW())
            WHERE id = v_pantry_rec.id;

            v_remaining_in_recipe_unit := GREATEST(0, v_remaining_in_recipe_unit - v_take_in_recipe_unit);
            v_item_deducted_any := TRUE;

            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'pantry_id', v_pantry_rec.id,
                'previous_quantity', v_row_start_qty,
                'deducted_amount', ROUND(v_take_in_pantry_unit, 2),
                'remaining_quantity', v_new_qty,
                'unit', v_pantry_rec.unit,
                'recipe_amount', ROUND(v_take_in_recipe_unit, 2),
                'recipe_unit', v_unit,
                'status', 'deducted'
            );
        END LOOP;

        IF NOT v_found_any THEN
            v_not_found_count := v_not_found_count + 1;
            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'deducted_amount', v_deduct_amount,
                'recipe_unit', v_unit,
                'status', 'not_found'
            );
        ELSIF NOT v_any_convertible THEN
            v_unit_mismatch_count := v_unit_mismatch_count + 1;
            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'deducted_amount', 0,
                'recipe_amount', v_deduct_amount,
                'recipe_unit', v_unit,
                'pantry_quantity', v_first_mismatch_qty,
                'unit', v_first_mismatch_unit,
                'status', 'unit_mismatch'
            );
        ELSIF v_item_deducted_any THEN
            v_deducted_count := v_deducted_count + 1;
            IF v_remaining_in_recipe_unit > 0.0001 THEN
                v_insufficient_count := v_insufficient_count + 1;
            END IF;
        ELSE
            -- Matched convertible row(s), but all were at 0
            v_not_found_count := v_not_found_count + 1;
            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'deducted_amount', 0,
                'recipe_amount', v_deduct_amount,
                'recipe_unit', v_unit,
                'status', 'not_found'
            );
        END IF;
    END LOOP;

    -- Record the cooking log
    INSERT INTO public.meal_cooking_logs (
        user_id,
        recipe_id,
        recipe_title,
        servings_cooked,
        deducted_items
    ) VALUES (
        p_user_id,
        p_recipe_id,
        p_recipe_title,
        p_servings,
        v_results
    );

    RETURN jsonb_build_object(
        'success', true,
        'deducted_items_count', v_deducted_count,
        'not_found_count', v_not_found_count,
        'unit_mismatch_count', v_unit_mismatch_count,
        'insufficient_count', v_insufficient_count,
        'details', v_results
    );
END;
$$;

-- Restrict execution to signed-in users only
REVOKE ALL ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) TO authenticated;

-- Trigger to auto-create profile on auth.users sign up
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    INSERT INTO public.profiles (id, email, full_name)
    VALUES (NEW.id, NEW.email, COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)))
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ==============================================================================
-- 6. HOUSEHOLD PANTRY SHARING (households + household_members + RLS updates)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.households (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    invite_code TEXT NOT NULL UNIQUE,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

CREATE TABLE IF NOT EXISTS public.household_members (
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'member',
    joined_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    PRIMARY KEY (household_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_household_members_user_id
    ON public.household_members(user_id);

ALTER TABLE public.pantry_items
    ADD COLUMN IF NOT EXISTS household_id UUID REFERENCES public.households(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_pantry_household_id
    ON public.pantry_items(household_id);

CREATE OR REPLACE FUNCTION public.is_household_member(p_household_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.household_members
        WHERE household_id = p_household_id
          AND user_id = auth.uid()
    );
$$;

GRANT EXECUTE ON FUNCTION public.is_household_member(UUID) TO authenticated;

ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view their households" ON public.households;
CREATE POLICY "Members can view their households"
ON public.households FOR SELECT
USING (created_by = auth.uid() OR public.is_household_member(id));

DROP POLICY IF EXISTS "Authenticated users can create households" ON public.households;
CREATE POLICY "Authenticated users can create households"
ON public.households FOR INSERT
WITH CHECK (auth.uid() = created_by);

DROP POLICY IF EXISTS "Owners can update their households" ON public.households;
CREATE POLICY "Owners can update their households"
ON public.households FOR UPDATE
USING (created_by = auth.uid())
WITH CHECK (created_by = auth.uid());

ALTER TABLE public.household_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view household roster" ON public.household_members;
CREATE POLICY "Members can view household roster"
ON public.household_members FOR SELECT
USING (user_id = auth.uid() OR public.is_household_member(household_id));

DROP POLICY IF EXISTS "Users can add themselves to a household" ON public.household_members;
CREATE POLICY "Users can add themselves to a household"
ON public.household_members FOR INSERT
WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Users can leave a household" ON public.household_members;
CREATE POLICY "Users can leave a household"
ON public.household_members FOR DELETE
USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Users can manage own pantry items" ON public.pantry_items;
DROP POLICY IF EXISTS "Users and household members can manage pantry items" ON public.pantry_items;

CREATE POLICY "Users and household members can manage pantry items"
ON public.pantry_items FOR ALL
USING (
    auth.uid() = user_id
    OR (household_id IS NOT NULL AND public.is_household_member(household_id))
)
WITH CHECK (
    auth.uid() = user_id
    OR (household_id IS NOT NULL AND public.is_household_member(household_id))
);

DROP POLICY IF EXISTS "Household members can view each other profiles" ON public.profiles;
CREATE POLICY "Household members can view each other profiles"
ON public.profiles FOR SELECT
USING (
    auth.uid() = id
    OR EXISTS (
        SELECT 1
        FROM public.household_members hm1
        JOIN public.household_members hm2 ON hm1.household_id = hm2.household_id
        WHERE hm1.user_id = auth.uid()
          AND hm2.user_id = public.profiles.id
    )
);

CREATE OR REPLACE FUNCTION public.join_household_by_code(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_household RECORD;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required.');
    END IF;

    SELECT * INTO v_household
    FROM public.households
    WHERE upper(invite_code) = upper(trim(p_invite_code))
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'Invalid invite code.');
    END IF;

    INSERT INTO public.household_members (household_id, user_id, role)
    VALUES (v_household.id, v_user_id, 'member')
    ON CONFLICT (household_id, user_id) DO NOTHING;

    UPDATE public.pantry_items
    SET household_id = v_household.id
    WHERE user_id = v_user_id
      AND household_id IS NULL;

    RETURN jsonb_build_object(
        'success', true,
        'household', to_jsonb(v_household)
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_household_by_code(TEXT) TO authenticated;

-- ==============================================================================
-- 7. GROCERY LIST TABLE (personal or household-shared)
-- ==============================================================================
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

CREATE INDEX IF NOT EXISTS idx_grocery_user_id ON public.grocery_items(user_id);
CREATE INDEX IF NOT EXISTS idx_grocery_household_id ON public.grocery_items(household_id);
CREATE INDEX IF NOT EXISTS idx_grocery_normalized_name ON public.grocery_items(user_id, normalized_name);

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
