// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/unit_converter.dart';
import '../../models/recipe.dart';
import '../../models/stock_status.dart';
import '../../providers/app_provider.dart';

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
  String? _errorText;

  Future<void> _executeDeduction() async {
    setState(() {
      _isDeducting = true;
      _errorText = null;
    });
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
        nav.pop(true);
      } else {
        final msg =
            result['message']?.toString() ?? 'Failed to deduct pantry stock';
        setState(() => _errorText = msg);
        messenger.showSnackBar(
          SnackBar(backgroundColor: Colors.red[700], content: Text(msg)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = 'Error: $e';
      setState(() {
        _isDeducting = false;
        _errorText = msg;
      });
      messenger.showSnackBar(
        SnackBar(backgroundColor: Colors.red[700], content: Text(msg)),
      );
    }
  }

  String _formatAmount(double value) => UnitConverter.formatQuantity(value);

  Widget _buildStatusBanner({
    required Color color,
    required IconData icon,
    required String title,
    required List<String> lines,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                for (final line in lines) ...[
                  const SizedBox(height: 4),
                  Text(
                    line,
                    style: TextStyle(
                      fontSize: 12,
                      color: color.withValues(alpha: 0.95),
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIngredientRow(IngredientStockStatus status) {
    final bool isMissing = status.badgeType == StockBadgeType.missing;
    final bool isShort =
        status.badgeType == StockBadgeType.insufficient && !status.isUnitMismatch;
    final bool isMismatch = status.isUnitMismatch;

    final Color badgeColor = status.badgeColor;
    final String subtitle;
    final String trailingText;
    final Color trailingColor;

    if (isMissing) {
      subtitle =
          'Not in pantry (needs ${_formatAmount(status.requiredAmount)} ${status.requiredUnit}) — will be skipped';
      trailingText = 'Skipped';
      trailingColor = const Color(0xFFEF4444);
    } else if (isMismatch) {
      subtitle =
          'In stock: ${_formatAmount(status.pantryAmount)} ${status.pantryUnit} (unit mismatch with ${status.requiredUnit})';
      trailingText = 'Skipped';
      trailingColor = AppTheme.accentAmber;
    } else if (isShort) {
      subtitle =
          'Only ${_formatAmount(status.pantryAmount)} ${status.pantryUnit} in stock (short by ${_formatAmount(-status.difference)} ${status.requiredUnit}) — will hit 0';
      trailingText =
          '-${_formatAmount(status.requiredAmount)} ${status.requiredUnit}';
      trailingColor = AppTheme.accentAmber;
    } else {
      subtitle =
          'In stock: ${_formatAmount(status.pantryAmount)} ${status.pantryUnit}';
      trailingText =
          '-${_formatAmount(status.requiredAmount)} ${status.requiredUnit}';
      trailingColor = AppTheme.accentOrange;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: badgeColor, width: 1.2),
            ),
            alignment: Alignment.center,
            child: Text(
              status.badgeSymbol,
              style: TextStyle(
                color: badgeColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.ingredientName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: (isMissing || isShort || isMismatch)
                        ? badgeColor
                        : Colors.grey[400],
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailingText,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: trailingColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = context.watch<AppProvider>().isSignedIn;
    final missingItems = widget.stockStatusList
        .where((s) => s.badgeType == StockBadgeType.missing)
        .toList();
    final shortItems = widget.stockStatusList
        .where(
          (s) =>
              s.badgeType == StockBadgeType.insufficient && !s.isUnitMismatch,
        )
        .toList();
    final mismatchItems =
        widget.stockStatusList.where((s) => s.isUnitMismatch).toList();

    final hasIssues =
        missingItems.isNotEmpty ||
        shortItems.isNotEmpty ||
        mismatchItems.isNotEmpty;

    final List<String> warningLines = [];
    if (missingItems.isNotEmpty) {
      warningLines.add(
        'Missing (${missingItems.length}, will be skipped): ${missingItems.map((s) => s.ingredientName).join(', ')}',
      );
    }
    if (shortItems.isNotEmpty) {
      warningLines.add(
        'Low in stock (${shortItems.length}, will deplete to 0): ${shortItems.map((s) => s.ingredientName).join(', ')}',
      );
    }
    if (mismatchItems.isNotEmpty) {
      warningLines.add(
        'Unit mismatch (${mismatchItems.length}, cannot auto-deduct): ${mismatchItems.map((s) => s.ingredientName).join(', ')}',
      );
    }

    final Color warningColor = missingItems.isNotEmpty
        ? const Color(0xFFEF4444)
        : AppTheme.accentAmber;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (hasIssues ? warningColor : AppTheme.primaryGreen)
                  .withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasIssues
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline_rounded,
              color: hasIssues ? warningColor : AppTheme.primaryGreen,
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
              'Cook-Ed will deduct the used ingredient amounts from your virtual pantry:',
              style: TextStyle(
                color: Colors.grey[400],
                fontSize: 13,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 12),

            if (!isSignedIn)
              _buildStatusBanner(
                color: const Color(0xFFEF4444),
                icon: Icons.lock_outline_rounded,
                title: 'Sign-in required',
                lines: const [
                  'Signed-out requests cannot modify pantry stock. Please sign in and try again.',
                ],
              ),

            if (_errorText != null)
              _buildStatusBanner(
                color: const Color(0xFFEF4444),
                icon: Icons.error_outline_rounded,
                title: 'Could not confirm meal',
                lines: [_errorText!],
              ),

            if (hasIssues)
              _buildStatusBanner(
                color: warningColor,
                icon: Icons.warning_amber_rounded,
                title: missingItems.isNotEmpty && shortItems.isNotEmpty
                    ? 'Some ingredients are missing or low in stock'
                    : missingItems.isNotEmpty
                        ? 'Some ingredients are missing from your pantry'
                        : shortItems.isNotEmpty
                            ? 'Some ingredients are low in stock'
                            : 'Some ingredients have mismatched units',
                lines: warningLines,
              ),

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
                      if (i > 0) Divider(height: 1, color: Colors.grey.withValues(alpha: 0.15)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                widget.stockStatusList[i].ingredientName,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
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
                      _buildIngredientRow(widget.stockStatusList[i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isDeducting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: (_isDeducting || !isSignedIn) ? null : _executeDeduction,
          child: _isDeducting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  hasIssues
                      ? 'Confirm & Deduct Available'
                      : 'Confirm & Deduct Stock',
                ),
        ),
      ],
    );
  }
}