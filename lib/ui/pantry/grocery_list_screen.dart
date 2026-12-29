// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../models/grocery_item.dart';
import '../../models/stock_status.dart';
import '../../providers/app_provider.dart';

class GroceryListScreen extends StatefulWidget {
  const GroceryListScreen({super.key});

  @override
  State<GroceryListScreen> createState() => _GroceryListScreenState();
}

class _GroceryListScreenState extends State<GroceryListScreen> {
  bool _isMoving = false;

  Future<void> _moveCheckedToPantry() async {
    final provider = context.read<AppProvider>();
    final checkedCount = provider.checkedGroceryCount;
    if (checkedCount == 0) return;

    setState(() => _isMoving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final summary = await provider.moveCheckedGroceryItemsToPantry();
      if (!mounted) return;
      setState(() => _isMoving = false);
      final parts = <String>[];
      if (summary.addedCount > 0) parts.add('${summary.addedCount} added');
      if (summary.mergedCount > 0) parts.add('${summary.mergedCount} merged');
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            'Moved to pantry: ${parts.join(', ')}.',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isMoving = false);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Failed to move items: $e'),
        ),
      );
    }
  }

  void _showItemSheet({GroceryItem? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _GroceryItemFormSheet(existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final items = provider.groceryItems;
    final uncheckedCount = provider.uncheckedGroceryCount;
    final checkedCount = provider.checkedGroceryCount;
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_rounded, color: AppTheme.primaryGreen),
            SizedBox(width: 8),
            Text('Grocery List'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => provider.refreshGroceryList(),
          ),
        ],
      ),
      body: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shopping_cart_outlined,
                        size: 64, color: mutedColor),
                    const SizedBox(height: 16),
                    Text(
                      'Your grocery list is empty!',
                      style: TextStyle(color: mutedColor, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Missing ingredients from recipes can be added here in one tap, or add items manually below.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: mutedColor.withValues(alpha: 0.8),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                // Summary Strip
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardTheme.color,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.primaryGreen.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.checklist_rounded,
                                  color: AppTheme.primaryGreen, size: 22),
                              const SizedBox(width: 10),
                              Text(
                                '$uncheckedCount to buy',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              const Spacer(),
                              if (checkedCount > 0)
                                Text(
                                  '$checkedCount checked',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: AppTheme.cardamom,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Grocery Items
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      top: 4,
                      bottom: 100,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Checkbox(
                            activeColor: AppTheme.cardamom,
                            value: item.isChecked,
                            onChanged: (_) =>
                                provider.toggleGroceryItemChecked(item),
                          ),
                          title: Text(
                            item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              decoration: item.isChecked
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: item.isChecked
                                  ? mutedColor
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          subtitle: Text(
                            [
                              '${formatAmount(item.quantity)} ${item.unit}',
                              item.category,
                              if (item.sourceRecipeTitle != null &&
                                  item.sourceRecipeTitle!.isNotEmpty)
                                'For: ${item.sourceRecipeTitle}',
                            ].join(' • '),
                            style: TextStyle(color: mutedColor, fontSize: 12),
                          ),
                          trailing: PopupMenuButton<String>(
                            icon: Icon(Icons.more_vert_rounded,
                                color: mutedColor, size: 20),
                            onSelected: (val) {
                              if (val == 'edit') {
                                _showItemSheet(existing: item);
                              } else if (val == 'delete') {
                                provider.deleteGroceryItem(item.id);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18),
                                    SizedBox(width: 8),
                                    Text('Edit'),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete_outline_rounded,
                                        color: Colors.red, size: 18),
                                    SizedBox(width: 8),
                                    Text('Delete',
                                        style: TextStyle(color: Colors.red)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          onTap: () => provider.toggleGroceryItemChecked(item),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: checkedCount > 0
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                border: Border(
                  top: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.cardamom,
                  foregroundColor: Colors.white,
                ),
                onPressed: _isMoving ? null : _moveCheckedToPantry,
                icon: _isMoving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.kitchen_rounded),
                label: Text(
                  _isMoving
                      ? 'Moving to Pantry...'
                      : 'Move $checkedCount Checked to Pantry',
                ),
              ),
            )
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showItemSheet(),
        backgroundColor: AppTheme.primaryGreen,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text(
          'Add Item',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _GroceryItemFormSheet extends StatefulWidget {
  final GroceryItem? existing;

  const _GroceryItemFormSheet({this.existing});

  @override
  State<_GroceryItemFormSheet> createState() => _GroceryItemFormSheetState();
}

class _GroceryItemFormSheetState extends State<_GroceryItemFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _qtyController;
  late final List<String> _units;
  late final List<String> _categories;
  late String _selectedUnit;
  late String _selectedCategory;
  bool _isSaving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _qtyController = TextEditingController(
      text: e == null ? '1' : formatAmount(e.quantity),
    );
    _units = List<String>.from(AppConstants.standardUnits);
    if (e != null && !_units.contains(e.unit)) _units.add(e.unit);
    _selectedUnit = e?.unit ?? 'pcs';

    _categories = AppConstants.pantryCategories.where((c) => c != 'All').toList();
    _selectedCategory =
        (e != null && _categories.contains(e.category)) ? e.category : 'Produce';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final qty = double.tryParse(_qtyController.text.trim());
    if (name.isEmpty) {
      setState(() => _error = 'Please enter an item name.');
      return;
    }
    if (qty == null || qty <= 0) {
      setState(() => _error = 'Please enter a quantity greater than 0.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    final provider = context.read<AppProvider>();
    try {
      if (_isEditing) {
        await provider.updateGroceryItem(
          existing: widget.existing!,
          name: name,
          quantity: qty,
          unit: _selectedUnit,
          category: _selectedCategory,
        );
      } else {
        await provider.addGroceryItem(
          name: name,
          quantity: qty,
          unit: _selectedUnit,
          category: _selectedCategory,
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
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
                _isEditing ? 'Edit Grocery Item' : 'Add to Grocery List',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: _isSaving ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            autofocus: !_isEditing,
            decoration: const InputDecoration(
              labelText: 'Item Name',
              hintText: 'e.g., Milk, Chicken Breast',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _qtyController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Quantity'),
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
          if (_error != null) ...[
            const SizedBox(height: 10),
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
                : Text(_isEditing ? 'Save Changes' : 'Add to Grocery List'),
          ),
        ],
      ),
    );
  }
}
