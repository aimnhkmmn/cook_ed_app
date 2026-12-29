// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/app_constants.dart';
import '../../models/pantry_item.dart';
import '../../widgets/category_chip.dart';
import '../../widgets/duplicate_merge_dialog.dart';
import 'receipt_scanner_screen.dart';

class PantryScreen extends StatelessWidget {
  const PantryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final items = provider.filteredPantryItems;
    final expiredCount = provider.expiredPantryItems.length;
    final expiringSoonCount = provider.expiringSoonPantryItems.length;
    final totalAlerts = provider.expiryAlertCount;
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.kitchen_rounded, color: AppTheme.primaryGreen),
            const SizedBox(width: 8),
            Text(
              provider.currentHousehold != null
                  ? provider.currentHousehold!.name
                  : 'Kitchen Pantry',
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_rounded),
            tooltip: 'Scan Receipt',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReceiptScannerScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => provider.refreshPantry(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search pantry items...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: provider.searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => provider.setSearchQuery(''),
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onChanged: (val) => provider.setSearchQuery(val),
            ),
          ),

          // Categories Filter
          CategoryChipList(
            categories: AppConstants.pantryCategories,
            selectedCategory: provider.selectedCategory,
            onSelected: (cat) => provider.setSelectedCategory(cat),
          ),
          const SizedBox(height: 8),

          // Expiry Alert Banner (when items are expired or expiring within 3 days)
          if (totalAlerts > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => provider.toggleOnlyExpiringFilter(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: (expiredCount > 0 ? AppTheme.chili : AppTheme.turmeric)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (expiredCount > 0 ? AppTheme.chili : AppTheme.turmeric)
                          .withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        expiredCount > 0
                            ? Icons.error_outline_rounded
                            : Icons.schedule_rounded,
                        color: expiredCount > 0 ? AppTheme.chili : AppTheme.turmeric,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          expiredCount > 0 && expiringSoonCount > 0
                              ? '$expiredCount expired, $expiringSoonCount expiring soon'
                              : expiredCount > 0
                                  ? '$expiredCount pantry item${expiredCount == 1 ? '' : 's'} expired'
                                  : '$expiringSoonCount item${expiringSoonCount == 1 ? '' : 's'} expiring within 3 days',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: expiredCount > 0
                                ? AppTheme.chili
                                : AppTheme.paprikaDark,
                          ),
                        ),
                      ),
                      Text(
                        provider.onlyExpiringFilter ? 'Show All' : 'Filter',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: expiredCount > 0
                              ? AppTheme.chili
                              : AppTheme.primaryGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Inventory Summary Banner
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: _buildSummaryCard(
                    context,
                    title: 'Total Items',
                    value: '${provider.pantryItems.length}',
                    icon: Icons.inventory_2_outlined,
                    color: AppTheme.primaryGreen,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildSummaryCard(
                    context,
                    title: 'Low Stock',
                    value: '${provider.pantryItems.where((i) => i.quantity <= 2).length}',
                    icon: Icons.warning_amber_rounded,
                    color: AppTheme.accentAmber,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: totalAlerts > 0
                        ? () => provider.toggleOnlyExpiringFilter()
                        : null,
                    child: _buildSummaryCard(
                      context,
                      title: 'Expiring',
                      value: '$totalAlerts',
                      icon: Icons.event_busy_rounded,
                      color: totalAlerts > 0 ? AppTheme.chili : AppTheme.cardamom,
                      highlighted: provider.onlyExpiringFilter,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Pantry Items List
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.kitchen_outlined, size: 64, color: mutedColor),
                        const SizedBox(height: 16),
                        Text(
                          provider.pantryItems.isEmpty
                              ? 'Your virtual pantry is empty!'
                              : 'No items match your filter.',
                          style: TextStyle(color: mutedColor, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          provider.onlyExpiringFilter
                              ? 'Tap the Expiring filter again to view all items.'
                              : 'Scan a receipt or tap "Add Grocery" to add items.',
                          style: TextStyle(
                            color: mutedColor.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      top: 8,
                      bottom: 88,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _PantryItemCard(
                        item: item,
                        onEdit: () => _showItemFormSheet(context, existingItem: item),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showItemFormSheet(context),
        backgroundColor: AppTheme.primaryGreen,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text(
          'Add Grocery',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool highlighted = false,
  }) {
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? color.withValues(alpha: 0.14)
            : Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: highlighted ? 0.9 : 0.3),
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: mutedColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showItemFormSheet(BuildContext context, {PantryItem? existingItem}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _PantryItemFormSheet(existingItem: existingItem),
    );
  }
}

class _PantryItemCard extends StatelessWidget {
  final PantryItem item;
  final VoidCallback onEdit;

  const _PantryItemCard({
    required this.item,
    required this.onEdit,
  });

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Meat & Seafood':
        return Icons.set_meal_rounded;
      case 'Produce':
        return Icons.eco_rounded;
      case 'Dairy & Eggs':
        return Icons.egg_outlined;
      case 'Spices & Seasonings':
        return Icons.grain_rounded;
      case 'Pantry & Dry Goods':
        return Icons.breakfast_dining_rounded;
      default:
        return Icons.shopping_basket_outlined;
    }
  }

  Widget? _buildExpiryBadge(BuildContext context) {
    final days = item.daysUntilExpiry;
    if (days == null || item.expiryDate == null) return null;

    final Color badgeColor;
    final String label;
    if (days < 0) {
      badgeColor = AppTheme.chili;
      final ago = days.abs();
      label = 'Expired ${ago}d ago';
    } else if (days == 0) {
      badgeColor = AppTheme.chili;
      label = 'Expires today';
    } else if (days <= 3) {
      badgeColor = AppTheme.turmeric;
      label = 'Expires in ${days}d';
    } else {
      badgeColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
      label = 'Exp ${DateFormat('MMM d, y').format(item.expiryDate!)}';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            days <= 3 ? Icons.schedule_rounded : Icons.event_outlined,
            size: 13,
            color: badgeColor,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: days <= 3 ? FontWeight.bold : FontWeight.w500,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AppProvider>();
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);
    final expiryBadge = _buildExpiryBadge(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Category Icon Badge
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getCategoryIcon(item.category),
                  color: AppTheme.primaryGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),

              // Item Name, Category & Expiry Alert Badge
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.category,
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    ?expiryBadge,
                  ],
                ),
              ),

              // Quick Quantity Stepper
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 22),
                    color: mutedColor,
                    onPressed: item.quantity > 0
                        ? () {
                            final step =
                                (item.unit == 'g' || item.unit == 'ml') ? 50.0 : 1.0;
                            final newQty =
                                (item.quantity - step).clamp(0.0, double.infinity);
                            provider.updateItemQuantity(item.id, newQty);
                          }
                        : null,
                  ),
                  Text(
                    '${item.quantity % 1 == 0 ? item.quantity.toInt() : item.quantity} ${item.unit}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 22),
                    color: AppTheme.primaryGreen,
                    onPressed: () {
                      final step =
                          (item.unit == 'g' || item.unit == 'ml') ? 50.0 : 1.0;
                      provider.updateItemQuantity(item.id, item.quantity + step);
                    },
                  ),
                ],
              ),

              // Edit & Delete Menu
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, color: mutedColor, size: 20),
                onSelected: (val) {
                  if (val == 'edit') {
                    onEdit();
                  } else if (val == 'delete') {
                    provider.deletePantryItem(item.id);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Edit'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, color: Colors.red, size: 18),
                        SizedBox(width: 8),
                        Text('Delete', style: TextStyle(color: Colors.red)),
                      ],
                    ),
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

