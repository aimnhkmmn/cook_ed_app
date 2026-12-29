// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/recipe.dart';
import '../../models/stock_status.dart';
import '../../widgets/stock_badge.dart';

class MealConfirmationDialog extends StatefulWidget {
  final Recipe recipe;
  final int targetServings;
  final List<IngredientStockStatus> stockStatusList;

  const MealConfirmationDialog({
    super.key,
    required this.recipe,
    required this.targetServings,
    required this.stockStatusList,
  });

  @override
  State<MealConfirmationDialog> createState() => _MealConfirmationDialogState();
}

class _MealConfirmationDialogState extends State<MealConfirmationDialog> {
  bool _isBusy = false;

  List<IngredientStockStatus> get _unavailableItems => widget.stockStatusList
      .where((s) => s.badgeType != StockBadgeType.adequate)
      .toList();

  bool get _canCook =>
      widget.stockStatusList.isNotEmpty && _unavailableItems.isEmpty;

  String _plural(int count, String noun) =>
      '$count $noun${count == 1 ? '' : 's'}';

  String _buildWarningText({
    required int insufficientCount,
    required int missingCount,
    required int mismatchCount,
  }) {
    final parts = <String>[];
    if (insufficientCount > 0) {
      parts.add('${_plural(insufficientCount, 'item')} low in stock (will drop to 0)');
    }
    if (missingCount > 0) {
      parts.add('${_plural(missingCount, 'item')} missing (will be skipped)');
    }
    if (mismatchCount > 0) {
      parts.add(
        '${_plural(mismatchCount, 'item')} with incompatible units (will be skipped)',
      );
    }
    return parts.join('; ');
  }

  Future<void> _executeDeduction() async {
    if (!_canCook) return;
    setState(() => _isBusy = true);
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    try {
      final result = await provider.confirmMealAndDeductStock(
        recipe: widget.recipe,
        servings: widget.targetServings,
      );

      if (!mounted) return;
      setState(() => _isBusy = false);

      if (result['success'] == true) {
        nav.pop(result);
      } else {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.chili,
            content: Text(
              result['message']?.toString() ?? 'Failed to deduct pantry stock',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Error: $e'),
        ),
      );
    }
  }

  Future<void> _addMissingToGroceryList() async {
    setState(() => _isBusy = true);
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    try {
      final summary = await provider.addMissingIngredientsToGroceryList(
        recipe: widget.recipe,
        stockStatusList: widget.stockStatusList,
      );
      if (!mounted) return;
      setState(() => _isBusy = false);
      nav.pop(false);
      final parts = <String>[];
      if (summary.addedCount > 0) parts.add('${summary.addedCount} added');
      if (summary.mergedCount > 0) parts.add('${summary.mergedCount} merged');
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            parts.isEmpty
                ? 'No missing items to add.'
                : 'Grocery List updated: ${parts.join(', ')}.',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Could not update grocery list: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);
    final unavailable = _unavailableItems;
    final blocked = !_canCook;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (blocked ? AppTheme.chili : AppTheme.primaryGreen)
                  .withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              blocked
                  ? Icons.block_rounded
                  : Icons.check_circle_outline_rounded,
              color: blocked ? AppTheme.chili : AppTheme.primaryGreen,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              blocked ? 'Insufficient Pantry Stock' : 'Confirm Cooking Meal',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cooking for: ${widget.targetServings} Pax',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            if (blocked) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.chili.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppTheme.chili.withValues(alpha: 0.4)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded,
                        color: AppTheme.chili, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cannot deduct stock yet because some ingredients are missing, low, or have mismatched units. Tap an ingredient on the recipe screen to link another pantry item, or add the missing items to your Grocery List.',
                        style: TextStyle(fontSize: 12, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              ...unavailable.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.badgeSymbol,
                        style: TextStyle(
                          color: s.badgeColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.ingredientName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              s.description,
                              style:
                                  TextStyle(fontSize: 12, color: mutedColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Text(
                'Cook-Ed will deduct the following ingredient amounts from your pantry:',
                style: TextStyle(color: mutedColor, fontSize: 13, height: 1.3),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).dividerColor.withValues(alpha: 0.6),
                  ),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < widget.stockStatusList.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          color: Theme.of(context)
                              .dividerColor
                              .withValues(alpha: 0.4),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.stockStatusList[i].ingredientName,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (widget.stockStatusList[i]
                                          .isManuallyMapped &&
                                      widget.stockStatusList[i]
                                              .matchedPantryName !=
                                          null)
                                    Text(
                                      'Using: ${widget.stockStatusList[i].matchedPantryName}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.cardamom,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              '-${formatAmount(widget.stockStatusList[i].requiredAmount)} ${widget.stockStatusList[i].requiredUnit}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.accentOrange,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isBusy ? null : () => Navigator.pop(context, false),
          child: Text(blocked ? 'Close' : 'Cancel'),
        ),
        if (blocked && unavailable.isNotEmpty)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentAmber,
              foregroundColor: Colors.black87,
            ),
            onPressed: _isBusy ? null : _addMissingToGroceryList,
            icon: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_shopping_cart_rounded, size: 18),
            label: const Text('Add Missing to Grocery List'),
          )
        else if (!blocked)
          ElevatedButton(
            onPressed: _isBusy ? null : _executeDeduction,
            child: _isBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Confirm & Deduct Stock'),
          ),
      ],
    );
  }
}
