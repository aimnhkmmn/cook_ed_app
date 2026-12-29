import 'package:flutter_test/flutter_test.dart';
import 'package:cook_ed_app/core/services/supabase_service.dart';
import 'package:cook_ed_app/models/pantry_item.dart';

void main() {
  final service = SupabaseService();

  setUp(() async {
    await service.signIn(email: 'chef@test.local', password: 'pw');
    // Clear any leftover mock items before each test
    final existing = await service.fetchPantryItems();
    for (final item in existing) {
      await service.deletePantryItem(item.id);
    }
  });

  tearDown(() async {
    await service.signOut();
  });

  test('rejects signed-out meal confirmation', () async {
    await service.signOut();
    final res = await service.deductPantryStock(
      recipeTitle: 'Test',
      servings: 2,
      items: [
        {'name': 'Flour', 'amount': 400.0, 'unit': 'g'},
      ],
    );
    expect(res['success'], isFalse);
    expect(res['message'].toString().toLowerCase(), contains('unauthorized'));
  });

  test('cooking 400 g from 2 kg leaves 1.6 kg', () async {
    await service.addPantryItem(PantryItem(
      id: 'flour-1',
      userId: service.currentUserId!,
      name: 'Flour',
      quantity: 2.0,
      unit: 'kg',
    ));

    final res = await service.deductPantryStock(
      recipeTitle: 'Bread',
      servings: 2,
      items: [
        {'name': 'Flour', 'amount': 400.0, 'unit': 'g'},
      ],
    );

    expect(res['success'], isTrue);
    expect(res['deducted_items_count'], 1);

    final pantry = await service.fetchPantryItems();
    final flour = pantry.firstWhere((p) => p.id == 'flour-1');
    expect(flour.quantity, closeTo(1.6, 0.001));
    expect(flour.unit, 'kg');
  });

  test('two confirmations both deduct correctly', () async {
    await service.addPantryItem(PantryItem(
      id: 'flour-2',
      userId: service.currentUserId!,
      name: 'Flour',
      quantity: 2.0,
      unit: 'kg',
    ));

    final results = await Future.wait([
      service.deductPantryStock(
        recipeTitle: 'Batch 1',
        servings: 2,
        items: [
          {'name': 'Flour', 'amount': 400.0, 'unit': 'g'},
        ],
      ),
      service.deductPantryStock(
        recipeTitle: 'Batch 2',
        servings: 2,
        items: [
          {'name': 'Flour', 'amount': 400.0, 'unit': 'g'},
        ],
      ),
    ]);

    expect(results.every((r) => r['success'] == true), isTrue);
    final pantry = await service.fetchPantryItems();
    final flour = pantry.firstWhere((p) => p.id == 'flour-2');
    expect(flour.quantity, closeTo(1.2, 0.001));
  });

  test('deducts across duplicate pantry entries with unit conversion', () async {
    await service.addPantryItem(PantryItem(
      id: 'rice-1',
      userId: service.currentUserId!,
      name: 'Rice',
      quantity: 300.0,
      unit: 'g',
    ));
    await service.addPantryItem(PantryItem(
      id: 'rice-2',
      userId: service.currentUserId!,
      name: 'Rice',
      quantity: 1.0,
      unit: 'kg',
    ));

    // Note: addPantryItem doesn't merge, so two rows exist
    final res = await service.deductPantryStock(
      recipeTitle: 'Fried Rice',
      servings: 4,
      items: [
        {'name': 'Rice', 'amount': 500.0, 'unit': 'g'},
      ],
    );

    expect(res['success'], isTrue);
    final pantry = await service.fetchPantryItems();
    final r1 = pantry.firstWhere((p) => p.id == 'rice-1');
    final r2 = pantry.firstWhere((p) => p.id == 'rice-2');
    expect(r1.quantity, closeTo(0.0, 0.001));
    expect(r2.quantity, closeTo(0.8, 0.001));
  });

  test('does not match substring inside another word (oil vs boiled rice)', () async {
    await service.addPantryItem(PantryItem(
      id: 'boiled-rice',
      userId: service.currentUserId!,
      name: 'Boiled Rice',
      quantity: 500.0,
      unit: 'g',
    ));

    final res = await service.deductPantryStock(
      recipeTitle: 'Salad',
      servings: 1,
      items: [
        {'name': 'Oil', 'amount': 30.0, 'unit': 'ml'},
      ],
    );

    expect(res['success'], isTrue);
    expect(res['deducted_items_count'], 0);
    expect(res['not_found_count'], 1);

    final pantry = await service.fetchPantryItems();
    expect(pantry.firstWhere((p) => p.id == 'boiled-rice').quantity, 500.0);
  });

  test('reports unit_mismatch without modifying incompatible pantry stock', () async {
    await service.addPantryItem(PantryItem(
      id: 'onion-1',
      userId: service.currentUserId!,
      name: 'Onion',
      quantity: 3.0,
      unit: 'pcs',
    ));

    final res = await service.deductPantryStock(
      recipeTitle: 'Soup',
      servings: 2,
      items: [
        {'name': 'Onion', 'amount': 200.0, 'unit': 'g'},
      ],
    );

    expect(res['success'], isTrue);
    expect(res['deducted_items_count'], 0);
    expect(res['unit_mismatch_count'], 1);

    final pantry = await service.fetchPantryItems();
    expect(pantry.firstWhere((p) => p.id == 'onion-1').quantity, 3.0);
  });
}
