import 'dart:async';
import 'dart:typed_data';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/services/supabase_service.dart';
import '../core/services/api_service.dart';
import '../core/services/stock_calculator.dart';
import '../models/grocery_item.dart';
import '../models/household.dart';
import '../models/ingredient.dart';
import '../models/pantry_item.dart';
import '../models/recipe.dart';
import '../models/stock_status.dart';
import '../models/receipt_item.dart';

class AppProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService();
  final ApiService _api = ApiService();

  StreamSubscription<AuthState>? _authSub;

  // State Variables
  bool _isInitialized = false;
  bool _isLoading = false;
  String? _errorMessage;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  bool _onlyExpiringFilter = false;
  bool _onlyFavoritesFilter = false;

  String? _currentUserName;
  Household? _currentHousehold;
  List<HouseholdMember> _householdMembers = [];

  List<PantryItem> _pantryItems = [];
  List<GroceryItem> _groceryItems = [];
  List<Recipe> _savedRecipes = [];
  Recipe? _currentRecipe;
  int _targetServings = 2;

  // Video ingestion pipeline states
  String _ingestStatusText = '';
  double _ingestProgress = 0.0;
  bool _isIngesting = false;

  // Getters
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _supabase.isAuthenticated;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  bool get onlyExpiringFilter => _onlyExpiringFilter;
  bool get onlyFavoritesFilter => _onlyFavoritesFilter;
  List<PantryItem> get pantryItems => _pantryItems;
  List<GroceryItem> get groceryItems => _groceryItems;
  int get uncheckedGroceryCount =>
      _groceryItems.where((g) => !g.isChecked).length;
  int get checkedGroceryCount => _groceryItems.where((g) => g.isChecked).length;
  List<Recipe> get savedRecipes => _savedRecipes;
  List<Recipe> get filteredSavedRecipes {
    if (!_onlyFavoritesFilter) return _savedRecipes;
    return _savedRecipes.where((r) => r.isFavorite).toList();
  }
  int get favoriteRecipesCount =>
      _savedRecipes.where((r) => r.isFavorite).length;
  Recipe? get currentRecipe => _currentRecipe;
  int get targetServings => _targetServings;
  bool get isIngesting => _isIngesting;
  String get ingestStatusText => _ingestStatusText;
  double get ingestProgress => _ingestProgress;
  String get backendUrl => _api.baseUrl;
  bool get isSupabaseConfigured => _supabase.isSupabaseConfigured;
  bool get isLiveSupabase => _supabase.isLiveSupabase;
  String? get currentUserEmail => _supabase.currentUserEmail;
  String? get currentUserName =>
      _currentUserName ?? _supabase.currentUserFallbackName;
  Household? get currentHousehold => _currentHousehold;
  List<HouseholdMember> get householdMembers => _householdMembers;

  List<PantryItem> get expiredPantryItems =>
      _pantryItems.where((item) => item.isExpired).toList();

  List<PantryItem> get expiringSoonPantryItems =>
      _pantryItems.where((item) => item.isExpiringSoon).toList();

  int get expiryAlertCount =>
      _pantryItems.where((item) => item.isExpired || item.isExpiringSoon).length;

  set backendUrl(String url) {
    _api.baseUrl = url;
    notifyListeners();
  }

  bool isRecipeSaved(String recipeId) =>
      _savedRecipes.any((r) => r.id == recipeId);

  // Filtered Pantry Items
  List<PantryItem> get filteredPantryItems {
    return _pantryItems.where((item) {
      final matchesCategory =
          _selectedCategory == 'All' || item.category == _selectedCategory;
      final matchesSearch = _searchQuery.isEmpty ||
          item.name.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesExpiry =
          !_onlyExpiringFilter || item.isExpired || item.isExpiringSoon;
      return matchesCategory && matchesSearch && matchesExpiry;
    }).toList();
  }

  // Current Stock Status Breakdown for Current Recipe
  List<IngredientStockStatus> get currentStockStatus {
    if (_currentRecipe == null) return [];
    return _api.checkStock(
      recipe: _currentRecipe!,
      targetServings: _targetServings,
      pantryItems: _pantryItems,
    );
  }

  bool get areAllIngredientsAdequate {
    final statusList = currentStockStatus;
    if (statusList.isEmpty) return false;
    return statusList.every((s) => s.badgeType == StockBadgeType.adequate);
  }

  String _formatAuthError(Object e) {
    if (e is AuthException) {
      return e.message;
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  // --- Initializer ---
  Future<void> initialize() async {
    _setLoading(true);
    await _supabase.initialize();

    _authSub?.cancel();
    _authSub = _supabase.authStateChanges?.listen((authState) async {
      if (authState.event == AuthChangeEvent.signedOut) {
        _clearUserData();
        notifyListeners();
      } else if (authState.event == AuthChangeEvent.signedIn) {
        await _loadUserData();
      }
    });

    if (_supabase.isAuthenticated) {
      await _loadUserData();
    }

    _isInitialized = true;
    _setLoading(false);
  }

  Future<void> _loadUserData() async {
    _currentUserName = await _supabase.fetchProfileFullName();
    await refreshHousehold();
    await refreshPantry();
    await refreshGroceryList();
    await refreshRecipes();
    notifyListeners();
  }

  void _clearUserData() {
    _currentUserName = null;
    _currentHousehold = null;
    _householdMembers = [];
    _pantryItems = [];
    _groceryItems = [];
    _savedRecipes = [];
    _currentRecipe = null;
    _selectedCategory = 'All';
    _searchQuery = '';
    _onlyExpiringFilter = false;
    _onlyFavoritesFilter = false;
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  // --- Supabase Authentication ---
  Future<String?> signInWithSupabase({
    required String email,
    required String password,
  }) async {
    _setLoading(true);
    try {
      await _supabase.signIn(email: email.trim(), password: password);
      await _loadUserData();
      _setLoading(false);
      return null;
    } catch (e) {
      _setLoading(false);
      return _formatAuthError(e);
    }
  }

  Future<String?> signUpWithSupabase({
    required String email,
    required String password,
    String? fullName,
  }) async {
    _setLoading(true);
    try {
      await _supabase.signUp(
        email: email.trim(),
        password: password,
        fullName: fullName,
      );
      if (_supabase.isAuthenticated) {
        await _loadUserData();
        _setLoading(false);
        return null;
      }
      _setLoading(false);
      return 'Account created! Please check your email to confirm, then sign in.';
    } catch (e) {
      _setLoading(false);
      return _formatAuthError(e);
    }
  }

  Future<void> signOutFromSupabase() async {
    _setLoading(true);
    try {
      await _supabase.signOut();
    } finally {
      _clearUserData();
      _setLoading(false);
    }
  }

  // --- Household Sharing ---
  Future<void> refreshHousehold() async {
    _currentHousehold = await _supabase.fetchCurrentHousehold();
    if (_currentHousehold != null) {
      _householdMembers =
          await _supabase.fetchHouseholdMembers(_currentHousehold!.id);
    } else {
      _householdMembers = [];
    }
    notifyListeners();
  }

  Future<String?> createHousehold(String name) async {
    _setLoading(true);
    try {
      _currentHousehold = await _supabase.createHousehold(name);
      _householdMembers =
          await _supabase.fetchHouseholdMembers(_currentHousehold!.id);
      await refreshPantry();
      await refreshGroceryList();
      _setLoading(false);
      return null;
    } catch (e) {
      _setLoading(false);
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String?> joinHousehold(String inviteCode) async {
    _setLoading(true);
    try {
      _currentHousehold = await _supabase.joinHouseholdByCode(inviteCode);
      _householdMembers =
          await _supabase.fetchHouseholdMembers(_currentHousehold!.id);
      await refreshPantry();
      await refreshGroceryList();
      _setLoading(false);
      return null;
    } catch (e) {
      _setLoading(false);
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String?> leaveHousehold() async {
    final hh = _currentHousehold;
    if (hh == null) return null;
    _setLoading(true);
    try {
      await _supabase.leaveHousehold(hh.id);
      _currentHousehold = null;
      _householdMembers = [];
      await refreshPantry();
      await refreshGroceryList();
      _setLoading(false);
      return null;
    } catch (e) {
      _setLoading(false);
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  // --- Filters & Portion Controls ---
  void setSelectedCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void toggleOnlyExpiringFilter() {
    _onlyExpiringFilter = !_onlyExpiringFilter;
    notifyListeners();
  }

  void setOnlyExpiringFilter(bool value) {
    _onlyExpiringFilter = value;
    notifyListeners();
  }

  void setOnlyFavoritesFilter(bool value) {
    _onlyFavoritesFilter = value;
    notifyListeners();
  }

  void setTargetServings(int servings) {
    if (servings > 0 && servings <= 30) {
      _targetServings = servings;
      notifyListeners();
    }
  }

  void setCurrentRecipe(Recipe recipe) {
    _currentRecipe = recipe;
    _targetServings = recipe.defaultServings;
    notifyListeners();
  }

  // --- Pantry Actions ---
  Future<void> refreshPantry() async {
    try {
      _pantryItems = await _supabase.fetchPantryItems();
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Failed to load pantry: $e';
      notifyListeners();
    }
  }

  List<PantryItem> findPossiblePantryDuplicates(String itemName) {
    return StockCalculator.findPossibleDuplicates(itemName, _pantryItems);
  }

  Future<PantrySaveSummary> addPantryItem({
    required String name,
    required double quantity,
    required String unit,
    String category = 'Other',
    DateTime? expiryDate,
    String? mergeIntoPantryId,
  }) async {
    final newItem = PantryItem(
      id: const Uuid().v4(),
      userId: _supabase.currentUserId ?? const Uuid().v4(),
      householdId: _currentHousehold?.id,
      name: name.trim(),
      quantity: quantity,
      unit: unit,
      category: category,
      expiryDate: expiryDate,
      createdAt: DateTime.now(),
    );
    final summary = await _supabase.upsertOrMergePantryItems(
      [newItem],
      mergeTargets: mergeIntoPantryId != null
          ? {newItem.id: mergeIntoPantryId}
          : const {},
    );
    await refreshPantry();
    return summary;
  }

  Future<void> updatePantryItem({
    required PantryItem existing,
    required String name,
    required double quantity,
    required String unit,
    required String category,
    DateTime? expiryDate,
    bool clearExpiryDate = false,
  }) async {
    final updated = existing.copyWith(
      name: name.trim(),
      quantity: quantity,
      unit: unit,
      category: category,
      expiryDate: expiryDate,
      clearExpiryDate: clearExpiryDate,
    );
    await _supabase.updatePantryItem(updated);
    await refreshPantry();
  }

  Future<void> updateItemQuantity(String itemId, double newQuantity) async {
    await _supabase.updatePantryQuantity(itemId, newQuantity);
    await refreshPantry();
  }

  Future<void> deletePantryItem(String itemId) async {
    await _supabase.deletePantryItem(itemId);
    await refreshPantry();
  }

  Future<PantrySaveSummary> addReceiptItems(
    List<ReceiptScannedItem> items, {
    Map<int, String> mergeTargetsByIndex = const {},
  }) async {
    final List<PantryItem> toSave = [];
    final Map<String, String> mergeTargets = {};
    final now = DateTime.now();

    for (int i = 0; i < items.length; i++) {
      final scanned = items[i];
      if (scanned.isSelected && scanned.name.trim().isNotEmpty) {
        final newId = const Uuid().v4();
        toSave.add(PantryItem(
          id: newId,
          userId: _supabase.currentUserId ?? const Uuid().v4(),
          householdId: _currentHousehold?.id,
          name: scanned.name.trim(),
          quantity: scanned.quantity > 0 ? scanned.quantity : 1.0,
          unit: scanned.unit,
          category: scanned.category,
          createdAt: now,
        ));
        final chosenTarget = mergeTargetsByIndex[i];
        if (chosenTarget != null && chosenTarget.isNotEmpty) {
          mergeTargets[newId] = chosenTarget;
        }
      }
    }

    if (toSave.isEmpty) {
      throw Exception('Please select at least one valid grocery item to save.');
    }

    final summary = await _supabase.upsertOrMergePantryItems(
      toSave,
      mergeTargets: mergeTargets,
    );
    await refreshPantry();
    return summary;
  }

  // --- Grocery List Actions ---
  Future<void> refreshGroceryList() async {
    try {
      _groceryItems = await _supabase.fetchGroceryItems();
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching grocery list: $e');
    }
  }

  Future<PantrySaveSummary> addGroceryItem({
    required String name,
    required double quantity,
    required String unit,
    String category = 'Other',
    String? sourceRecipeTitle,
  }) async {
    final item = GroceryItem(
      id: const Uuid().v4(),
      userId: _supabase.currentUserId ?? const Uuid().v4(),
      householdId: _currentHousehold?.id,
      name: name.trim(),
      quantity: quantity > 0 ? quantity : 1.0,
      unit: unit,
      category: category,
      sourceRecipeTitle: sourceRecipeTitle,
      createdAt: DateTime.now(),
    );
    final summary = await _supabase.upsertOrMergeGroceryItems([item]);
    await refreshGroceryList();
    return summary;
  }

  Future<PantrySaveSummary> addMissingIngredientsToGroceryList({
    required Recipe recipe,
    required List<IngredientStockStatus> stockStatusList,
  }) async {
    final uid = _supabase.currentUserId ?? const Uuid().v4();
    final now = DateTime.now();
    final itemsToAdd = <GroceryItem>[];

    for (final status in stockStatusList) {
      if (status.badgeType == StockBadgeType.adequate) continue;
      final buyAmount = status.shortageAmount;
      if (buyAmount <= 0) continue;
      itemsToAdd.add(GroceryItem(
        id: const Uuid().v4(),
        userId: uid,
        householdId: _currentHousehold?.id,
        name: status.ingredientName.trim(),
        quantity: buyAmount,
        unit: status.requiredUnit,
        category: status.category,
        sourceRecipeTitle: recipe.title,
        createdAt: now,
      ));
    }

    if (itemsToAdd.isEmpty) {
      return const PantrySaveSummary(addedCount: 0, mergedCount: 0);
    }

    final summary = await _supabase.upsertOrMergeGroceryItems(itemsToAdd);
    await refreshGroceryList();
    return summary;
  }

  Future<void> toggleGroceryItemChecked(GroceryItem item) async {
    final updated = item.copyWith(isChecked: !item.isChecked);
    await _supabase.updateGroceryItem(updated);
    await refreshGroceryList();
  }

  Future<void> updateGroceryItem({
    required GroceryItem existing,
    required String name,
    required double quantity,
    required String unit,
    required String category,
  }) async {
    final updated = existing.copyWith(
      name: name.trim(),
      quantity: quantity > 0 ? quantity : 1.0,
      unit: unit,
      category: category,
    );
    await _supabase.updateGroceryItem(updated);
    await refreshGroceryList();
  }

  Future<void> deleteGroceryItem(String itemId) async {
    await _supabase.deleteGroceryItem(itemId);
    await refreshGroceryList();
  }

  Future<PantrySaveSummary> moveCheckedGroceryItemsToPantry() async {
    final checked = _groceryItems.where((g) => g.isChecked).toList();
    if (checked.isEmpty) {
      return const PantrySaveSummary(addedCount: 0, mergedCount: 0);
    }
    final uid = _supabase.currentUserId ?? const Uuid().v4();
    final now = DateTime.now();
    final pantryBatch = checked
        .map((g) => PantryItem(
              id: const Uuid().v4(),
              userId: uid,
              householdId: _currentHousehold?.id,
              name: g.name,
              quantity: g.quantity,
              unit: g.unit,
              category: g.category,
              createdAt: now,
            ))
        .toList();

    final summary = await _supabase.upsertOrMergePantryItems(pantryBatch);
    await _supabase.deleteGroceryItems(checked.map((g) => g.id).toList());
    await refreshPantry();
    await refreshGroceryList();
    return summary;
  }

  // --- Receipt OCR Action (no fake fallback; surfaces real errors) ---
  Future<List<ReceiptScannedItem>> scanReceiptImage(
    Uint8List bytes, {
    String filename = 'receipt.jpg',
  }) async {
    _errorMessage = null;
    _setLoading(true);
    try {
      final items = await _api.scanReceipt(
        imageBytes: bytes,
        filename: filename,
      );
      _setLoading(false);
      return items;
    } catch (e) {
      _setLoading(false);
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      rethrow;
    }
  }

  // --- Video Recipe Ingestion Action ---
  // Leaves recipe unsaved so the user can review, swap/edit ingredients,
  // and explicitly Save to Menu or add to Favorites.
  Future<Recipe?> ingestVideoUrl(String url) async {
    _isIngesting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _ingestStatusText = 'Extracting audio from video (yt-dlp)...';
      _ingestProgress = 0.3;
      notifyListeners();
      await Future.delayed(const Duration(milliseconds: 600));

      _ingestStatusText = 'Transcribing spoken dialogue (Whisper AI)...';
      _ingestProgress = 0.65;
      notifyListeners();
      await Future.delayed(const Duration(milliseconds: 600));

      _ingestStatusText = 'Structuring ingredients & steps (Gemini Flash)...';
      _ingestProgress = 0.9;
      notifyListeners();

      final rawRecipe = await _api.ingestVideo(url);
      final recipe = rawRecipe.copyWith(
        id: rawRecipe.id.isNotEmpty ? rawRecipe.id : const Uuid().v4(),
        userId: _supabase.currentUserId ?? const Uuid().v4(),
      );
      _currentRecipe = recipe;
      _targetServings = recipe.defaultServings;

      _ingestStatusText = 'Recipe ready!';
      _ingestProgress = 1.0;
      _isIngesting = false;
      notifyListeners();
      return recipe;
    } catch (e) {
      _isIngesting = false;
      _errorMessage = 'Failed to ingest video: $e';
      notifyListeners();
      return null;
    }
  }

  // --- Saved Recipes & Favorites Actions ---
  Future<void> refreshRecipes() async {
    try {
      _savedRecipes = await _supabase.fetchSavedRecipes();
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching recipes: $e');
    }
  }

  Future<Recipe> saveRecipe(Recipe recipe) async {
    final saved = await _supabase.saveRecipe(recipe);
    if (_currentRecipe?.id == saved.id) {
      _currentRecipe = saved;
    }
    await refreshRecipes();
    return saved;
  }

  Future<bool> toggleFavoriteRecipe(Recipe recipe) async {
    final nextFav = !recipe.isFavorite;
    final updated = recipe.copyWith(isFavorite: nextFav);

    if (isRecipeSaved(recipe.id)) {
      await _supabase.updateRecipeFavorite(recipe.id, nextFav);
      if (_currentRecipe?.id == recipe.id) {
        _currentRecipe = updated;
      }
      await refreshRecipes();
    } else {
      // Favoriting an unsaved parsed recipe automatically saves it to menu.
      await saveRecipe(updated);
    }
    return nextFav;
  }

  Future<void> deleteRecipe(String recipeId) async {
    await _supabase.deleteRecipe(recipeId);
    if (_currentRecipe?.id == recipeId) {
      _currentRecipe = _currentRecipe!.copyWith(id: const Uuid().v4());
    }
    await refreshRecipes();
  }

  /// Edits or maps a recipe ingredient to a chosen pantry item.
  /// If the recipe is already saved, persists the updated ingredients immediately.
  Future<void> updateRecipeIngredient({
    required int index,
    required Ingredient updatedIngredient,
  }) async {
    final recipe = _currentRecipe;
    if (recipe == null || index < 0 || index >= recipe.ingredients.length) {
      return;
    }
    final nextIngredients = List<Ingredient>.from(recipe.ingredients);
    nextIngredients[index] = updatedIngredient;
    final updatedRecipe = recipe.copyWith(ingredients: nextIngredients);
    _currentRecipe = updatedRecipe;
    notifyListeners();

    if (isRecipeSaved(updatedRecipe.id)) {
      await _supabase.saveRecipe(updatedRecipe);
      await refreshRecipes();
    }
  }

  // --- Meal Confirmation & Strict Atomic Stock Deduction ---
  /// Returns null on success, or an error message.
  Future<String?> deleteRecipe(String recipeId) async {
    try {
      await _supabase.deleteRecipe(recipeId);
      if (_currentRecipe?.id == recipeId) _currentRecipe = null;
      await refreshRecipes();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  // --- Meal Confirmation & Atomic Stock Deduction ---
  Future<Map<String, dynamic>> confirmMealAndDeductStock({
    Recipe? recipe,
    int? servings,
  }) async {
    final targetRecipe = recipe ?? _currentRecipe;
    final targetCount = servings ?? _targetServings;

    if (targetRecipe == null) {
      return {'success': false, 'message': 'No recipe selected'};
    }
        if (!isAuthenticated) {
      return {
        'success': false,
        'message': 'Please sign in before confirming a meal.',
      };
    }
    // Strict client-side guard using StockCalculator (supports manual pantry mappings & unit conversion)
    final stockStatus = StockCalculator.check(
      recipe: targetRecipe,
      targetServings: targetCount,
      pantryItems: _pantryItems,
    );
    final unavailable = stockStatus
        .where((s) => s.badgeType != StockBadgeType.adequate)
        .toList();
    if (unavailable.isNotEmpty) {
      final names = unavailable.map((s) => s.ingredientName).join(', ');
      return {
        'success': false,
        'blocked': true,
        'message':
            'Cannot cook yet: insufficient or missing stock for $names. Link another pantry item or add missing items to your Grocery List.',
      };
    }

    final deductionPlan = StockCalculator.buildDeductionPlan(
      recipe: targetRecipe,
      targetServings: targetCount,
      pantryItems: _pantryItems,
    );
    if (deductionPlan == null || deductionPlan.isEmpty) {
      return {
        'success': false,
        'blocked': true,
        'message':
            'Cannot cook yet: combined pantry stock is not enough for all ingredients.',
      };
    }

    _setLoading(true);
    try {
      final result = await _supabase.deductPantryStock(
        recipeTitle: targetRecipe.title,
        recipeId: isRecipeSaved(targetRecipe.id) ? targetRecipe.id : null,
        servings: targetCount,
        items: deductionPlan,
      );

      if (result['success'] == true) {
        await refreshPantry();
      }
      _setLoading(false);
      return result;
    } catch (e) {
      _setLoading(false);
      return {'success': false, 'message': 'Deduction failed: $e'};
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}