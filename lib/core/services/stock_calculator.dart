import '../../models/ingredient.dart';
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

  // Generic descriptors/containers ignored when suggesting possible duplicates
  // so e.g. "Red Pepper" does not suggest "Red Onion", while "Full Cream Milk"
  // still suggests "Fresh Milk" via the shared token "milk".
  static const Set<String> _descriptorStopWords = {
    'fresh', 'whole', 'organic', 'raw', 'dried', 'frozen', 'canned',
    'sliced', 'diced', 'chopped', 'minced', 'ground', 'crushed', 'grated',
    'red', 'green', 'yellow', 'white', 'black', 'brown', 'blue',
    'large', 'small', 'medium', 'mini', 'baby', 'big',
    'extra', 'virgin', 'low', 'fat', 'free', 'light', 'dark', 'full',
    'cream', 'sweet', 'hot', 'cold', 'spicy', 'mild', 'salted', 'unsalted',
    'cooked', 'boiled', 'fried', 'roasted',
    'pack', 'packet', 'bag', 'box', 'bottle', 'can', 'jar', 'tin', 'net',
    'of', 'and', 'in', 'with', 'the', 'for',
  };

  /// True when two names have the exact same singularized word tokens
  /// (e.g. "Egg" vs "Eggs", "Fresh Garlic" vs "Garlic Fresh").
  static bool isStrongDuplicateMatch(String a, String b) {
    final ta = nameTokens(a).toSet();
    final tb = nameTokens(b).toSet();
    return ta.isNotEmpty && ta.length == tb.length && ta.containsAll(tb);
  }

  /// Finds existing pantry items with a *different* normalized name that look
  /// like possible duplicates of [itemName] (e.g. "Full Cream Milk" -> "Fresh Milk",
  /// "Egg" -> "Eggs"). Returns an empty list if an exact normalized-name match
  /// already exists (since exact matches auto-merge without prompting).
  static List<PantryItem> findPossibleDuplicates(
    String itemName,
    List<PantryItem> existing,
  ) {
    final normIncoming = itemName.trim().toLowerCase();
    if (normIncoming.isEmpty) return [];

    // Exact normalized name matches already auto-merge silently.
    if (existing.any((p) => p.normalizedName == normIncoming)) {
      return [];
    }

    final incomingTokens = nameTokens(itemName).toSet();
    final incomingMeaningful = incomingTokens
        .where((t) => t.length >= 3 && !_descriptorStopWords.contains(t))
        .toSet();
    if (incomingMeaningful.isEmpty && incomingTokens.isEmpty) return [];

    final scored = <({PantryItem item, int score})>[];
    for (final p in existing) {
      final pt = nameTokens(p.name).toSet();
      if (pt.isEmpty) continue;

      final isStrong =
          incomingTokens.length == pt.length && incomingTokens.containsAll(pt);
      final pMeaningful = pt
          .where((t) => t.length >= 3 && !_descriptorStopWords.contains(t))
          .toSet();
      final sharedCount = incomingMeaningful.intersection(pMeaningful).length;

      if (isStrong || sharedCount > 0) {
        scored.add((item: p, score: (isStrong ? 100 : 0) + sharedCount));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
    });

    return scored.map((e) => e.item).toList();
  }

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

  /// Resolves the pantry items to use for a single [ingredient]:
  /// if [ingredient.mappedPantryId] is set and still exists in [pantry],
  /// uses that exact item; otherwise falls back to [findMatches].
  static List<PantryItem> resolveMatches(
    Ingredient ingredient,
    List<PantryItem> pantry,
  ) {
    if (ingredient.hasManualMapping) {
      for (final p in pantry) {
        if (p.id == ingredient.mappedPantryId) {
          return [p];
        }
      }
      // Mapped item was deleted from pantry — treat as missing until re-linked.
      return [];
    }
    return findMatches(ingredient.name, pantry);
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
      final matches = resolveMatches(ing, pantryItems);

      if (matches.isEmpty) {
        results.add(IngredientStockStatus(
          ingredientName: ing.name,
          requiredAmount: needed,
          requiredUnit: ing.unit,
          pantryAmount: 0.0,
          pantryUnit: ing.unit,
          badgeType: StockBadgeType.missing,
          difference: -needed,
          matchedPantryId: ing.mappedPantryId,
          matchedPantryName: ing.mappedPantryName,
          isManuallyMapped: ing.hasManualMapping,
          category: ing.category,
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
          matchedPantryId: matches.first.id,
          matchedPantryName: matches.first.name,
          isManuallyMapped: ing.hasManualMapping,
          category: ing.category,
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
        matchedPantryId: matches.first.id,
        matchedPantryName: matches.first.name,
        isManuallyMapped: ing.hasManualMapping,
        category: ing.category,
      ));
    }
    return results;
  }

  /// Builds deduction payloads converted into each matched pantry item's unit.
  /// Returns null if any ingredient is missing, insufficient, or has mismatched units.
  static List<Map<String, dynamic>>? buildDeductionPlan({
    required Recipe recipe,
    required int targetServings,
    required List<PantryItem> pantryItems,
  }) {
    final base = recipe.defaultServings > 0 ? recipe.defaultServings : 2;
    final scaleFactor = targetServings / base;

    // Track remaining balance per pantry item ID so two ingredients mapped to
    // the same pantry item cannot overdraw it.
    final remainingById = <String, double>{
      for (final p in pantryItems) p.id: p.quantity,
    };
    final plan = <Map<String, dynamic>>[];

    for (final ing in recipe.ingredients) {
      var remainingNeeded =
          double.parse((ing.amount * scaleFactor).toStringAsFixed(4));
      if (remainingNeeded <= 0) continue;

      final matches = resolveMatches(ing, pantryItems);
      if (matches.isEmpty) return null;

      bool anyComparable = false;
      for (final m in matches) {
        if (remainingNeeded <= _epsilon) break;
        final availableInPantryUnit = remainingById[m.id] ?? 0.0;
        if (availableInPantryUnit <= _epsilon) continue;

        final neededInPantryUnit = convert(remainingNeeded, ing.unit, m.unit);
        if (neededInPantryUnit == null) continue;
        anyComparable = true;

        final takeInPantryUnit = neededInPantryUnit <= availableInPantryUnit
            ? neededInPantryUnit
            : availableInPantryUnit;
        final roundedTake = double.parse(takeInPantryUnit.toStringAsFixed(4));
        if (roundedTake <= 0) continue;

        remainingById[m.id] =
            (availableInPantryUnit - roundedTake).clamp(0.0, double.infinity);

        final takenInRecipeUnit = convert(roundedTake, m.unit, ing.unit) ?? 0.0;
        remainingNeeded =
            (remainingNeeded - takenInRecipeUnit).clamp(0.0, double.infinity);

        plan.add({
          'pantry_id': m.id,
          'name': ing.name,
          'pantry_name': m.name,
          'amount': double.parse(roundedTake.toStringAsFixed(2)),
          'unit': m.unit,
        });
      }

      if (!anyComparable || remainingNeeded > 0.01) {
        return null;
      }
    }

    // Aggregate deductions per pantry_id so two ingredients sharing one pantry
    // item are validated atomically as a combined total.
    final aggregated = <String, Map<String, dynamic>>{};
    for (final entry in plan) {
      final pid = entry['pantry_id'] as String;
      if (aggregated.containsKey(pid)) {
        final existing = aggregated[pid]!;
        final combinedAmount =
            (existing['amount'] as double) + (entry['amount'] as double);
        existing['amount'] = double.parse(combinedAmount.toStringAsFixed(2));
        final names = existing['name'] as String;
        final nextName = entry['name'] as String;
        if (!names.contains(nextName)) {
          existing['name'] = '$names, $nextName';
        }
      } else {
        aggregated[pid] = Map<String, dynamic>.from(entry);
      }
    }

    return aggregated.values.toList();
  }
}
