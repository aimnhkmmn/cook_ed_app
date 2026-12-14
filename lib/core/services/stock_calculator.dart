import '../../models/pantry_item.dart';
import '../../models/recipe.dart';
import '../../models/stock_status.dart';

/// Module 3: Portion Scaling & Stock Checking (pure logic, no UI / network).
class StockCalculator {
  StockCalculator._();

  static const double _epsilon = 0.0001;

  // Conversion factors to a base unit (mass -> g, volume -> ml).
  static const Map<String, double> _massToGram = {
    'mg': 0.001,
    'g': 1.0,
    'kg': 1000.0,
    'oz': 28.3495,
    'lb': 453.592,
  };
  static const Map<String, double> _volumeToMl = {
    'ml': 1.0,
    'l': 1000.0,
    'tsp': 5.0,
    'tbsp': 15.0,
    'cup': 240.0,
  };

  static const Map<String, String> _unitAliases = {
    'gram': 'g', 'grams': 'g', 'gm': 'g',
    'kilogram': 'kg', 'kilograms': 'kg', 'kgs': 'kg',
    'milligram': 'mg', 'milligrams': 'mg',
    'ounce': 'oz', 'ounces': 'oz',
    'pound': 'lb', 'pounds': 'lb', 'lbs': 'lb',
    'milliliter': 'ml', 'milliliters': 'ml', 'millilitre': 'ml', 'millilitres': 'ml',
    'liter': 'l', 'liters': 'l', 'litre': 'l', 'litres': 'l', 'ltr': 'l',
    'teaspoon': 'tsp', 'teaspoons': 'tsp', 'tsps': 'tsp',
    'tablespoon': 'tbsp', 'tablespoons': 'tbsp', 'tbsps': 'tbsp',
    'cups': 'cup',
    'pc': 'pcs', 'piece': 'pcs', 'pieces': 'pcs', 'unit': 'pcs', 'units': 'pcs',
    'clove': 'cloves',
  };

  /// Lower-cases and maps aliases, e.g. "Grams" -> "g", "Litre" -> "l".
  static String normalizeUnit(String unit) {
    final u = unit.trim().toLowerCase().replaceAll('.', '');
    return _unitAliases[u] ?? u;
  }

  /// Converts [amount] between units. Returns null when they cannot be
  /// compared (e.g. g -> pcs, or ml -> g).
  static double? convert(double amount, String fromUnit, String toUnit) {
    final from = normalizeUnit(fromUnit);
    final to = normalizeUnit(toUnit);
    if (from == to) return amount;
    if (_massToGram.containsKey(from) && _massToGram.containsKey(to)) {
      return amount * _massToGram[from]! / _massToGram[to]!;
    }
    if (_volumeToMl.containsKey(from) && _volumeToMl.containsKey(to)) {
      return amount * _volumeToMl[from]! / _volumeToMl[to]!;
    }
    return null;
  }

  // --- Name matching (whole words, plural-insensitive) ---

  static String _singular(String w) {
    if (w.length > 3 && w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
    if (w.length > 3 && w.endsWith('oes')) return w.substring(0, w.length - 2);
    if (w.length > 2 && w.endsWith('s') && !w.endsWith('ss')) {
      return w.substring(0, w.length - 1);
    }
    return w;
  }

  static List<String> nameTokens(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map(_singular)
        .toList();
  }

  static bool _sameWords(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  static bool _isSubset(List<String> small, List<String> big) =>
      small.isNotEmpty && big.toSet().containsAll(small);

  /// All pantry items that match [ingredientName].
  /// Exact (same words) matches win; otherwise whole-word containment
  /// ("Garlic" matches "Fresh Garlic Bulb", but "oil" no longer matches "boiled").
  static List<PantryItem> findMatches(
    String ingredientName,
    List<PantryItem> pantry,
  ) {
    final ing = nameTokens(ingredientName);
    if (ing.isEmpty) return [];
    final exact = <PantryItem>[];
    final partial = <PantryItem>[];
    for (final p in pantry) {
      final pt = nameTokens(p.name);
      if (_sameWords(ing, pt)) {
        exact.add(p);
      } else if (_isSubset(ing, pt) || _isSubset(pt, ing)) {
        partial.add(p);
      }
    }
    return exact.isNotEmpty ? exact : partial;
  }

  /// Scales the recipe to [targetServings] and checks each ingredient
  /// against the pantry.
  static List<IngredientStockStatus> check({
    required Recipe recipe,
    required int targetServings,
    required List<PantryItem> pantryItems,
  }) {
    final base = recipe.defaultServings > 0 ? recipe.defaultServings : 2;
    final scaleFactor = targetServings / base;
    final results = <IngredientStockStatus>[];

    for (final ing in recipe.ingredients) {
      final needed = double.parse((ing.amount * scaleFactor).toStringAsFixed(2));
      final matches = findMatches(ing.name, pantryItems);

      if (matches.isEmpty) {
        results.add(IngredientStockStatus(
          ingredientName: ing.name,
          requiredAmount: needed,
          requiredUnit: ing.unit,
          pantryAmount: 0.0,
          pantryUnit: ing.unit,
          badgeType: StockBadgeType.missing,
          difference: -needed,
        ));
        continue;
      }

      // Add up every matching pantry entry that can be converted to the recipe unit.
      double total = 0.0;
      bool anyComparable = false;
      for (final m in matches) {
        final converted = convert(m.quantity, m.unit, ing.unit);
        if (converted != null) {
          total += converted;
          anyComparable = true;
        }
      }

      if (!anyComparable) {
        results.add(IngredientStockStatus(
          ingredientName: ing.name,
          requiredAmount: needed,
          requiredUnit: ing.unit,
          pantryAmount: matches.first.quantity,
          pantryUnit: matches.first.unit,
          badgeType: StockBadgeType.unitMismatch,
          difference: 0.0,
        ));
        continue;
      }

      total = double.parse(total.toStringAsFixed(2));
      final StockBadgeType badge;
      if (total + _epsilon >= needed) {
        badge = StockBadgeType.adequate;
      } else if (total > 0) {
        badge = StockBadgeType.insufficient;
      } else {
        badge = StockBadgeType.missing;
      }

      results.add(IngredientStockStatus(
        ingredientName: ing.name,
        requiredAmount: needed,
        requiredUnit: ing.unit,
        pantryAmount: total,
        pantryUnit: ing.unit, // shown in the recipe's unit after conversion
        badgeType: badge,
        difference: double.parse((total - needed).toStringAsFixed(2)),
      ));
    }
    return results;
  }
}