class _PantryItemFormSheet extends StatefulWidget {
  final PantryItem? existingItem;

  const _PantryItemFormSheet({this.existingItem});

  @override
  State<_PantryItemFormSheet> createState() => _PantryItemFormSheetState();
}

class _PantryItemFormSheetState extends State<_PantryItemFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _quantityController;
  late final List<String> _units;
  late final List<String> _categories;
  late String _selectedUnit;
  late String _selectedCategory;
  DateTime? _expiryDate;
  bool _isSaving = false;
  String? _error;

  bool get _isEditing => widget.existingItem != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingItem;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _quantityController = TextEditingController(
      text: existing == null
          ? '1'
          : (existing.quantity % 1 == 0
              ? existing.quantity.toInt().toString()
              : existing.quantity.toString()),
    );

    _units = List<String>.from(AppConstants.standardUnits);
    if (existing != null && !_units.contains(existing.unit)) {
      _units.add(existing.unit);
    }
    _selectedUnit = existing?.unit ?? 'pcs';

    _categories = AppConstants.pantryCategories.where((c) => c != 'All').toList();
    _selectedCategory = (existing != null && _categories.contains(existing.category))
        ? existing.category
        : 'Produce';

    _expiryDate = existing?.expiryDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate ?? now.add(const Duration(days: 7)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (picked != null) {
      setState(() => _expiryDate = picked);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final qty = double.tryParse(_quantityController.text.trim());
    if (name.isEmpty) {
      setState(() => _error = 'Please enter an item name.');
      return;
    }
    if (qty == null || qty < 0) {
      setState(() => _error = 'Please enter a valid quantity.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    final provider = context.read<AppProvider>();
    try {
      String successMsg;
      if (_isEditing) {
        await provider.updatePantryItem(
          existing: widget.existingItem!,
          name: name,
          quantity: qty,
          unit: _selectedUnit,
          category: _selectedCategory,
          expiryDate: _expiryDate,
          clearExpiryDate: _expiryDate == null,
        );
        successMsg = 'Updated "$name".';
      } else {
        String? mergeIntoPantryId;
        final candidates = provider.findPossiblePantryDuplicates(name);
        if (candidates.isNotEmpty) {
          final choice = await DuplicateMergeDialog.show(
            context,
            items: [
              DuplicatePromptItem(
                key: 'single',
                name: name,
                quantity: qty,
                unit: _selectedUnit,
                candidates: candidates,
              ),
            ],
          );
          if (!mounted) return;
          if (choice == null) {
            setState(() => _isSaving = false);
            return;
          }
          mergeIntoPantryId = choice['single'];
        }

        final summary = await provider.addPantryItem(
          name: name,
          quantity: qty,
          unit: _selectedUnit,
          category: _selectedCategory,
          expiryDate: _expiryDate,
          mergeIntoPantryId: mergeIntoPantryId,
        );
        successMsg = summary.mergedCount > 0
            ? 'Merged "$name" into existing pantry stock.'
            : 'Added "$name" to your pantry.';
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            successMsg,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _isEditing ? 'Edit Grocery Item' : 'Add Grocery Item',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: _isSaving ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            autofocus: !_isEditing,
            decoration: const InputDecoration(
              labelText: 'Item Name',
              hintText: 'e.g., Chicken Breast, Olive Oil',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _quantityController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Quantity',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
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
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _selectedCategory,
            decoration: const InputDecoration(labelText: 'Category'),
            items: _categories
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedCategory = val);
            },
          ),
          const SizedBox(height: 12),
          // Expiry Date Picker
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _isSaving ? null : _pickExpiryDate,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Expiry Date (Optional)',
                prefixIcon: const Icon(Icons.event_outlined),
                suffixIcon: _expiryDate != null
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        tooltip: 'Clear expiry date',
                        onPressed: () => setState(() => _expiryDate = null),
                      )
                    : null,
              ),
              child: Text(
                _expiryDate != null
                    ? DateFormat('MMM d, y').format(_expiryDate!)
                    : 'Tap to set expiry date',
                style: TextStyle(
                  color: _expiryDate != null
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.chili, fontSize: 12),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_isEditing ? 'Save Changes' : 'Add to Pantry'),
          ),
        ],
      ),
    );
  }
}
