// ignore_for_file: deprecated_member_use

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../models/receipt_item.dart';
import '../../providers/app_provider.dart';
import '../../widgets/duplicate_merge_dialog.dart';

class ReceiptScannerScreen extends StatefulWidget {
  const ReceiptScannerScreen({super.key});

  @override
  State<ReceiptScannerScreen> createState() => _ReceiptScannerScreenState();
}

class _ReceiptScannerScreenState extends State<ReceiptScannerScreen> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _imageBytes;
  List<ReceiptScannedItem> _scannedItems = [];
  bool _isProcessing = false;
  bool _isSaving = false;
  String? _scanError;

  Future<void> _pickImage(ImageSource source) async {
    final provider = context.read<AppProvider>();
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _isProcessing = true;
        _scannedItems = [];
        _scanError = null;
      });

      final items = await provider.scanReceiptImage(
        bytes,
        filename: file.name.isNotEmpty ? file.name : 'receipt.jpg',
      );
      if (!mounted) return;

      if (items.isEmpty) {
        setState(() {
          _scannedItems = [];
          _isProcessing = false;
          _scanError =
              'No grocery items were detected in this image. Try taking a clearer, well-lit photo of the receipt.';
        });
        return;
      }

      setState(() {
        _scannedItems = items;
        _isProcessing = false;
        _scanError = null;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isProcessing = false;
        _scannedItems = [];
        _scanError = message;
      });
    }
  }

  Future<void> _saveSelectedItems() async {
    final selectedCount = _scannedItems.where((i) => i.isSelected).length;
    if (selectedCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text('Select at least one item to add to your pantry.'),
        ),
      );
      return;
    }

    final provider = context.read<AppProvider>();

    // Check selected items for possible duplicates against existing pantry items.
    final promptItems = <DuplicatePromptItem>[];
    for (int i = 0; i < _scannedItems.length; i++) {
      final scanned = _scannedItems[i];
      if (!scanned.isSelected || scanned.name.trim().isEmpty) continue;
      final candidates = provider.findPossiblePantryDuplicates(scanned.name);
      if (candidates.isNotEmpty) {
        promptItems.add(DuplicatePromptItem(
          key: '$i',
          name: scanned.name.trim(),
          quantity: scanned.quantity > 0 ? scanned.quantity : 1.0,
          unit: scanned.unit,
          candidates: candidates,
        ));
      }
    }

    final mergeTargetsByIndex = <int, String>{};
    if (promptItems.isNotEmpty) {
      final choice = await DuplicateMergeDialog.show(
        context,
        items: promptItems,
      );
      if (!mounted || choice == null) return;
      choice.forEach((key, pantryId) {
        final idx = int.tryParse(key);
        if (idx != null) {
          mergeTargetsByIndex[idx] = pantryId;
        }
      });
    }

    setState(() => _isSaving = true);
    try {
      final summary = await provider.addReceiptItems(
        _scannedItems,
        mergeTargetsByIndex: mergeTargetsByIndex,
      );
      if (!mounted) return;

      final parts = <String>[];
      if (summary.addedCount > 0) {
        parts.add('${summary.addedCount} added');
      }
      if (summary.mergedCount > 0) {
        parts.add('${summary.mergedCount} merged with existing stock');
      }
      final msg = parts.isEmpty
          ? 'Pantry updated!'
          : 'Saved to pantry: ${parts.join(', ')}.';

      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.cardamom,
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.chili,
          content: Text(
            'Failed to save items: ${e.toString().replaceFirst('Exception: ', '')}',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  Future<void> _editScannedItem(int index) async {
    final item = _scannedItems[index];
    final nameController = TextEditingController(text: item.name);
    final qtyController = TextEditingController(
      text: item.quantity % 1 == 0
          ? item.quantity.toInt().toString()
          : item.quantity.toString(),
    );

    final units = List<String>.from(AppConstants.standardUnits);
    if (!units.contains(item.unit)) {
      units.add(item.unit);
    }
    String selectedUnit = item.unit;

    final categories =
        AppConstants.pantryCategories.where((c) => c != 'All').toList();
    String selectedCategory =
        categories.contains(item.category) ? item.category : 'Other';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Edit Scanned Item',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Item Name'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Quantity'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedUnit,
                          decoration: const InputDecoration(labelText: 'Unit'),
                          items: units
                              .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setSheetState(() => selectedUnit = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setSheetState(() => selectedCategory = val);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () {
                      final trimmedName = nameController.text.trim();
                      final parsedQty = double.tryParse(qtyController.text.trim());
                      if (trimmedName.isEmpty || parsedQty == null || parsedQty <= 0) {
                        return;
                      }
                      item.name = trimmedName;
                      item.quantity = parsedQty;
                      item.unit = selectedUnit;
                      item.category = selectedCategory;
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Update Item'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    nameController.dispose();
    qtyController.dispose();

    if (saved == true && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _scannedItems.where((i) => i.isSelected).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receipt OCR Scanner'),
      ),
      body: _imageBytes == null &&
              _scannedItems.isEmpty &&
              !_isProcessing &&
              _scanError == null
          ? _buildPickerPrompt()
          : _buildResultsView(),
      bottomNavigationBar: _scannedItems.isNotEmpty
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 1,
                  ),
                ),
              ),
              child: ElevatedButton.icon(
                onPressed: _isSaving || selectedCount == 0
                    ? null
                    : _saveSelectedItems,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_rounded),
                label: Text(
                  _isSaving
                      ? 'Saving to Pantry...'
                      : 'Add Selected ($selectedCount) to Pantry',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildPickerPrompt() {
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              size: 80,
              color: AppTheme.primaryGreen,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Snap or Upload Store Receipt',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'Cook-Ed uses Gemini Flash multimodal OCR to itemize your groceries. You can edit any item before saving, and duplicates are merged automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedColor, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 36),
          ElevatedButton.icon(
            onPressed: () => _pickImage(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_rounded),
            label: const Text('Take Receipt Photo'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _pickImage(ImageSource.gallery),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: AppTheme.primaryGreen),
            ),
            icon: const Icon(
              Icons.photo_library_rounded,
              color: AppTheme.primaryGreen,
            ),
            label: const Text(
              'Choose from Gallery',
              style: TextStyle(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView() {
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Column(
      children: [
        // Image preview banner if picked
        if (_imageBytes != null)
          Container(
            height: 130,
            width: double.infinity,
            color: Colors.black26,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(_imageBytes!, fit: BoxFit.cover),
                Container(color: Colors.black38),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _isProcessing || _isSaving
                            ? null
                            : () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_rounded, size: 18),
                        label: const Text('Retake'),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _isProcessing || _isSaving
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_rounded, size: 18),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // Scanning indicator
        if (_isProcessing)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(color: AppTheme.primaryGreen),
                  const SizedBox(height: 20),
                  const Text(
                    'Gemini Flash Parsing Receipt...',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Extracting grocery items, quantities, and units',
                    style: TextStyle(color: mutedColor, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),

        // Real error display (no fake fallback items)
        if (!_isProcessing && _scanError != null)
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.chili.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.chili.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppTheme.chili,
                            size: 40,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Receipt Scan Failed',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.chili,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _scanError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('Try Again with Camera'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Choose Another Photo'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Extracted list with edit-before-adding support
        if (!_isProcessing && _scanError == null && _scannedItems.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Extracted Groceries (${_scannedItems.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                TextButton(
                  onPressed: _isSaving
                      ? null
                      : () {
                          final allSelected =
                              _scannedItems.every((i) => i.isSelected);
                          setState(() {
                            for (var item in _scannedItems) {
                              item.isSelected = !allSelected;
                            }
                          });
                        },
                  child: Text(
                    _scannedItems.every((i) => i.isSelected)
                        ? 'Deselect All'
                        : 'Select All',
                    style: const TextStyle(color: AppTheme.primaryGreen),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _scannedItems.length,
              itemBuilder: (context, index) {
                final item = _scannedItems[index];
                final qtyText = item.quantity % 1 == 0
                    ? item.quantity.toInt().toString()
                    : item.quantity.toString();
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Checkbox(
                      activeColor: AppTheme.primaryGreen,
                      value: item.isSelected,
                      onChanged: _isSaving
                          ? null
                          : (val) {
                              setState(() => item.isSelected = val ?? true);
                            },
                    ),
                    title: Text(
                      item.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: Text(
                      '$qtyText ${item.unit} • ${item.category}${item.estimatedPrice != null ? " • \$${item.estimatedPrice!.toStringAsFixed(2)}" : ""}',
                      style: TextStyle(color: mutedColor, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: 'Edit before adding',
                      onPressed: _isSaving ? null : () => _editScannedItem(index),
                    ),
                    onTap: _isSaving
                        ? null
                        : () {
                            setState(() => item.isSelected = !item.isSelected);
                          },
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
