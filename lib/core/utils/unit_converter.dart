/// Shared unit normalization and conversion helpers for mass and volume units.
class UnitConverter {
  static const Map<String, double> _massFactorsToGrams = {
    'mg': 0.001,
    'g': 1.0,
    'kg': 1000.0,
    'oz': 28.3495,
    'lb': 453.592,
  };

  static const Map<String, double> _volumeFactorsToMl = {
    'ml': 1.0,
    'l': 1000.0,
    'tsp': 5.0,
    'tbsp': 15.0,
    'cup': 240.0,
  };

  static const Map<String, String> _aliases = {
    'gram': 'g',
    'grams': 'g',
    'kilogram': 'kg',
    'kilograms': 'kg',
    'lbs': 'lb',
    'liter': 'l',
    'liters': 'l',
    'cups': 'cup',
    'pc': 'pcs',
    'piece': 'pcs',
    'pieces': 'pcs',
    'clove': 'cloves',
    'packs': 'pack',
  };

  /// Normalizes common singular/plural/casing variants (e.g., 'Grams' -> 'g').
  static String normalizeUnit(String unit) {
    final cleaned = unit.trim().toLowerCase();
    return _aliases[cleaned] ?? cleaned;
  }

  /// Converts [amount] from [fromUnit] into [toUnit].
  ///
  /// Returns `null` if the two units belong to incompatible dimensions
  /// (for example, `'g'` vs `'pcs'`).
  static double? convert(double amount, String fromUnit, String toUnit) {
    final from = normalizeUnit(fromUnit);
    final to = normalizeUnit(toUnit);

    if (from == to) {
      return amount;
    }

    final fromMass = _massFactorsToGrams[from];
    final toMass = _massFactorsToGrams[to];
    if (fromMass != null && toMass != null) {
      return (amount * fromMass) / toMass;
    }

    final fromVol = _volumeFactorsToMl[from];
    final toVol = _volumeFactorsToMl[to];
    if (fromVol != null && toVol != null) {
      return (amount * fromVol) / toVol;
    }

    return null;
  }

  /// Rounds a quantity to [decimals] places to prevent binary floating-point drift.
  static double roundQuantity(double value, {int decimals = 3}) {
    return double.parse(value.toStringAsFixed(decimals));
  }

  /// Formats a numeric quantity cleanly without trailing zeroes (e.g., `1.600` -> `1.6`).
  static String formatQuantity(double value, {int maxDecimals = 2}) {
    final fixed = value.toStringAsFixed(maxDecimals);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
