// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import 'recipe_detail_screen.dart';

class SavedRecipesScreen extends StatelessWidget {
  const SavedRecipesScreen({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    String recipeId,
    String title,
  ) async {
    final provider = context.read<AppProvider>();
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete recipe?'),
        content: Text('"$title" will be removed from your saved recipes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final error = await provider.deleteRecipe(recipeId);
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? 'Recipe deleted')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final recipes = provider.filteredSavedRecipes;
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Recipes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => provider.refreshRecipes(),
          ),
        ],
      ),
      body: Column(
        children: [
          // All / Favorites Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All (${provider.savedRecipes.length})'),
                  selected: !provider.onlyFavoritesFilter,
                  onSelected: (_) => provider.setOnlyFavoritesFilter(false),
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  avatar: Icon(
                    Icons.favorite_rounded,
                    size: 16,
                    color: provider.onlyFavoritesFilter
                        ? Colors.white
                        : AppTheme.chili,
                  ),
                  label: Text('Favorites (${provider.favoriteRecipesCount})'),
                  selected: provider.onlyFavoritesFilter,
                  onSelected: (_) => provider.setOnlyFavoritesFilter(true),
                ),
              ],
            ),
          ),

          Expanded(
            child: recipes.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          provider.onlyFavoritesFilter
                              ? Icons.favorite_border_rounded
                              : Icons.menu_book_outlined,
                          size: 64,
                          color: mutedColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          provider.onlyFavoritesFilter
                              ? 'No favorite recipes yet!'
                              : 'No saved recipes yet!',
                          style: TextStyle(color: mutedColor, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          provider.onlyFavoritesFilter
                              ? 'Tap the heart icon on any recipe to add it here.'
                              : 'Ingest a TikTok, Reels, or Shorts link and tap Save.',
                          style: TextStyle(
                            color: mutedColor.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    itemCount: recipes.length,
                    itemBuilder: (context, index) {
                      final recipe = recipes[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            provider.setCurrentRecipe(recipe);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    RecipeDetailScreen(recipe: recipe),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.accentOrange
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        recipe.sourcePlatform,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.accentOrange,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Icon(Icons.people_alt_outlined,
                                        size: 14, color: mutedColor),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${recipe.defaultServings} Pax',
                                      style: TextStyle(
                                          fontSize: 12, color: mutedColor),
                                    ),
                                    const SizedBox(width: 10),
                                    Icon(Icons.timer_outlined,
                                        size: 14, color: mutedColor),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${recipe.prepTimeMinutes + recipe.cookTimeMinutes}m',
                                      style: TextStyle(
                                          fontSize: 12, color: mutedColor),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      tooltip: recipe.isFavorite
                                          ? 'Remove from Favorites'
                                          : 'Add to Favorites',
                                      icon: Icon(
                                        recipe.isFavorite
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: recipe.isFavorite
                                            ? AppTheme.chili
                                            : mutedColor,
                                        size: 22,
                                      ),
                                      onPressed: () =>
                                          provider.toggleFavoriteRecipe(recipe),
                                    ),
                                    PopupMenuButton<String>(
                                      padding: EdgeInsets.zero,
                                      icon: Icon(Icons.more_vert_rounded,
                                          size: 20, color: mutedColor),
                                      onSelected: (val) async {
                                        if (val == 'delete') {
                                          await provider
                                              .deleteRecipe(recipe.id);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline_rounded,
                                                  color: Colors.red, size: 18),
                                              SizedBox(width: 8),
                                              Text('Remove',
                                                  style: TextStyle(
                                                      color: Colors.red)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  recipe.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${recipe.ingredients.length} ingredients • ${recipe.instructions.length} steps',
                                  style: TextStyle(
                                      fontSize: 13, color: mutedColor),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}