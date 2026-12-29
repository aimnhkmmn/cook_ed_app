import 'dart:async';
import 'dart:typed_data';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/services/supabase_service.dart';
import '../core/services/api_service.dart';
import '../models/household.dart';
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

  String? _currentUserName;
  Household? _currentHousehold;
  List<HouseholdMember> _householdMembers = [];

  List<PantryItem> _pantryItems = [];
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
  List<PantryItem> get pantryItems => _pantryItems;
  List<Recipe> get savedRecipes => _savedRecipes;
  Recipe? get currentRecipe => _currentRecipe;
  int get targetServings => _targetServings;
  bool get isIngesting => _isIngesting;
  String get ingestStatusText => _ingestStatusText;
  double get ingestProgress => _ingestProgress;
  String get backendUrl => _api.baseUrl;
  bool get isSupabaseConfigured => _supabase.isSupabaseConfigured;
  bool get isLiveSupabase => _supabase.isLiveSupabase;
  String? get currentUserEmail => _supabase.currentUserEmail;
  String? get currentUserName => _currentUserName ?? _supabase.currentUserFallbackName;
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
    await refreshRecipes();
    notifyListeners();
  }

  void _clearUserData() {
    _currentUserName = null;
    _currentHousehold = null;
    _householdMembers = [];
    _pantryItems = [];
    _savedRecipes = [];
    _currentRecipe = null;
    _selectedCategory = 'All';
    _searchQuery = '';
    _onlyExpiringFilter = false;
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

  Future<PantrySaveSummary> addPantryItem({
    required String name,
    required double quantity,
    required String unit,
    String category = 'Other',
    DateTime? expiryDate,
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
    final summary = await _supabase.upsertOrMergePantryItems([newItem]);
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

  Future<PantrySaveSummary> addReceiptItems(List<ReceiptScannedItem> items) async {
    final List<PantryItem> toSave = [];
    final now = DateTime.now();

    for (final scanned in items) {
      if (scanned.isSelected && scanned.name.trim().isNotEmpty) {
        toSave.add(PantryItem(
          id: const Uuid().v4(),
          userId: _supabase.currentUserId ?? const Uuid().v4(),
          householdId: _currentHousehold?.id,
          name: scanned.name.trim(),
          quantity: scanned.quantity > 0 ? scanned.quantity : 1.0,
          unit: scanned.unit,
          category: scanned.category,
          createdAt: now,
        ));
      }
    }

    if (toSave.isEmpty) {
      throw Exception('Please select at least one valid grocery item to save.');
    }

    final summary = await _supabase.upsertOrMergePantryItems(toSave);
    await refreshPantry();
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

      await _supabase.saveRecipe(recipe);
      await refreshRecipes();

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

  // --- Saved Recipes Actions ---
  Future<void> refreshRecipes() async {
    try {
      _savedRecipes = await _supabase.fetchSavedRecipes();
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching recipes: $e');
    }
  }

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

    _setLoading(true);
    try {
      final defaultServings =
          targetRecipe.defaultServings > 0 ? targetRecipe.defaultServings : 2;
      final scaleFactor = targetCount / defaultServings;
      final deductionItems = targetRecipe.ingredients.map((ing) {
        return {
          'name': ing.name,
          'amount': double.parse((ing.amount * scaleFactor).toStringAsFixed(2)),
          'unit': ing.unit,
        };
      }).toList();

      final result = await _supabase.deductPantryStock(
        recipeTitle: targetRecipe.title,
        recipeId: targetRecipe.id,
        servings: targetCount,
        items: deductionItems,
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