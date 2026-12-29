// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ingredient.dart';
import '../../models/pantry_item.dart';
import '../../models/recipe.dart';
import '../../models/stock_status.dart';
import '../../widgets/portion_selector.dart';
import '../../widgets/stock_badge.dart';
import '../pantry/grocery_list_screen.dart';
import 'meal_confirmation_dialog.dart';

class RecipeDetailScreen extends StatefulWidget {
  final Recipe recipe;

  const RecipeDetailScreen({super.key, required this.recipe});

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  bool _isAddingGrocery = false;
  bool _isSavingRecipe = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().setCurrentRecipe(widget.recipe);
    });
  }

  Future<void> _saveRecipe(Recipe recipe) async {
    setState(() => _isSavingRecipe = true);
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await provider.saveRecipe(recipe);
      if (!mounted) return;
      setState(() => _isSavingRecipe = false);
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            'Recipe saved to your menu!',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingRecipe = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Failed to save recipe: $e'),
        ),
      );
    }
  }

  Future<void> _toggleFavorite(Recipe recipe) async {
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final isNowFav = await provider.toggleFavoriteRecipe(recipe);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isNowFav
                ? 'Added "${recipe.title}" to Favorites!'
                : 'Removed from Favorites.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Could not update favorite: $e'),
        ),
      );
    }
  }

  Future<void> _addMissingToGroceryList(
    Recipe recipe,
    List<IngredientStockStatus> stockStatusList,
  ) async {
    setState(() => _isAddingGrocery = true);
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final summary = await provider.addMissingIngredientsToGroceryList(
        recipe: recipe,
        stockStatusList: stockStatusList,
      );
      if (!mounted) return;
      setState(() => _isAddingGrocery = false);
      final parts = <String>[];
      if (summary.addedCount > 0) parts.add('${summary.addedCount} added');
      if (summary.mergedCount > 0) parts.add('${summary.mergedCount} merged');
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            parts.isEmpty
                ? 'All ingredients are already stocked!'
                : 'Added to Grocery List: ${parts.join(', ')}.',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold),
          ),
          action: SnackBarAction(
            label: 'View',
            textColor: Colors.white,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const GroceryListScreen()),
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAddingGrocery = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Could not add to grocery list: $e'),
        ),
      );
    }
  }

  Future<void> _openIngredientMapper(
    int index,
    Ingredient ingredient,
    IngredientStockStatus status,
  ) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _IngredientEditAndMapSheet(
        ingredientIndex: index,
        ingredient: ingredient,
        status: status,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final recipe = (provider.currentRecipe?.id == widget.recipe.id
            ? provider.currentRecipe
            : null) ??
        provider.savedRecipes.cast<Recipe?>().firstWhere(
              (r) => r?.id == widget.recipe.id,
              orElse: () => null,
            ) ??
        widget.recipe;
    final stockStatusList = provider.currentStockStatus;
    final targetServings = provider.targetServings;
    final isSaved = provider.isRecipeSaved(recipe.id);
    final allAdequate = provider.areAllIngredientsAdequate;
    final unavailableCount = stockStatusList
        .where((s) => s.badgeType != StockBadgeType.adequate)
        .length;
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Scaffold(
      appBar: AppBar(
        title: Text(recipe.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: recipe.isFavorite
                ? 'Remove from Favorites'
                : 'Add to Favorites',
            icon: Icon(
              recipe.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: recipe.isFavorite ? AppTheme.chili : null,
            ),
            onPressed: () => _toggleFavorite(recipe),
          ),
          IconButton(
            tooltip: isSaved ? 'Update Saved Recipe' : 'Save Recipe to Menu',
            icon: _isSavingRecipe
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_add_outlined,
                    color: isSaved ? AppTheme.primaryGreen : null,
                  ),
            onPressed: _isSavingRecipe ? null : () => _saveRecipe(recipe),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Unsaved banner after video parsing
            if (!isSaved)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.accentAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.accentAmber.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bookmark_add_outlined,
                        color: AppTheme.paprikaDark, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Review or match ingredients, then save this recipe to your menu.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed:
                          _isSavingRecipe ? null : () => _saveRecipe(recipe),
                      child: const Text(
                        'Save',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),

            // Recipe Header Banner
            Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.only(top: 8),
              color: Theme.of(context).cardTheme.color,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.accentOrange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.accentOrange),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_rounded,
                                size: 14, color: AppTheme.accentOrange),
                            const SizedBox(width: 4),
                            Text(
                              recipe.sourcePlatform,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.accentOrange,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (recipe.isFavorite) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.chili.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.favorite_rounded,
                                  size: 13, color: AppTheme.chili),
                              SizedBox(width: 4),
                              Text(
                                'Favorite',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.chili,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Spacer(),
                      Row(
                        children: [
                          Icon(Icons.timer_outlined,
                              size: 16, color: mutedColor),
                          const SizedBox(width: 4),
                          Text(
                            '${recipe.prepTimeMinutes + recipe.cookTimeMinutes} mins',
                            style: TextStyle(color: mutedColor, fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    recipe.title,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  if (recipe.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      recipe.description,
                      style: TextStyle(
                          color: mutedColor, fontSize: 13, height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Portion Scaling Controller (Pax Stepper)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: PortionSelector(
                servings: targetServings,
                onServingsChanged: (val) => provider.setTargetServings(val),
              ),
            ),
            const SizedBox(height: 16),

            // Ingredients Header with Stock Readiness Summary
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Ingredients',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '(${recipe.ingredients.length})',
                        style: TextStyle(fontSize: 14, color: mutedColor),
                      ),
                    ],
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (allAdequate
                              ? AppTheme.cardamom
                              : AppTheme.chili)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      allAdequate
                          ? '✓ 100% Stocked'
                          : '! $unavailableCount Unavailable',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: allAdequate ? AppTheme.cardamom : AppTheme.chili,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Tap any ingredient to edit its amount or match it to a different item in your pantry (e.g., "Chicken Breast" → "Whole Chicken").',
                style: TextStyle(fontSize: 12, color: mutedColor),
              ),
            ),

            // Ingredients List with Dynamic Scaling, Swap/Edit, and Status Badges
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: stockStatusList.length,
              itemBuilder: (context, index) {
                final status = stockStatusList[index];
                final ing = recipe.ingredients[index];
                return _IngredientStockCard(
                  status: status,
                  onTap: () => _openIngredientMapper(index, ing, status),
                );
              },
            ),

            // Add Unavailable Items to Grocery List button
            if (unavailableCount > 0)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryGreen,
                    side: const BorderSide(color: AppTheme.primaryGreen),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _isAddingGrocery
                      ? null
                      : () =>
                          _addMissingToGroceryList(recipe, stockStatusList),
                  icon: _isAddingGrocery
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_shopping_cart_rounded),
                  label: Text(
                    'Add $unavailableCount Unavailable Item${unavailableCount == 1 ? '' : 's'} to Grocery List',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),

            const SizedBox(height: 16),

            // Sequential Cooking Instructions
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Text(
                    'Step-by-Step Instructions',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '(${recipe.instructions.length} steps)',
                    style: TextStyle(fontSize: 14, color: mutedColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: recipe.instructions.length,
              itemBuilder: (context, index) {
                final step = recipe.instructions[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: CheckboxListTile(
                    activeColor: AppTheme.primaryGreen,
                    value: step.isCompleted,
                    onChanged: (val) {
                      setState(() => step.isCompleted = val ?? false);
                    },
                    secondary: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: step.isCompleted
                            ? AppTheme.primaryGreen.withValues(alpha: 0.2)
                            : Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${step.stepNumber}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: step.isCompleted
                              ? AppTheme.primaryGreen
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    title: Text(
                      step.instruction,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        decoration: step.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: step.isCompleted
                            ? Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.45)
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor:
                allAdequate ? AppTheme.primaryGreen : AppTheme.chili,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: () async {
            final result = await showDialog<Map<String, dynamic>>(
              context: context,
              builder: (ctx) => MealConfirmationDialog(
                recipe: recipe,
                targetServings: targetServings,
                stockStatusList: stockStatusList,
              ),
            );

            if (result != null && result['success'] == true && context.mounted) {
              _showSuccessDialog(context, recipe, targetServings, result);
            }
          },
          icon: Icon(
            allAdequate ? Icons.restaurant_menu_rounded : Icons.block_rounded,
          ),
          label: Text(
            allAdequate
                ? 'Cook This Meal (Auto-Deduct for $targetServings Pax)'
                : 'Cannot Cook — $unavailableCount Item${unavailableCount == 1 ? '' : 's'} Unavailable',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  void _showSuccessDialog(
    BuildContext context,
    Recipe recipe,
    int targetServings,
    Map<String, dynamic> result,
  ) {
    final deductedCount =
        (result['deducted_items_count'] as num?)?.toInt() ?? 0;
    final notes = <String>[];
    for (final (key, label) in [
      ('not_found_count', 'not found'),
      ('unit_mismatch_count', 'unit mismatch'),
      ('insufficient_count', 'insufficient'),
    ]) {
      final count = (result[key] as num?)?.toInt() ?? 0;
      if (count > 0) notes.add('$count $label');
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.celebration_rounded,
                color: AppTheme.primaryGreen, size: 28),
            SizedBox(width: 8),
            Text('Bon Appétit!'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Successfully logged cooking ${recipe.title} for $targetServings pax.',
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.sync_rounded,
                      color: AppTheme.primaryGreen, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Deducted $deductedCount ${deductedCount == 1 ? 'item' : 'items'} from your pantry.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                notes.join(' · '),
                style: TextStyle(fontSize: 12, color: Colors.grey[400]),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            child: const Text('View Updated Pantry'),
          ),
        ],
      ),
    );
  }
}

class _IngredientStockCard extends StatelessWidget {
  final IngredientStockStatus status;
  final VoidCallback onTap;

  const _IngredientStockCard({
    required this.status,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Visual Status Badge
              StockBadge(status: status, compact: true),
              const SizedBox(width: 12),

              // Scaled Ingredient Name, Linked Pantry Item & Status Description
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.ingredientName,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    if (status.isManuallyMapped &&
                        status.matchedPantryName != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.link_rounded,
                              size: 13, color: AppTheme.primaryGreen),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Using pantry item: ${status.matchedPantryName}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryGreen,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      status.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: status.badgeColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 6),
              // Required Scaled Amount Badge + Swap/Edit Icon
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${formatAmount(status.requiredAmount)} ${status.requiredUnit}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Icon(
                    Icons.swap_horiz_rounded,
                    size: 16,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.5),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet allowing the user to match a recipe ingredient to an item in
/// their current pantry inventory (e.g. Chicken Breast -> Whole Chicken) OR
/// edit the ingredient's name, base amount, and unit directly.
class _IngredientEditAndMapSheet extends StatefulWidget {
  final int ingredientIndex;
  final Ingredient ingredient;
  final IngredientStockStatus status;

  const _IngredientEditAndMapSheet({
    required this.ingredientIndex,
    required this.ingredient,
    required this.status,
  });

  @override
  State<_IngredientEditAndMapSheet> createState() =>
      _IngredientEditAndMapSheetState();
}

class _IngredientEditAndMapSheetState
    extends State<_IngredientEditAndMapSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _searchController;
  late final List<String> _units;
  late String _selectedUnit;
  String? _selectedPantryId;
  String? _selectedPantryName;
  bool _clearMapping = false;
  bool _isSaving = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.ingredient.name);
    _amountController =
        TextEditingController(text: formatAmount(widget.ingredient.amount));
    _searchController = TextEditingController();
    _units = List<String>.from(AppConstants.standardUnits);
    if (!_units.contains(widget.ingredient.unit)) {
      _units.add(widget.ingredient.unit);
    }
    _selectedUnit = widget.ingredient.unit;
    _selectedPantryId = widget.ingredient.mappedPantryId;
    _selectedPantryName = widget.ingredient.mappedPantryName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text.trim());
    if (name.isEmpty || amount == null || amount <= 0) return;

    setState(() => _isSaving = true);
    final updated = widget.ingredient.copyWith(
      name: name,
      amount: amount,
      unit: _selectedUnit,
      mappedPantryId: _selectedPantryId,
      mappedPantryName: _selectedPantryName,
      clearMapping: _clearMapping || _selectedPantryId == null,
    );
    await context.read<AppProvider>().updateRecipeIngredient(
          index: widget.ingredientIndex,
          updatedIngredient: updated,
        );
    if (!mounted) return;
    Navigator.pop(context);
  }

  void _selectPantryItem(PantryItem item) {
    setState(() {
      _selectedPantryId = item.id;
      _selectedPantryName = item.name;
      _clearMapping = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pantryItems = context.watch<AppProvider>().pantryItems;
    final filteredPantry = pantryItems
        .where((p) =>
            _searchQuery.isEmpty ||
            p.name.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Edit or Match Ingredient',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Edit recipe ingredient details
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Ingredient Name in Recipe',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Base Amount',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedUnit,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: _units
                          .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedUnit = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Link to an existing pantry item
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Use Item From Your Pantry',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_selectedPantryId != null && !_clearMapping)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedPantryId = null;
                          _selectedPantryName = null;
                          _clearMapping = true;
                        });
                      },
                      child: const Text('Clear Link'),
                    ),
                ],
              ),
              TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search your pantry (e.g., Whole Chicken)...',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
              const SizedBox(height: 8),

              Flexible(
                child: filteredPantry.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          pantryItems.isEmpty
                              ? 'Your pantry is empty. Add items in Pantry first or add missing ingredients to your Grocery List.'
                              : 'No matching pantry items.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: mutedColor, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filteredPantry.length,
                        itemBuilder: (ctx, i) {
                          final item = filteredPantry[i];
                          final isSelected =
                              !_clearMapping && _selectedPantryId == item.id;
                          return ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            selected: isSelected,
                            selectedTileColor:
                                AppTheme.primaryGreen.withValues(alpha: 0.12),
                            leading: Icon(
                              isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: isSelected
                                  ? AppTheme.primaryGreen
                                  : mutedColor,
                            ),
                            title: Text(
                              item.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${formatAmount(item.quantity)} ${item.unit} • ${item.category}',
                              style:
                                  TextStyle(fontSize: 12, color: mutedColor),
                            ),
                            onTap: () => _selectPantryItem(item),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  _selectedPantryName != null && !_clearMapping
                      ? 'Save & Use "$_selectedPantryName"'
                      : 'Save Ingredient Changes',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
