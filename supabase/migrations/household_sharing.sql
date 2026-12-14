-- ==============================================================================
-- Cook-Ed Migration: Household Pantry Sharing
-- Adds households, household_members, pantry_items.household_id,
-- updated Row Level Security policies, and join_household_by_code RPC.
-- Safe to run on an existing Supabase project (idempotent).
-- ==============================================================================

-- 0. Ensure all existing auth.users have a matching row in public.profiles
INSERT INTO public.profiles (id, email, full_name)
SELECT
    id,
    email,
    COALESCE(raw_user_meta_data->>'full_name', split_part(email, '@', 1))
FROM auth.users
ON CONFLICT (id) DO NOTHING;

-- 1. Create households table
CREATE TABLE IF NOT EXISTS public.households (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    invite_code TEXT NOT NULL UNIQUE,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW())
);

-- 2. Create household_members join table
CREATE TABLE IF NOT EXISTS public.household_members (
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'member', -- 'owner' or 'member'
    joined_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()),
    PRIMARY KEY (household_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_household_members_user_id
    ON public.household_members(user_id);

-- 3. Add nullable household_id column to pantry_items
ALTER TABLE public.pantry_items
    ADD COLUMN IF NOT EXISTS household_id UUID REFERENCES public.households(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_pantry_household_id
    ON public.pantry_items(household_id);

-- 4. Helper function to check membership without RLS recursion
CREATE OR REPLACE FUNCTION public.is_household_member(p_household_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.household_members
        WHERE household_id = p_household_id
          AND user_id = auth.uid()
    );
$$;

GRANT EXECUTE ON FUNCTION public.is_household_member(UUID) TO authenticated;

-- 5. Enable RLS & policies on households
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

-- 6. Enable RLS & policies on household_members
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

-- 7. Update pantry_items RLS so household members share access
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

-- 8. Allow household members to view each other's basic profile names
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

-- 9. RPC to join a household by 6-character invite code safely under RLS
CREATE OR REPLACE FUNCTION public.join_household_by_code(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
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

    -- Share user's existing personal items with the joined household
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

-- 10. Update deduct_pantry_stock to also deduct from shared household pantry items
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
    v_pantry_rec RECORD;
    v_deducted_count INT := 0;
    v_results JSONB := '[]'::jsonb;
    v_new_qty NUMERIC;
    v_household_id UUID;
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() <> p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: User ID mismatch';
    END IF;

    SELECT household_id INTO v_household_id
    FROM public.household_members
    WHERE user_id = p_user_id
    LIMIT 1;

    FOR item IN SELECT * FROM jsonb_to_recordset(p_items) AS x(name TEXT, amount NUMERIC, unit TEXT)
    LOOP
        v_item_name := item.name;
        v_norm_name := lower(trim(item.name));
        v_deduct_amount := COALESCE(item.amount, 0);
        v_unit := COALESCE(item.unit, 'pcs');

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

        IF FOUND THEN
            v_new_qty := GREATEST(0, v_pantry_rec.quantity - v_deduct_amount);

            UPDATE public.pantry_items
            SET quantity = v_new_qty,
                updated_at = TIMEZONE('utc', NOW())
            WHERE id = v_pantry_rec.id;

            v_deducted_count := v_deducted_count + 1;

            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'pantry_id', v_pantry_rec.id,
                'previous_quantity', v_pantry_rec.quantity,
                'deducted_amount', v_deduct_amount,
                'remaining_quantity', v_new_qty,
                'unit', v_pantry_rec.unit,
                'status', 'deducted'
            );
        ELSE
            v_results := v_results || jsonb_build_object(
                'item_name', v_item_name,
                'deducted_amount', v_deduct_amount,
                'status', 'not_found'
            );
        END IF;
    END LOOP;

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
        'details', v_results
    );
END;
$$;

-- 11. Harden function execution permissions (authenticated only; no anon access)
REVOKE ALL ON FUNCTION public.is_household_member(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_household_member(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.join_household_by_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_household_by_code(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.deduct_pantry_stock(UUID, UUID, TEXT, INT, JSONB) TO authenticated;
