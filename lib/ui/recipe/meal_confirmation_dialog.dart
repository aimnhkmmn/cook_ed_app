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
  bool _isDeducting = false;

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
    setState(() => _isDeducting = true);
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    try {
      final result = await provider.confirmMealAndDeductStock(
        recipe: widget.recipe,
        servings: widget.targetServings,
      );

      if (!mounted) return;
      setState(() => _isDeducting = false);

      if (result['success'] == true) {
        nav.pop(result);
      } else {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: Colors.red[700],
            content: Text(
              result['message']?.toString() ?? 'Failed to deduct pantry stock',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDeducting = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red[700],
          content: Text('Error: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final missingCount = widget.stockStatusList
        .where((s) => s.badgeType == StockBadgeType.missing)
        .length;
    final insufficientCount = widget.stockStatusList
        .where((s) => s.badgeType == StockBadgeType.insufficient)
        .length;
    final mismatchCount = widget.stockStatusList
        .where((s) => s.badgeType == StockBadgeType.unitMismatch)
        .length;
    final hasIssues = missingCount > 0 || insufficientCount > 0 || mismatchCount > 0;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_outline_rounded,
              color: AppTheme.primaryGreen,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Confirm Cooking Meal',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
            const SizedBox(height: 4),
            Text(
              'Cook-Ed will deduct the available ingredient amounts from your pantry:',
              style: TextStyle(color: Colors.grey[400], fontSize: 13, height: 1.3),
            ),
            const SizedBox(height: 12),

            // Shortage / Missing / Unit Mismatch Warning
            if (hasIssues)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (missingCount > 0 ? Colors.red : AppTheme.accentAmber)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (missingCount > 0 ? Colors.red : AppTheme.accentAmber)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: missingCount > 0 ? Colors.red[300] : AppTheme.accentAmber,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _buildWarningText(
                          insufficientCount: insufficientCount,
                          missingCount: missingCount,
                          mismatchCount: mismatchCount,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: missingCount > 0 ? Colors.red[200] : AppTheme.accentAmber,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Item Deductions List
            if (widget.stockStatusList.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < widget.stockStatusList.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: Colors.grey.withValues(alpha: 0.15)),
                      _DeductionRow(status: widget.stockStatusList[i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isDeducting ? null : () => Navigator.pop(context, null),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: _isDeducting ? null : _executeDeduction,
          child: _isDeducting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(hasIssues ? 'Cook & Deduct Available' : 'Confirm & Deduct Stock'),
        ),
      ],
    );
  }
}

class _DeductionRow extends StatelessWidget {
  final IngredientStockStatus status;

  const _DeductionRow({required this.status});

  @override
  Widget build(BuildContext context) {
    final String subtitle;
    final String trailingText;
    final Color trailingColor;

    switch (status.badgeType) {
      case StockBadgeType.adequate:
        final remaining = (status.pantryAmount - status.requiredAmount).clamp(0.0, double.infinity);
        subtitle = '${formatAmount(remaining)} ${status.requiredUnit} left after cooking';
        trailingText = '-${formatAmount(status.requiredAmount)} ${status.requiredUnit}';
        trailingColor = AppTheme.accentOrange;
        break;
      case StockBadgeType.insufficient:
        subtitle =
            'Only ${formatAmount(status.pantryAmount)} ${status.pantryUnit} in stock — drops to 0';
        trailingText = '-${formatAmount(status.pantryAmount)} ${status.pantryUnit}';
        trailingColor = AppTheme.accentAmber;
        break;
      case StockBadgeType.missing:
        subtitle = 'Not in pantry — will be skipped';
        trailingText = 'Skipped';
        trailingColor = const Color(0xFFEF4444);
        break;
      case StockBadgeType.unitMismatch:
        subtitle =
            'Pantry has ${formatAmount(status.pantryAmount)} ${status.pantryUnit}; recipe uses ${status.requiredUnit}';
        trailingText = 'Skipped';
        trailingColor = const Color(0xFF94A3B8);
        break;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          StockBadge(status: status, compact: true),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.ingredientName,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailingText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: trailingColor,
            ),
          ),
        ],
      ),
    );
  }
}