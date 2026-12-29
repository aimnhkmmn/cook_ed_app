// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../core/services/stock_calculator.dart';
import '../core/theme/app_theme.dart';
import '../models/pantry_item.dart';
import '../models/stock_status.dart';

/// Represents a single incoming grocery/pantry item that looks similar to one
/// or more items already in the user's pantry.
class DuplicatePromptItem {
  final String key;
  final String name;
  final double quantity;
  final String unit;
  final List<PantryItem> candidates;

  const DuplicatePromptItem({
    required this.key,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.candidates,
  });
}

/// Shows a dialog letting the user decide for each possible duplicate whether
/// to **Merge** into an existing pantry item (adding converted quantities) or
/// **Keep as a separate item**.
///
/// Returns:
/// - `null` if the user cancelled (nothing should be saved).
/// - A map of `DuplicatePromptItem.key -> existingPantryItem.id` for every item
///   the user chose to merge. Keys not present in the map are kept separate.
class DuplicateMergeDialog extends StatefulWidget {
  final List<DuplicatePromptItem> items;

  const DuplicateMergeDialog({
    super.key,
    required this.items,
  });

  static Future<Map<String, String>?> show(
    BuildContext context, {
    required List<DuplicatePromptItem> items,
  }) {
    return showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DuplicateMergeDialog(items: items),
    );
  }

  @override
  State<DuplicateMergeDialog> createState() => _DuplicateMergeDialogState();
}

class _DuplicateMergeDialogState extends State<DuplicateMergeDialog> {
  // key -> chosen pantryItem.id, or null to keep separate.
  final Map<String, String?> _selection = {};

  @override
  void initState() {
    super.initState();
    for (final item in widget.items) {
      String? initialTarget;
      for (final candidate in item.candidates) {
        final compatible =
            StockCalculator.convert(item.quantity, item.unit, candidate.unit) !=
                null;
        if (compatible &&
            StockCalculator.isStrongDuplicateMatch(item.name, candidate.name)) {
          initialTarget = candidate.id;
          break;
        }
      }
      _selection[item.key] = initialTarget;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.accentAmber.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.merge_type_rounded,
              color: AppTheme.paprikaDark,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Possible Duplicate Item',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Some items look similar to what is already in your pantry. Choose whether to merge them or keep them separate:',
                style: TextStyle(fontSize: 13, color: mutedColor, height: 1.35),
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < widget.items.length; i++) ...[
                if (i > 0) const Divider(height: 22),
                _buildItemSection(widget.items[i], mutedColor),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            final result = <String, String>{};
            _selection.forEach((key, pantryId) {
              if (pantryId != null && pantryId.isNotEmpty) {
                result[key] = pantryId;
              }
            });
            Navigator.pop(context, result);
          },
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Confirm & Save'),
        ),
      ],
    );
  }

  Widget _buildItemSection(DuplicatePromptItem item, Color mutedColor) {
    final selectedId = _selection[item.key];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${item.name} (+${formatAmount(item.quantity)} ${item.unit})',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 6),
        ...item.candidates.map((candidate) {
          final converted =
              StockCalculator.convert(item.quantity, item.unit, candidate.unit);
          final compatible = converted != null;
          final newTotal = compatible
              ? double.parse((candidate.quantity + converted).toStringAsFixed(2))
              : null;

          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: compatible
                ? () => setState(() => _selection[item.key] = candidate.id)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Radio<String?>(
                    value: candidate.id,
                    groupValue: selectedId,
                    onChanged: compatible
                        ? (val) => setState(() => _selection[item.key] = val)
                        : null,
                    activeColor: AppTheme.primaryGreen,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Merge into "${candidate.name}"',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: compatible
                                ? Theme.of(context).colorScheme.onSurface
                                : mutedColor,
                          ),
                        ),
                        Text(
                          compatible
                              ? '${formatAmount(candidate.quantity)} ${candidate.unit} → ${formatAmount(newTotal!)} ${candidate.unit}'
                              : 'Incompatible units (${item.unit} vs ${candidate.unit}) — keep separate',
                          style: TextStyle(
                            fontSize: 11,
                            color: compatible ? AppTheme.cardamom : mutedColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _selection[item.key] = null),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Radio<String?>(
                  value: null,
                  groupValue: selectedId,
                  onChanged: (_) => setState(() => _selection[item.key] = null),
                  activeColor: AppTheme.primaryGreen,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                Expanded(
                  child: Text(
                    'Keep as separate item "${item.name}"',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
