import 'package:flutter_test/flutter_test.dart';
import 'package:cook_ed_app/models/cooking_step.dart';
import 'package:cook_ed_app/models/ingredient.dart';
import 'package:cook_ed_app/models/recipe.dart';

void main() {
  Recipe sample() => Recipe(
        id: 'r1',
        userId: 'u1',
        title: 'Garlic Noodles',
        defaultServings: 2,
        ingredients: [Ingredient(name: 'Garlic', amount: 4, unit: 'cloves', category: 'Produce')],
        instructions: [CookingStep(stepNumber: 1, instruction: 'Fry garlic.')],
      );

  test('Recipe.fromMap keeps the id the backend generated', () {
    final r = Recipe.fromMap({
      'id': '0b1c2d3e-0000-4000-8000-000000000000',
      'title': 'X',
      'ingredients': [
        {'name': 'Egg', 'amount': 2, 'unit': 'pcs'}
      ],
      'instructions': [
        {'step_number': 1, 'instruction': 'Boil'}
      ],
    });
    expect(r.id, '0b1c2d3e-0000-4000-8000-000000000000');
    expect(r.ingredients.single.name, 'Egg');
  });

  test('copyWith changes only the given fields', () {
    final edited = sample().copyWith(title: 'Better Noodles', defaultServings: 4);
    expect(edited.title, 'Better Noodles');
    expect(edited.defaultServings, 4);
    expect(edited.id, 'r1');
    expect(edited.ingredients.single.name, 'Garlic');
  });

  test('toMap/fromMap round trip keeps ingredients and steps', () {
    final copy = Recipe.fromMap(sample().toMap());
    expect(copy.title, 'Garlic Noodles');
    expect(copy.ingredients.single.amount, 4);
    expect(copy.instructions.single.instruction, 'Fry garlic.');
  });
}
