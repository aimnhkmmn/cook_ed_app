// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../models/cooking_step.dart';
import '../../models/ingredient.dart';
import '../../models/recipe.dart';
import '../../providers/app_provider.dart';
import 'recipe_detail_screen.dart';

/// Lets the user check and correct a recipe read from a video BEFORE it is saved.
/// Speech recognition makes mistakes, so nothing is stored until "Save recipe" is tapped.
class RecipeReviewScreen extends StatefulWidget {
  final Recipe draft;

  const RecipeReviewScreen({super.key, required this.draft});

  @override
  State<RecipeReviewScreen> createState() => _RecipeReviewScreenState();
}

class _IngredientRow {
  final TextEditingController name;
  final TextEditingController amount;
  String unit;
  String category;

  _IngredientRow(Ingredient i)
      : name = TextEditingController(text: i.name),
        amount = TextEditingController(text: _formatAmount(i.amount)),
        unit = i.unit,
        category = i.category;

  void dispose() {
    name.dispose();
    amount.dispose();
  }

  static String _formatAmount(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _RecipeReviewScreenState extends State<RecipeReviewScreen> {
  late final TextEditingController _title;
  late final TextEditingController _servings;
  final List<_IngredientRow> _ingredients = [];
  final List<TextEditingController> _steps = [];
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  List<String> get _units => AppConstants.standardUnits;
  List<String> get _categories =>
      AppConstants.pantryCategories.where((c) => c != 'All').toList();

  @override
  void initState() {
    super.initState();
    final r = widget.draft;
    _title = TextEditingController(text: r.title);
    _servings = TextEditingController(text: r.defaultServings.toString());
    for (final i in r.ingredients) {
      _ingredients.add(_IngredientRow(i));
    }
    for (final s in r.instructions) {
      _steps.add(TextEditingController(text: s.instruction));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _servings.dispose();
    for (final i in _ingredients) {
      i.dispose();
    }
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) _dirty = true;
  }

  /// Builds a Recipe from the form, or returns null and sets [_error].
  Recipe? _buildRecipe() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _error = 'Give the recipe a title.';
      return null;
    }
    final servings = int.tryParse(_servings.text.trim());
    if (servings == null || servings < 1 || servings > 50) {
      _error = 'Servings must be a whole number from 1 to 50.';
      return null;
    }

    final ingredients = <Ingredient>[];
    for (final row in _ingredients) {
      final name = row.name.text.trim();
      if (name.isEmpty) continue; // ignore blank rows
      final amount = double.tryParse(row.amount.text.trim().replaceAll(',', '.'));
      if (amount == null || amount <= 0) {
        _error = 'Enter an amount greater than 0 for "$name".';
        return null;
      }
      ingredients.add(Ingredient(
        name: name,
        amount: amount,
        unit: row.unit,
        category: row.category,
      ));
    }
    if (ingredients.isEmpty) {
      _error = 'Add at least one ingredient.';
      return null;
    }

    final instructions = <CookingStep>[];
    for (final c in _steps) {
      final text = c.text.trim();
      if (text.isEmpty) continue;
      instructions.add(CookingStep(stepNumber: instructions.length + 1, instruction: text));
    }
    if (instructions.isEmpty) {
      _error = 'Add at least one cooking step.';
      return null;
    }

    return widget.draft.copyWith(
      title: title,
      defaultServings: servings,
      ingredients: ingredients,
      instructions: instructions,
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final recipe = _buildRecipe();
    if (recipe == null) {
      setState(() {});
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });
    final provider = context.read<AppProvider>();
    final saved = await provider.saveRecipe(recipe);
    if (!mounted) return;

    if (saved == null) {
      setState(() {
        _saving = false;
        _error = provider.errorMessage ?? 'Could not save the recipe. Please try again.';
      });
      return;
    }

    // Only now is the recipe really saved: show it.
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => RecipeDetailScreen(recipe: saved)),
    );
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this recipe?'),
        content: const Text('Your edits have not been saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Review recipe')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.accentAmber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentAmber.withValues(alpha: 0.4)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.fact_check_outlined, color: AppTheme.accentAmber, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Check the ingredients and amounts. Speech recognition can mishear '
                      'quantities, and anything the video did not state was estimated by AI.',
                      style: TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              onChanged: (_) => _markDirty(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Recipe title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _servings,
              onChanged: (_) => _markDirty(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Servings this recipe makes',
                prefixIcon: Icon(Icons.people_alt_outlined),
              ),
            ),
            const SizedBox(height: 24),
            _sectionHeader('Ingredients', onAdd: () {
              setState(() {
                _markDirty();
                _ingredients.add(_IngredientRow(
                  Ingredient(name: '', amount: 1, unit: 'pcs', category: 'Other'),
                ));
              });
            }),
            ..._ingredients.asMap().entries.map((e) => _ingredientCard(e.key, e.value)),
            const SizedBox(height: 24),
            _sectionHeader('Steps', onAdd: () {
              setState(() {
                _markDirty();
                _steps.add(TextEditingController());
              });
            }),
            ..._steps.asMap().entries.map((e) => _stepRow(e.key, e.value)),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error!, style: const TextStyle(fontSize: 13))),
                  ],
                ),
              ),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () async {
                            final navigator = Navigator.of(context);
                            if (await _confirmDiscard()) navigator.pop();
                          },
                    child: const Text('Discard'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(_saving ? 'Saving...' : 'Save recipe'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, {required VoidCallback onAdd}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add'),
          ),
        ],
      ),
    );
  }

  /// Dropdown items must contain the current value, or Flutter throws; AI output can
  /// contain a unit/category the app does not list (e.g. "pinch").
  List<String> _withCurrent(List<String> options, String current) =>
      options.contains(current) ? options : [...options, current];

  Widget _ingredientCard(int index, _IngredientRow row) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: row.name,
                    onChanged: (_) => _markDirty(),
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Ingredient'),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove ingredient',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () {
                    setState(() {
                      _markDirty();
                      _ingredients.removeAt(index).dispose();
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: row.amount,
                    onChanged: (_) => _markDirty(),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    value: row.unit,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: _withCurrent(_units, row.unit)
                        .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                        .toList(),
                    onChanged: (v) => setState(() {
                      _markDirty();
                      if (v != null) row.unit = v;
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    value: row.category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: _withCurrent(_categories, row.category)
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() {
                      _markDirty();
                      if (v != null) row.category = v;
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepRow(int index, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14, right: 10),
            child: CircleAvatar(
              radius: 13,
              backgroundColor: AppTheme.primaryGreen.withValues(alpha: 0.2),
              child: Text('${index + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => _markDirty(),
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Describe this step'),
            ),
          ),
          IconButton(
            tooltip: 'Remove step',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () {
              setState(() {
                _markDirty();
                _steps.removeAt(index).dispose();
              });
            },
          ),
        ],
      ),
    );
  }
}
