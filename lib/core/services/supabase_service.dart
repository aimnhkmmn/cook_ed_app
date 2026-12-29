import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import '../../models/grocery_item.dart';
import 'stock_calculator.dart';
import '../../models/household.dart';
import '../../models/pantry_item.dart';
import '../../models/recipe.dart';
import '../../models/ingredient.dart';
import '../../models/cooking_step.dart';

class PantrySaveSummary {
  final int addedCount;
  final int mergedCount;

  const PantrySaveSummary({
    required this.addedCount,
    required this.mergedCount,
  });

  int get totalProcessed => addedCount + mergedCount;
}

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  SupabaseClient? _client;
  bool _isInitialized = false;

  // Offline demo fallback state (only used if Supabase credentials are placeholders or unreachable)
  final List<PantryItem> _mockPantry = [];
  final List<Recipe> _mockRecipes = [];
  final List<GroceryItem> _mockGrocery = [];
  bool _demoSignedIn = false;
  String? _demoUserId;
  String? _demoEmail;
  String? _demoFullName;
  Household? _demoHousehold;

  bool get _hasClient => _isInitialized && _client != null;
  bool get isSupabaseConfigured => _hasClient;
  bool get isLiveSupabase => _hasClient && _client!.auth.currentUser != null;
  bool get isAuthenticated => _hasClient ? _client!.auth.currentUser != null : _demoSignedIn;

  String? get currentUserId =>
      _hasClient ? _client!.auth.currentUser?.id : (_demoSignedIn ? _demoUserId : null);
  String? get currentUserEmail =>
      _hasClient ? _client!.auth.currentUser?.email : (_demoSignedIn ? _demoEmail : null);
  String? get currentUserFallbackName {
    if (_hasClient) {
      final meta = _client!.auth.currentUser?.userMetadata;
      final metaName = meta?['full_name']?.toString().trim();
      if (metaName != null && metaName.isNotEmpty) return metaName;
      return currentUserEmail?.split('@').first;
    }
    return _demoFullName ?? _demoEmail?.split('@').first;
  }

  Stream<AuthState>? get authStateChanges => _client?.auth.onAuthStateChange;

  Future<void> initialize({String? customUrl, String? customKey}) async {
    if (_isInitialized) return;

    final url = customUrl ?? AppConstants.supabaseUrl;
    final anonKey = customKey ?? AppConstants.supabaseAnonKey;

    if (url.contains('your-project') || anonKey.contains('your-anon-key')) {
      debugPrint('[SupabaseService] Placeholder credentials — using Offline Demo Mode.');
      _initMockData();
      return;
    }

    try {
      await Supabase.initialize(
        url: url,
        publishableKey: anonKey,
      );
      _client = Supabase.instance.client;
      _isInitialized = true;
      debugPrint('[SupabaseService] Connected to Supabase project: $url');
    } catch (e) {
      debugPrint('[SupabaseService] Live connection failed ($e). Falling back to Offline Demo Mode.');
      _initMockData();
    }
  }

  void _initMockData() {
    if (_mockPantry.isNotEmpty) return;
    final now = DateTime.now();
    final demoUid = _demoUserId ?? '00000000-0000-0000-0000-000000000001';
    _mockPantry.addAll([
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Chicken Breast',
        category: 'Meat & Seafood',
        quantity: 800.0,
        unit: 'g',
        expiryDate: now.add(const Duration(days: 2)),
        createdAt: now,
      ),
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Garlic',
        category: 'Produce',
        quantity: 10.0,
        unit: 'cloves',
        createdAt: now,
      ),
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Yellow Onion',
        category: 'Produce',
        quantity: 3.0,
        unit: 'pcs',
        createdAt: now,
      ),
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Olive Oil',
        category: 'Pantry & Dry Goods',
        quantity: 500.0,
        unit: 'ml',
        createdAt: now,
      ),
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Eggs',
        category: 'Dairy & Eggs',
        quantity: 12.0,
        unit: 'pcs',
        expiryDate: now.add(const Duration(days: 6)),
        createdAt: now,
      ),
      PantryItem(
        id: const Uuid().v4(),
        userId: demoUid,
        name: 'Heavy Cream',
        category: 'Dairy & Eggs',
        quantity: 150.0,
        unit: 'ml',
        expiryDate: now.subtract(const Duration(days: 1)),
        createdAt: now,
      ),
    ]);

    _mockRecipes.add(Recipe(
      id: const Uuid().v4(),
      userId: demoUid,
      title: 'Creamy Garlic Butter Chicken',
      description: 'Quick viral TikTok weeknight skillet dinner with rich garlic sauce.',
      videoUrl: 'https://www.tiktok.com/@quickcooking/video/723456789',
      sourcePlatform: 'TikTok',
      defaultServings: 2,
      prepTimeMinutes: 10,
      cookTimeMinutes: 15,
      ingredients: [
        Ingredient(name: 'Chicken Breast', amount: 400.0, unit: 'g', category: 'Meat & Seafood'),
        Ingredient(name: 'Garlic', amount: 4.0, unit: 'cloves', category: 'Produce'),
        Ingredient(name: 'Olive Oil', amount: 30.0, unit: 'ml', category: 'Pantry & Dry Goods'),
        Ingredient(name: 'Heavy Cream', amount: 200.0, unit: 'ml', category: 'Dairy & Eggs'),
        Ingredient(name: 'Parmesan Cheese', amount: 50.0, unit: 'g', category: 'Dairy & Eggs'),
      ],
      instructions: [
        CookingStep(stepNumber: 1, instruction: 'Slice chicken breasts into cutlets and season with salt and pepper.'),
        CookingStep(stepNumber: 2, instruction: 'Heat olive oil in a skillet over medium-high heat and sear chicken for 5 minutes per side until golden.'),
        CookingStep(stepNumber: 3, instruction: 'Add minced garlic and sauté for 1 minute until fragrant.'),
        CookingStep(stepNumber: 4, instruction: 'Pour in heavy cream and grated parmesan. Simmer for 3 minutes until thickened.'),
        CookingStep(stepNumber: 5, instruction: 'Return chicken to sauce, spoon sauce over cutlets, and serve warm!'),
      ],
      createdAt: now,
    ));
  }

  // --- Auth & Profile Operations ---
  Future<void> signIn({required String email, required String password}) async {
    if (_hasClient) {
      await _client!.auth.signInWithPassword(email: email, password: password);
    } else {
      _demoSignedIn = true;
      _demoEmail = email;
      _demoUserId = '00000000-0000-0000-0000-000000000001';
      _demoFullName = email.split('@').first;
      _initMockData();
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final cleanedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : email.split('@').first;
    if (_hasClient) {
      await _client!.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': cleanedName},
      );
    } else {
      _demoSignedIn = true;
      _demoEmail = email;
      _demoUserId = '00000000-0000-0000-0000-000000000001';
      _demoFullName = cleanedName;
      _initMockData();
    }
  }

  Future<void> signOut() async {
    if (_hasClient) {
      await _client!.auth.signOut();
    } else {
      _demoSignedIn = false;
      _demoUserId = null;
      _demoEmail = null;
      _demoFullName = null;
    }
  }

  Future<String?> fetchProfileFullName() async {
    if (isLiveSupabase && currentUserId != null) {
      try {
        final res = await _client!
            .from('profiles')
            .select('full_name')
            .eq('id', currentUserId!)
            .maybeSingle();
        final fullName = res?['full_name']?.toString().trim();
        if (fullName != null && fullName.isNotEmpty) {
          return fullName;
        }
      } catch (e) {
        debugPrint('[SupabaseService] Could not fetch profile row: $e');
      }
    }
    return currentUserFallbackName;
  }

  // --- Unit Conversion Helper (delegates to shared StockCalculator) ---
  double? _convertUnit(double amount, String fromUnit, String toUnit) =>
      StockCalculator.convert(amount, fromUnit, toUnit);

  double _roundQty(double value) => double.parse(value.toStringAsFixed(2));

  // --- Pantry CRUD Operations ---
  Future<List<PantryItem>> fetchPantryItems() async {
    if (isLiveSupabase) {
      final res = await _client!
          .from('pantry_items')
          .select()
          .order('name', ascending: true);
      return (res as List).map((map) => PantryItem.fromMap(map)).toList();
    } else {
      return List.unmodifiable(_mockPantry);
    }
  }

  Future<void> addPantryItem(PantryItem item) async {
    final uid = currentUserId;
    if (isLiveSupabase && uid == null) {
      throw Exception('Please sign in before saving pantry items.');
    }
    final normalized = item.copyWith(
      id: item.id.isNotEmpty ? item.id : const Uuid().v4(),
      userId: uid ?? '00000000-0000-0000-0000-000000000001',
    );
    if (isLiveSupabase) {
      await _client!.from('pantry_items').insert(normalized.toMap());
    } else {
      _mockPantry.add(normalized);
    }
  }

  Future<void> updatePantryItem(PantryItem item) async {
    if (isLiveSupabase) {
      await _client!
          .from('pantry_items')
          .update(item.toUpdateMap())
          .eq('id', item.id);
    } else {
      final index = _mockPantry.indexWhere((i) => i.id == item.id);
      if (index != -1) {
        _mockPantry[index] = item;
      }
    }
  }

  Future<void> updatePantryQuantity(String itemId, double newQuantity) async {
    if (isLiveSupabase) {
      await _client!.from('pantry_items').update({
        'quantity': _roundQty(newQuantity),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', itemId);
    } else {
      final index = _mockPantry.indexWhere((i) => i.id == itemId);
      if (index != -1) {
        _mockPantry[index] = _mockPantry[index].copyWith(quantity: _roundQty(newQuantity));
      }
    }
  }

  Future<void> deletePantryItem(String itemId) async {
    if (isLiveSupabase) {
      await _client!.from('pantry_items').delete().eq('id', itemId);
    } else {
      _mockPantry.removeWhere((i) => i.id == itemId);
    }
  }

  /// Adds [incoming] items while merging duplicates:
  /// - If [mergeTargets] maps `incoming.id -> existingPantryId`, merges directly
  ///   into that user-chosen pantry item (converting compatible units).
  /// - Otherwise merges exact normalized-name matches with compatible units.
  Future<PantrySaveSummary> upsertOrMergePantryItems(
    List<PantryItem> incoming, {
    Map<String, String> mergeTargets = const {},
  }) async {
    final uid = currentUserId;
    if (isLiveSupabase && uid == null) {
      throw Exception('Please sign in before saving pantry items.');
    }
    final effectiveUid = uid ?? '00000000-0000-0000-0000-000000000001';

    final existing = List<PantryItem>.from(await fetchPantryItems());
    final List<PantryItem> toInsert = [];
    final Map<String, PantryItem> toUpdateById = {};

    int addedCount = 0;
    int mergedCount = 0;

    for (final rawItem in incoming) {
      final item = rawItem.copyWith(
        id: rawItem.id.isNotEmpty ? rawItem.id : const Uuid().v4(),
        userId: effectiveUid,
        name: rawItem.name.trim(),
      );
      if (item.name.isEmpty) continue;

      // 0. Check explicit user-selected merge target (from possible-duplicate prompt).
      final explicitTargetId = mergeTargets[rawItem.id] ?? mergeTargets[item.id];
      if (explicitTargetId != null && explicitTargetId.isNotEmpty) {
        final targetIdx = existing.indexWhere((e) => e.id == explicitTargetId);
        if (targetIdx != -1) {
          final target = existing[targetIdx];
          final converted = _convertUnit(item.quantity, item.unit, target.unit);
          if (converted != null) {
            final merged = target.copyWith(
              quantity: _roundQty(target.quantity + converted),
              expiryDate: item.expiryDate ?? target.expiryDate,
            );
            existing[targetIdx] = merged;
            toUpdateById[merged.id] = merged;
            mergedCount++;
            continue;
          }
        }
      }

      // 1. Check existing persisted pantry items for a matching normalized name + compatible unit
      int existingIdx = -1;
      double? convertedToExisting;
      for (int i = 0; i < existing.length; i++) {
        if (existing[i].normalizedName == item.normalizedName) {
          final converted = _convertUnit(item.quantity, item.unit, existing[i].unit);
          if (converted != null) {
            existingIdx = i;
            convertedToExisting = converted;
            break;
          }
        }
      }

      if (existingIdx != -1 && convertedToExisting != null) {
        final target = existing[existingIdx];
        final merged = target.copyWith(
          quantity: _roundQty(target.quantity + convertedToExisting),
          expiryDate: item.expiryDate ?? target.expiryDate,
        );
        existing[existingIdx] = merged;
        toUpdateById[merged.id] = merged;
        mergedCount++;
        continue;
      }

      // 2. Check items already queued for insertion in this same batch
      int batchIdx = -1;
      double? convertedToBatch;
      for (int i = 0; i < toInsert.length; i++) {
        if (toInsert[i].normalizedName == item.normalizedName) {
          final converted = _convertUnit(item.quantity, item.unit, toInsert[i].unit);
          if (converted != null) {
            batchIdx = i;
            convertedToBatch = converted;
            break;
          }
        }
      }

      if (batchIdx != -1 && convertedToBatch != null) {
        final target = toInsert[batchIdx];
        toInsert[batchIdx] = target.copyWith(
          quantity: _roundQty(target.quantity + convertedToBatch),
          expiryDate: item.expiryDate ?? target.expiryDate,
        );
        mergedCount++;
        continue;
      }

      // 3. New distinct item
      toInsert.add(item);
      addedCount++;
    }

    // Persist updates and inserts
    for (final updated in toUpdateById.values) {
      await updatePantryItem(updated);
    }
    if (toInsert.isNotEmpty) {
      if (isLiveSupabase) {
        await _client!
            .from('pantry_items')
            .insert(toInsert.map((i) => i.toMap()).toList());
      } else {
        _mockPantry.addAll(toInsert);
      }
    }

    return PantrySaveSummary(addedCount: addedCount, mergedCount: mergedCount);
  }

  Future<void> batchAddPantryItems(List<PantryItem> items) async {
    await upsertOrMergePantryItems(items);
  }

  // --- Household Sharing Operations ---
  String _generateInviteCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  Future<Household?> fetchCurrentHousehold() async {
    if (!isLiveSupabase) {
      return _demoHousehold;
    }
    final uid = currentUserId;
    if (uid == null) return null;

    try {
      final membership = await _client!
          .from('household_members')
          .select('household_id, households(*)')
          .eq('user_id', uid)
          .limit(1)
          .maybeSingle();
      if (membership == null || membership['households'] == null) {
        return null;
      }
      return Household.fromMap(Map<String, dynamic>.from(membership['households']));
    } catch (e) {
      debugPrint('[SupabaseService] Household lookup skipped/unavailable: $e');
      return null;
    }
  }

  Future<List<HouseholdMember>> fetchHouseholdMembers(String householdId) async {
    if (!isLiveSupabase) {
      if (_demoHousehold == null || _demoHousehold!.id != householdId) return [];
      return [
        HouseholdMember(
          householdId: householdId,
          userId: currentUserId ?? 'demo',
          role: 'owner',
          email: currentUserEmail,
          fullName: _demoFullName ?? 'Demo Chef',
        ),
      ];
    }

    try {
      final res = await _client!
          .from('household_members')
          .select('household_id, user_id, role')
          .eq('household_id', householdId);
      final rows = (res as List)
          .map((row) => Map<String, dynamic>.from(row))
          .toList();

      final userIds = rows
          .map((r) => r['user_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();

      final Map<String, Map<String, dynamic>> profileMap = {};
      if (userIds.isNotEmpty) {
        try {
          final profiles = await _client!
              .from('profiles')
              .select('id, email, full_name')
              .inFilter('id', userIds);
          for (final p in (profiles as List)) {
            final pm = Map<String, dynamic>.from(p);
            final pid = pm['id']?.toString();
            if (pid != null) profileMap[pid] = pm;
          }
        } catch (e) {
          debugPrint('[SupabaseService] Profile lookup for members skipped: $e');
        }
      }

      return rows.map((row) {
        final uid = row['user_id']?.toString();
        if (uid != null && profileMap.containsKey(uid)) {
          row['profiles'] = profileMap[uid];
        }
        return HouseholdMember.fromMap(row);
      }).toList();
    } catch (e) {
      debugPrint('[SupabaseService] Could not fetch household members: $e');
      return [];
    }
  }

  Future<Household> createHousehold(String name) async {
    final cleanedName = name.trim();
    if (cleanedName.isEmpty) {
      throw Exception('Please enter a household name.');
    }
    final inviteCode = _generateInviteCode();

    if (!isLiveSupabase) {
      _demoHousehold = Household(
        id: const Uuid().v4(),
        name: cleanedName,
        inviteCode: inviteCode,
        createdBy: currentUserId ?? 'demo',
        createdAt: DateTime.now(),
      );
      return _demoHousehold!;
    }

    final uid = currentUserId!;
    try {
      final inserted = await _client!
          .from('households')
          .insert({
            'name': cleanedName,
            'invite_code': inviteCode,
            'created_by': uid,
          })
          .select()
          .single();

      final household = Household.fromMap(Map<String, dynamic>.from(inserted));

      await _client!.from('household_members').insert({
        'household_id': household.id,
        'user_id': uid,
        'role': 'owner',
      });

      // Share user's existing personal pantry items with the new household
      await _client!
          .from('pantry_items')
          .update({'household_id': household.id})
          .eq('user_id', uid)
          .isFilter('household_id', null);

      return household;
    } on PostgrestException catch (e) {
      if (e.code == '42P01' || e.message.contains('schema cache')) {
        throw Exception(
          'Household tables not found in Supabase yet. Run supabase/migrations/household_sharing.sql in your Supabase SQL Editor first.',
        );
      }
      throw Exception(e.message);
    }
  }

  Future<Household> joinHouseholdByCode(String inviteCode) async {
    final code = inviteCode.trim().toUpperCase();
    if (code.length < 4) {
      throw Exception('Please enter a valid household invite code.');
    }

    if (!isLiveSupabase) {
      throw Exception('Join by invite code requires a live Supabase connection.');
    }

    try {
      final res = await _client!.rpc('join_household_by_code', params: {
        'p_invite_code': code,
      });
      if (res == null) {
        throw Exception('No household found for code "$code".');
      }
      final map = Map<String, dynamic>.from(res as Map);
      if (map['success'] != true || map['household'] == null) {
        throw Exception(map['message']?.toString() ?? 'Could not join household.');
      }
      return Household.fromMap(Map<String, dynamic>.from(map['household']));
    } on PostgrestException catch (e) {
      if (e.code == '42883' || e.message.contains('schema cache')) {
        throw Exception(
          'Household RPC not found in Supabase yet. Run supabase/migrations/household_sharing.sql in your Supabase SQL Editor first.',
        );
      }
      throw Exception(e.message);
    }
  }

  Future<void> leaveHousehold(String householdId) async {
    if (!isLiveSupabase) {
      _demoHousehold = null;
      return;
    }
    final uid = currentUserId;
    if (uid == null) return;

    await _client!
        .from('household_members')
        .delete()
        .eq('household_id', householdId)
        .eq('user_id', uid);
  }

  // --- Recipe Operations ---
  Future<List<Recipe>> fetchSavedRecipes() async {
    if (isLiveSupabase) {
      final res = await _client!
          .from('recipes')
          .select()
          .order('created_at', ascending: false);
      return (res as List).map((map) => Recipe.fromMap(map)).toList();
    } else {
      return List.unmodifiable(_mockRecipes);
    }
  }

  Future<Recipe> saveRecipe(Recipe recipe) async {
    final uid = currentUserId ?? '00000000-0000-0000-0000-000000000001';
    final normalizedRecipe = recipe.copyWith(
      id: recipe.id.isNotEmpty ? recipe.id : const Uuid().v4(),
      userId: uid,
    );
    if (isLiveSupabase) {
      await _client!
          .from('recipes')
          .upsert(normalizedRecipe.toMap(), onConflict: 'id');
    } else {
      final idx = _mockRecipes.indexWhere((r) => r.id == normalizedRecipe.id);
      if (idx != -1) {
        _mockRecipes[idx] = normalizedRecipe;
      } else {
        _mockRecipes.insert(0, normalizedRecipe);
      }
    }
    return normalizedRecipe;
  }

  Future<void> updateRecipeFavorite(String recipeId, bool isFavorite) async {
    if (isLiveSupabase) {
      await _client!.from('recipes').update({
        'is_favorite': isFavorite,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', recipeId);
    } else {
      final idx = _mockRecipes.indexWhere((r) => r.id == recipeId);
      if (idx != -1) {
        _mockRecipes[idx] = _mockRecipes[idx].copyWith(isFavorite: isFavorite);
      }
    }
  }

  Future<void> deleteRecipe(String recipeId) async {
    if (isLiveSupabase) {
      await _client!.from('recipes').delete().eq('id', recipeId);
    } else {
      _mockRecipes.removeWhere((r) => r.id == recipeId);
    }
  }

  // --- Grocery List Operations ---
  Future<List<GroceryItem>> fetchGroceryItems() async {
    if (isLiveSupabase) {
      final res = await _client!
          .from('grocery_items')
          .select()
          .order('is_checked', ascending: true)
          .order('created_at', ascending: false);
      return (res as List)
          .map((map) => GroceryItem.fromMap(Map<String, dynamic>.from(map)))
          .toList();
    } else {
      return List.unmodifiable(_mockGrocery);
    }
  }

  Future<PantrySaveSummary> upsertOrMergeGroceryItems(
      List<GroceryItem> incoming) async {
    final uid = currentUserId;
    if (isLiveSupabase && uid == null) {
      throw Exception('Please sign in before saving grocery items.');
    }
    final effectiveUid = uid ?? '00000000-0000-0000-0000-000000000001';

    final existing = List<GroceryItem>.from(await fetchGroceryItems());
    final List<GroceryItem> toInsert = [];
    final Map<String, GroceryItem> toUpdateById = {};
    int addedCount = 0;
    int mergedCount = 0;

    for (final rawItem in incoming) {
      final item = rawItem.copyWith(
        id: rawItem.id.isNotEmpty ? rawItem.id : const Uuid().v4(),
        userId: effectiveUid,
        name: rawItem.name.trim(),
      );
      if (item.name.isEmpty) continue;

      int existingIdx = -1;
      double? convertedToExisting;
      for (int i = 0; i < existing.length; i++) {
        if (!existing[i].isChecked &&
            existing[i].normalizedName == item.normalizedName) {
          final converted =
              _convertUnit(item.quantity, item.unit, existing[i].unit);
          if (converted != null) {
            existingIdx = i;
            convertedToExisting = converted;
            break;
          }
        }
      }

      if (existingIdx != -1 && convertedToExisting != null) {
        final target = existing[existingIdx];
        final merged = target.copyWith(
          quantity: _roundQty(target.quantity + convertedToExisting),
          sourceRecipeTitle: item.sourceRecipeTitle ?? target.sourceRecipeTitle,
        );
        existing[existingIdx] = merged;
        toUpdateById[merged.id] = merged;
        mergedCount++;
        continue;
      }

      int batchIdx = -1;
      double? convertedToBatch;
      for (int i = 0; i < toInsert.length; i++) {
        if (toInsert[i].normalizedName == item.normalizedName) {
          final converted =
              _convertUnit(item.quantity, item.unit, toInsert[i].unit);
          if (converted != null) {
            batchIdx = i;
            convertedToBatch = converted;
            break;
          }
        }
      }

      if (batchIdx != -1 && convertedToBatch != null) {
        final target = toInsert[batchIdx];
        toInsert[batchIdx] = target.copyWith(
          quantity: _roundQty(target.quantity + convertedToBatch),
          sourceRecipeTitle: item.sourceRecipeTitle ?? target.sourceRecipeTitle,
        );
        mergedCount++;
        continue;
      }

      toInsert.add(item);
      addedCount++;
    }

    for (final updated in toUpdateById.values) {
      await updateGroceryItem(updated);
    }
    if (toInsert.isNotEmpty) {
      if (isLiveSupabase) {
        await _client!
            .from('grocery_items')
            .insert(toInsert.map((i) => i.toMap()).toList());
      } else {
        _mockGrocery.insertAll(0, toInsert);
      }
    }

    return PantrySaveSummary(addedCount: addedCount, mergedCount: mergedCount);
  }

  Future<void> updateGroceryItem(GroceryItem item) async {
    if (isLiveSupabase) {
      await _client!
          .from('grocery_items')
          .update(item.toUpdateMap())
          .eq('id', item.id);
    } else {
      final idx = _mockGrocery.indexWhere((g) => g.id == item.id);
      if (idx != -1) {
        _mockGrocery[idx] = item;
      }
    }
  }

  Future<void> deleteGroceryItem(String itemId) async {
    if (isLiveSupabase) {
      await _client!.from('grocery_items').delete().eq('id', itemId);
    } else {
      _mockGrocery.removeWhere((g) => g.id == itemId);
    }
  }

  Future<void> deleteGroceryItems(List<String> itemIds) async {
    if (itemIds.isEmpty) return;
    if (isLiveSupabase) {
      await _client!.from('grocery_items').delete().inFilter('id', itemIds);
    } else {
      final idSet = itemIds.toSet();
      _mockGrocery.removeWhere((g) => idSet.contains(g.id));
    }
  }

  // --- Meal Confirmation & Strict Atomic Stock Deduction ---
  Future<void> deleteRecipe(String recipeId) async {
    if (isLiveSupabase) {
      final deleted = await _client!
          .from('recipes')
          .delete()
          .eq('id', recipeId)
          .select();
      if ((deleted as List).isEmpty) {
        throw Exception('Recipe was not deleted.');
      }
    } else {
      _mockRecipes.removeWhere((r) => r.id == recipeId);
    }
  }

  Future<Map<String, dynamic>> deductPantryStock({
    required String recipeTitle,
    String? recipeId,
    required int servings,
    required List<Map<String, dynamic>> items,
  }) async {
    final uid = currentUserId;
    if (!isAuthenticated || uid == null) {
      return {
        'success': false,
        'message': 'Unauthorized: Please sign in before confirming a meal.',
      };
    }

    if (isLiveSupabase) {
      final res = await _client!.rpc('deduct_pantry_stock', params: {
        'p_user_id': uid,
        'p_recipe_id': recipeId,
        'p_recipe_title': recipeTitle,
        'p_servings': servings,
        'p_items': items,
      });
      return Map<String, dynamic>.from(res);
    } else {
      // Pass 1: Strict validation — abort without deducting anything if any item is missing/short.
      final shortages = <Map<String, dynamic>>[];
      final matchedIndices = <int>[];
      final amounts = <double>[];

      for (final item in items) {
        final pantryId = item['pantry_id']?.toString();
        final name = (item['name']?.toString() ?? '').toLowerCase().trim();
        final amount =
            (item['amount'] is num) ? (item['amount'] as num).toDouble() : 0.0;
        final unit = item['unit']?.toString() ?? 'pcs';
        if (amount <= 0) continue;

        int matchIndex = -1;
        if (pantryId != null && pantryId.isNotEmpty) {
          matchIndex = _mockPantry.indexWhere((p) => p.id == pantryId);
        } else {
          matchIndex = _mockPantry.indexWhere((p) =>
              p.normalizedName == name ||
              name.contains(p.normalizedName) ||
              p.normalizedName.contains(name));
        }

        if (matchIndex == -1) {
          shortages.add({
            'item_name': item['name']?.toString() ?? name,
            'required_amount': amount,
            'available_amount': 0,
            'unit': unit,
            'reason': 'missing',
          });
        } else if (_mockPantry[matchIndex].quantity + 0.0001 < amount) {
          shortages.add({
            'item_name': item['name']?.toString() ?? name,
            'pantry_name': _mockPantry[matchIndex].name,
            'required_amount': amount,
            'available_amount': _mockPantry[matchIndex].quantity,
            'unit': _mockPantry[matchIndex].unit,
            'reason': 'insufficient',
          });
        } else {
          matchedIndices.add(matchIndex);
          amounts.add(amount);
        }
        remainingInRecipeUnit =
            (remainingInRecipeUnit - takeInRecipeUnit).clamp(0.0, double.infinity);
        deductedAny = true;

        details.add({
          'item_name': name,
          'pantry_id': match.id,
          'previous_quantity': match.quantity,
          'deducted_amount': _roundQty(takeInPantryUnit),
          'remaining_quantity': newQty,
          'unit': match.unit,
          'recipe_amount': _roundQty(takeInRecipeUnit),
          'recipe_unit': recipeUnit,
          'status': 'deducted',
        });
      }

      if (!anyConvertible) {
        unitMismatchCount++;
        details.add({
          'item_name': name,
          'deducted_amount': 0,
          'recipe_amount': amount,
          'recipe_unit': recipeUnit,
          'pantry_quantity': firstMismatch?.quantity ?? 0,
          'unit': firstMismatch?.unit ?? '',
          'status': 'unit_mismatch',
        });
      } else if (deductedAny) {
        deductedCount++;
        if (remainingInRecipeUnit > 0.0001) {
          insufficientCount++;
        }
      } else {
        notFoundCount++;
        details.add({
          'item_name': name,
          'deducted_amount': 0,
          'recipe_amount': amount,
          'recipe_unit': recipeUnit,
          'status': 'not_found',
        });
      }

      if (shortages.isNotEmpty) {
        return {
          'success': false,
          'blocked': true,
          'message':
              'Cannot cook yet: some ingredients are missing or insufficient in your pantry.',
          'shortages': shortages,
        };
      }

      // Pass 2: Deduct all validated items.
      for (int i = 0; i < matchedIndices.length; i++) {
        final idx = matchedIndices[i];
        final existing = _mockPantry[idx];
        final newQty = _roundQty(
          (existing.quantity - amounts[i]).clamp(0.0, double.infinity),
        );
        _mockPantry[idx] = existing.copyWith(quantity: newQty);
      }

      return {
        'success': true,
        'deducted_items_count': matchedIndices.length,
        'details':
            'Deducted ${matchedIndices.length} items from virtual pantry.'
      };
    }

    return {
      'success': true,
      'deducted_items_count': deductedCount,
      'not_found_count': notFoundCount,
      'unit_mismatch_count': unitMismatchCount,
      'insufficient_count': insufficientCount,
      'details': details,
    };
  }
}