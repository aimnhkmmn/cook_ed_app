import 'package:flutter_test/flutter_test.dart';
import 'package:cook_ed_app/core/services/stock_calculator.dart';
import 'package:cook_ed_app/models/ingredient.dart';
import 'package:cook_ed_app/models/pantry_item.dart';
import 'package:cook_ed_app/models/recipe.dart';
import 'package:cook_ed_app/models/stock_status.dart';

PantryItem pantry(String name, double qty, String unit) => PantryItem(
      id: '$name-$qty-$unit',
      userId: 'u',
      name: name,
      quantity: qty,
      unit: unit,
    );

Recipe recipe(List<Ingredient> ingredients, {int servings = 2}) => Recipe(
      id: 'r',
      userId: 'u',
      title: 'Test',
      defaultServings: servings,
      ingredients: ingredients,
      instructions: [],
    );

IngredientStockStatus checkOne(
  Ingredient ing,
  List<PantryItem> items, {
  int target = 2,
  int base = 2,
}) =>
    StockCalculator.check(
      recipe: recipe([ing], servings: base),
      targetServings: target,
      pantryItems: items,
    ).first;

void main() {
  group('scaling', () {
    test('doubles amounts when servings double', () {
      final r = checkOne(Ingredient(name: 'Chicken Breast', amount: 400, unit: 'g'),
          [pantry('Chicken Breast', 1000, 'g')],
          target: 4);
      expect(r.requiredAmount, 800);
    });

    test('halves amounts and keeps 2 decimals', () {
      final r = checkOne(Ingredient(name: 'Salt', amount: 1, unit: 'tsp'),
          [pantry('Salt', 100, 'tsp')],
          target: 1);
      expect(r.requiredAmount, 0.5);
    });
  });

  group('badges', () {
    test('adequate when enough', () {
      final r = checkOne(Ingredient(name: 'Garlic', amount: 4, unit: 'cloves'),
          [pantry('Garlic', 10, 'cloves')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('exactly enough is adequate', () {
      final r = checkOne(Ingredient(name: 'Garlic', amount: 4, unit: 'cloves'),
          [pantry('Garlic', 4, 'cloves')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('insufficient when some but not enough', () {
      final r = checkOne(Ingredient(name: 'Chicken Breast', amount: 400, unit: 'g'),
          [pantry('Chicken Breast', 300, 'g')]);
      expect(r.badgeType, StockBadgeType.insufficient);
      expect(r.difference, -100);
    });

    test('missing when not in pantry', () {
      final r = checkOne(Ingredient(name: 'Parmesan', amount: 50, unit: 'g'),
          [pantry('Garlic', 10, 'cloves')]);
      expect(r.badgeType, StockBadgeType.missing);
    });

    test('missing when pantry quantity is zero', () {
      final r = checkOne(Ingredient(name: 'Garlic', amount: 4, unit: 'cloves'),
          [pantry('Garlic', 0, 'cloves')]);
      expect(r.badgeType, StockBadgeType.missing);
    });
  });

  group('unit conversion', () {
    test('kg pantry satisfies g recipe', () {
      final r = checkOne(Ingredient(name: 'Chicken Breast', amount: 400, unit: 'g'),
          [pantry('Chicken Breast', 1, 'kg')]);
      expect(r.badgeType, StockBadgeType.adequate);
      expect(r.pantryAmount, 1000);
    });

    test('ml pantry vs tbsp recipe', () {
      final r = checkOne(Ingredient(name: 'Soy Sauce', amount: 2, unit: 'tbsp'),
          [pantry('Soy Sauce', 100, 'ml')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('unit aliases are understood', () {
      expect(StockCalculator.convert(1, 'Kilograms', 'grams'), 1000);
      expect(StockCalculator.convert(1, 'litre', 'ml'), 1000);
    });

    test('incompatible units give unitMismatch, not a wrong answer', () {
      final r = checkOne(Ingredient(name: 'Onion', amount: 200, unit: 'g'),
          [pantry('Onion', 3, 'pcs')]);
      expect(r.badgeType, StockBadgeType.unitMismatch);
    });

    test('mass and volume are not mixed', () {
      expect(StockCalculator.convert(100, 'g', 'ml'), isNull);
    });
  });

  group('matching', () {
    test('duplicate pantry entries are added together', () {
      final r = checkOne(Ingredient(name: 'Eggs', amount: 10, unit: 'pcs'),
          [pantry('Eggs', 6, 'pcs'), pantry('Eggs', 6, 'pcs')]);
      expect(r.badgeType, StockBadgeType.adequate);
      expect(r.pantryAmount, 12);
    });

    test('plural / singular match', () {
      final r = checkOne(Ingredient(name: 'Egg', amount: 2, unit: 'pcs'),
          [pantry('Eggs', 12, 'pcs')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('case-insensitive', () {
      final r = checkOne(Ingredient(name: 'OLIVE OIL', amount: 30, unit: 'ml'),
          [pantry('olive oil', 500, 'ml')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('whole-word containment matches (Garlic vs Fresh Garlic Bulb)', () {
      final r = checkOne(Ingredient(name: 'Garlic', amount: 4, unit: 'cloves'),
          [pantry('Fresh Garlic Bulb', 10, 'cloves')]);
      expect(r.badgeType, StockBadgeType.adequate);
    });

    test('does not match inside another word (oil vs boiled rice)', () {
      final r = checkOne(Ingredient(name: 'Oil', amount: 30, unit: 'ml'),
          [pantry('Boiled Rice', 500, 'g')]);
      expect(r.badgeType, StockBadgeType.missing);
    });

    test('exact match is preferred over partial', () {
      final matches = StockCalculator.findMatches('Butter', [
        pantry('Peanut Butter', 300, 'g'),
        pantry('Butter', 200, 'g'),
      ]);
      expect(matches.length, 1);
      expect(matches.first.name, 'Butter');
    });
  });

  group('formatAmount', () {
    test('drops trailing zeros', () {
      expect(formatAmount(400.0), '400');
      expect(formatAmount(2.5), '2.5');
      expect(formatAmount(0.25), '0.25');
    });
  });

  group('manual pantry mapping & deduction plan', () {
    test('uses mapped pantry item instead of name match (Chicken Breast -> Whole Chicken)', () {
      final wholeChicken = PantryItem(
        id: 'p-whole',
        userId: 'u',
        name: 'Whole Chicken',
        quantity: 1.5,
        unit: 'kg',
      );
      final mappedIng = Ingredient(
        name: 'Chicken Breast',
        amount: 500,
        unit: 'g',
        mappedPantryId: wholeChicken.id,
        mappedPantryName: wholeChicken.name,
      );

      final statuses = StockCalculator.check(
        recipe: recipe([mappedIng], servings: 2),
        targetServings: 2,
        pantryItems: [wholeChicken],
      );
      expect(statuses.first.badgeType, StockBadgeType.adequate);
      expect(statuses.first.isManuallyMapped, isTrue);
      expect(statuses.first.matchedPantryName, 'Whole Chicken');
      expect(statuses.first.pantryAmount, 1500);

      final plan = StockCalculator.buildDeductionPlan(
        recipe: recipe([mappedIng], servings: 2),
        targetServings: 2,
        pantryItems: [wholeChicken],
      );
      expect(plan, isNotNull);
      expect(plan!.length, 1);
      expect(plan.first['pantry_id'], 'p-whole');
      expect(plan.first['amount'], 0.5);
      expect(plan.first['unit'], 'kg');
    });

    test('blocks deduction plan when stock is insufficient or missing', () {
      final items = [pantry('Garlic', 2, 'cloves')];
      final rec = recipe([
        Ingredient(name: 'Garlic', amount: 4, unit: 'cloves'),
      ]);

      final plan = StockCalculator.buildDeductionPlan(
        recipe: rec,
        targetServings: 2,
        pantryItems: items,
      );
      expect(plan, isNull);

      final status = StockCalculator.check(
        recipe: rec,
        targetServings: 2,
        pantryItems: items,
      ).first;
      expect(status.shortageAmount, 2);
    });

    test('aggregates two ingredients mapped to the same pantry item and blocks overdraw', () {
      final wholeChicken = PantryItem(
        id: 'p-whole',
        userId: 'u',
        name: 'Whole Chicken',
        quantity: 600,
        unit: 'g',
      );
      final rec = recipe([
        Ingredient(
          name: 'Chicken Breast',
          amount: 400,
          unit: 'g',
          mappedPantryId: 'p-whole',
          mappedPantryName: 'Whole Chicken',
        ),
        Ingredient(
          name: 'Chicken Thigh',
          amount: 300,
          unit: 'g',
          mappedPantryId: 'p-whole',
          mappedPantryName: 'Whole Chicken',
        ),
      ]);

      expect(
        StockCalculator.buildDeductionPlan(
          recipe: rec,
          targetServings: 2,
          pantryItems: [wholeChicken],
        ),
        isNull,
      );
    });
  });

  group('possible duplicate suggestions', () {
    test('suggests Fresh Milk when adding Full Cream Milk', () {
      final existing = [pantry('Fresh Milk', 1, 'l')];
      final candidates =
          StockCalculator.findPossibleDuplicates('Full Cream Milk', existing);
      expect(candidates.map((p) => p.name), ['Fresh Milk']);
    });

    test('suggests Eggs when adding Egg and flags as strong match', () {
      final existing = [pantry('Eggs', 10, 'pcs')];
      final candidates =
          StockCalculator.findPossibleDuplicates('Egg', existing);
      expect(candidates.map((p) => p.name), ['Eggs']);
      expect(StockCalculator.isStrongDuplicateMatch('Egg', 'Eggs'), isTrue);
    });

    test('ignores generic descriptors so Red Pepper does not match Red Onion', () {
      final existing = [pantry('Red Onion', 3, 'pcs')];
      final candidates =
          StockCalculator.findPossibleDuplicates('Red Pepper', existing);
      expect(candidates, isEmpty);
    });

    test('skips prompt when exact normalized name already exists', () {
      final existing = [pantry('Milk', 1, 'l')];
      final candidates =
          StockCalculator.findPossibleDuplicates(' milk ', existing);
      expect(candidates, isEmpty);
    });
  });
}
