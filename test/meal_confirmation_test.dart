// ignore_for_file: deprecated_member_use

import 'package:cook_ed_app/core/services/api_service.dart';
import 'package:cook_ed_app/core/services/supabase_service.dart';
import 'package:cook_ed_app/core/utils/unit_converter.dart';
import 'package:cook_ed_app/models/cooking_step.dart';
import 'package:cook_ed_app/models/ingredient.dart';
import 'package:cook_ed_app/models/pantry_item.dart';
import 'package:cook_ed_app/models/recipe.dart';
import 'package:cook_ed_app/models/stock_status.dart';
import 'package:cook_ed_app/providers/app_provider.dart';
import 'package:cook_ed_app/ui/recipe/meal_confirmation_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Recipe _makeRecipe({
  required String ingredientName,
  required double amount,
  required String unit,
  int defaultServings = 2,
}) {
  return Recipe(
    id: 'recipe-1',
    userId: 'demo-user-123',
    title: 'Test Chicken Dish',
    defaultServings: defaultServings,
    ingredients: [
      Ingredient(
        name: ingredientName,
        amount: amount,
        unit: unit,
        category: 'Meat & Seafood',
      ),
    ],
    instructions: [CookingStep(stepNumber: 1, instruction: 'Cook.')],
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  late SupabaseService supabase;
  late ApiService api;

  setUp(() {
    supabase = SupabaseService();
    supabase.resetMockForTesting(signedIn: true);
    api = ApiService();
  });

  group('Unit conversion & stock checking', () {
    test('UnitConverter converts g to kg and ml to l accurately', () {
      expect(UnitConverter.convert(400, 'g', 'kg'), 0.4);
      expect(UnitConverter.convert(500, 'ml', 'l'), 0.5);
      expect(UnitConverter.convert(1.5, 'kg', 'g'), 1500.0);
      expect(UnitConverter.convert(400, 'g', 'pcs'), isNull);
    });

    test('checkStock recognizes 2 kg pantry is adequate for 400 g recipe', () {
      final recipe = _makeRecipe(
        ingredientName: 'Chicken Breast',
        amount: 400,
        unit: 'g',
      );
      final pantry = [
        PantryItem(
          id: 'p-1',
          userId: 'demo-user-123',
          name: 'Chicken Breast',
          category: 'Meat & Seafood',
          quantity: 2.0,
          unit: 'kg',
          createdAt: DateTime(2026, 1, 1),
        ),
      ];

      final status = api.checkStock(
        recipe: recipe,
        targetServings: 2,
        pantryItems: pantry,
      );

      expect(status, hasLength(1));
      expect(status.first.badgeType, StockBadgeType.adequate);
      expect(status.first.difference, 1600.0);
      expect(status.first.isUnitMismatch, isFalse);
    });
  });

  group('Meal confirmation deduction', () {
    test('Cooking 400 g from 2 kg leaves 1.6 kg', () async {
      await supabase.addPantryItem(
        PantryItem(
          id: 'p-chicken',
          userId: 'demo-user-123',
          name: 'Chicken Breast',
          category: 'Meat & Seafood',
          quantity: 2.0,
          unit: 'kg',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final provider = AppProvider(supabase: supabase, api: api);
      await provider.refreshPantry();

      final recipe = _makeRecipe(
        ingredientName: 'Chicken Breast',
        amount: 400,
        unit: 'g',
      );

      final result = await provider.confirmMealAndDeductStock(
        recipe: recipe,
        servings: 2,
      );

      expect(result['success'], isTrue);
      expect(result['deducted_items_count'], 1);
      final updated = provider.pantryItems.firstWhere(
        (i) => i.id == 'p-chicken',
      );
      expect(updated.quantity, 1.6);
      expect(updated.unit, 'kg');
    });

    test('Two simultaneous confirmations both deduct correctly', () async {
      await supabase.addPantryItem(
        PantryItem(
          id: 'p-chicken',
          userId: 'demo-user-123',
          name: 'Chicken Breast',
          category: 'Meat & Seafood',
          quantity: 2.0,
          unit: 'kg',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final provider = AppProvider(supabase: supabase, api: api);
      await provider.refreshPantry();

      final recipe = _makeRecipe(
        ingredientName: 'Chicken Breast',
        amount: 400,
        unit: 'g',
      );

      final results = await Future.wait([
        provider.confirmMealAndDeductStock(recipe: recipe, servings: 2),
        provider.confirmMealAndDeductStock(recipe: recipe, servings: 2),
      ]);

      expect(results[0]['success'], isTrue);
      expect(results[1]['success'], isTrue);

      final updated = provider.pantryItems.firstWhere(
        (i) => i.id == 'p-chicken',
      );
      expect(updated.quantity, 1.2);
    });

    test('A signed-out request is refused', () async {
      await supabase.addPantryItem(
        PantryItem(
          id: 'p-chicken',
          userId: 'demo-user-123',
          name: 'Chicken Breast',
          category: 'Meat & Seafood',
          quantity: 2.0,
          unit: 'kg',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      await supabase.signOut();

      await expectLater(
        () => supabase.deductPantryStock(
          recipeTitle: 'Test Chicken Dish',
          recipeId: 'recipe-1',
          servings: 2,
          items: [
            {'name': 'Chicken Breast', 'amount': 400.0, 'unit': 'g'},
          ],
        ),
        throwsStateError,
      );

      final provider = AppProvider(supabase: supabase, api: api);
      await provider.refreshPantry();
      final recipe = _makeRecipe(
        ingredientName: 'Chicken Breast',
        amount: 400,
        unit: 'g',
      );

      final res = await provider.confirmMealAndDeductStock(
        recipe: recipe,
        servings: 2,
      );
      expect(res['success'], isFalse);
      expect(res['message'].toString().toLowerCase(), contains('sign-in'));
      expect(provider.pantryItems.first.quantity, 2.0);
    });

    test('Incompatible unit does not corrupt pantry quantity', () async {
      await supabase.addPantryItem(
        PantryItem(
          id: 'p-eggs',
          userId: 'demo-user-123',
          name: 'Eggs',
          category: 'Dairy & Eggs',
          quantity: 12.0,
          unit: 'pcs',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final provider = AppProvider(supabase: supabase, api: api);
      await provider.refreshPantry();

      final recipe = _makeRecipe(
        ingredientName: 'Eggs',
        amount: 200,
        unit: 'g',
      );

      final res = await provider.confirmMealAndDeductStock(
        recipe: recipe,
        servings: 2,
      );

      expect(res['success'], isTrue);
      expect(res['deducted_items_count'], 0);
      expect(provider.pantryItems.first.quantity, 12.0);
    });
  });

  group('MealConfirmationDialog UI warnings', () {
    testWidgets('warns clearly when items are short or missing', (
      tester,
    ) async {
      final provider = AppProvider(supabase: supabase, api: api);
      final recipe = _makeRecipe(
        ingredientName: 'Heavy Cream',
        amount: 200,
        unit: 'ml',
      );

      final statusList = [
        IngredientStockStatus(
          ingredientName: 'Chicken Breast',
          requiredAmount: 400,
          requiredUnit: 'g',
          pantryAmount: 2.0,
          pantryUnit: 'kg',
          badgeType: StockBadgeType.adequate,
          difference: 1600,
        ),
        IngredientStockStatus(
          ingredientName: 'Heavy Cream',
          requiredAmount: 200,
          requiredUnit: 'ml',
          pantryAmount: 150,
          pantryUnit: 'ml',
          badgeType: StockBadgeType.insufficient,
          difference: -50,
        ),
        IngredientStockStatus(
          ingredientName: 'Parmesan Cheese',
          requiredAmount: 50,
          requiredUnit: 'g',
          pantryAmount: 0,
          pantryUnit: 'g',
          badgeType: StockBadgeType.missing,
          difference: -50,
        ),
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: MealConfirmationDialog(
                recipe: recipe,
                targetServings: 2,
                stockStatusList: statusList,
              ),
            ),
          ),
        ),
      );

      expect(
        find.text('Some ingredients are missing or low in stock'),
        findsOneWidget,
      );
      expect(find.textContaining('Missing (1, will be skipped)'), findsOneWidget);
      expect(
        find.textContaining('Low in stock (1, will deplete to 0)'),
        findsOneWidget,
      );
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('Confirm & Deduct Available'), findsOneWidget);
    });

    testWidgets('disables confirmation and warns when signed out', (
      tester,
    ) async {
      supabase.resetMockForTesting(signedIn: false);
      final provider = AppProvider(supabase: supabase, api: api);
      final recipe = _makeRecipe(
        ingredientName: 'Chicken Breast',
        amount: 400,
        unit: 'g',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: MealConfirmationDialog(
                recipe: recipe,
                targetServings: 2,
                stockStatusList: [
                  IngredientStockStatus(
                    ingredientName: 'Chicken Breast',
                    requiredAmount: 400,
                    requiredUnit: 'g',
                    pantryAmount: 2.0,
                    pantryUnit: 'kg',
                    badgeType: StockBadgeType.adequate,
                    difference: 1600,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Sign-in required'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(button.onPressed, isNull);
    });
  });
}
