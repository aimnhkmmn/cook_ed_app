// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

enum StockBadgeType {
  adequate,     // ✓ Checkmark (Green)
  insufficient, // ! Exclamation (Amber)
  missing,      // × Cross (Red)
  unitMismatch  // ? Units cannot be compared (Grey), e.g. pantry has pcs but recipe needs g
}

/// Formats 400.0 -> "400", 2.5 -> "2.5", 0.25 -> "0.25" (no trailing zeros).
String formatAmount(double value) {
  var text = value.toStringAsFixed(2);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return text == '-0' ? '0' : text;
}

class IngredientStockStatus {
  final String ingredientName;
  final double requiredAmount;
  final String requiredUnit;
  final double pantryAmount;
  final String pantryUnit;
  final StockBadgeType badgeType;
  final double difference; // positive = surplus, negative = deficit
  final String? matchedPantryId;
  final String? matchedPantryName;
  final bool isManuallyMapped;
  final String category;

  IngredientStockStatus({
    required this.ingredientName,
    required this.requiredAmount,
    required this.requiredUnit,
    required this.pantryAmount,
    required this.pantryUnit,
    required this.badgeType,
    required this.difference,
    this.matchedPantryId,
    this.matchedPantryName,
    this.isManuallyMapped = false,
    this.category = 'Other',
  });

  /// Positive amount needed to purchase for grocery list (0 if adequate).
  double get shortageAmount {
    switch (badgeType) {
      case StockBadgeType.adequate:
        return 0.0;
      case StockBadgeType.insufficient:
        return double.parse((-difference).toStringAsFixed(2));
      case StockBadgeType.missing:
      case StockBadgeType.unitMismatch:
        return requiredAmount;
    }
  }

  String get badgeSymbol {
    switch (badgeType) {
      case StockBadgeType.adequate:
        return '✓';
      case StockBadgeType.insufficient:
        return '!';
      case StockBadgeType.missing:
        return '×';
      case StockBadgeType.unitMismatch:
        return '?';
    }
  }

  Color get badgeColor {
    switch (badgeType) {
      case StockBadgeType.adequate:
        return const Color(0xFF10B981); // Emerald Green
      case StockBadgeType.insufficient:
        return const Color(0xFFF59E0B); // Amber
      case StockBadgeType.missing:
        return const Color(0xFFEF4444); // Red
      case StockBadgeType.unitMismatch:
        return const Color(0xFF94A3B8); // Grey
    }
  }

  String get label {
    switch (badgeType) {
      case StockBadgeType.adequate:
        return 'Adequate';
      case StockBadgeType.insufficient:
        return 'Insufficient';
      case StockBadgeType.missing:
        return 'Missing';
      case StockBadgeType.unitMismatch:
        return 'Check units';
    }
  }

  String get description {
    switch (badgeType) {
      case StockBadgeType.adequate:
        return 'In stock: ${formatAmount(pantryAmount)} $pantryUnit (Needs ${formatAmount(requiredAmount)} $requiredUnit)';
      case StockBadgeType.insufficient:
        return 'Only ${formatAmount(pantryAmount)} $pantryUnit in stock (Short by ${formatAmount(-difference)} $requiredUnit)';
      case StockBadgeType.missing:
        return '0 in pantry (Needs ${formatAmount(requiredAmount)} $requiredUnit)';
      case StockBadgeType.unitMismatch:
        return 'Pantry has ${formatAmount(pantryAmount)} $pantryUnit but recipe needs ${formatAmount(requiredAmount)} $requiredUnit - check manually';
    }
  }
}
