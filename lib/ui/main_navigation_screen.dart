// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_provider.dart';
import 'pantry/grocery_list_screen.dart';
import 'pantry/pantry_screen.dart';
import 'recipe/video_ingest_screen.dart';
import 'recipe/saved_recipes_screen.dart';
import 'settings/settings_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    PantryScreen(),
    GroceryListScreen(),
    VideoIngestScreen(),
    SavedRecipesScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final uncheckedGrocery =
        context.select<AppProvider, int>((p) => p.uncheckedGroceryCount);

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        indicatorColor: AppTheme.primaryGreen.withValues(alpha: 0.25),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.kitchen_outlined),
            selectedIcon:
                Icon(Icons.kitchen_rounded, color: AppTheme.primaryGreen),
            label: 'Pantry',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: uncheckedGrocery > 0,
              label: Text('$uncheckedGrocery'),
              child: const Icon(Icons.shopping_cart_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: uncheckedGrocery > 0,
              label: Text('$uncheckedGrocery'),
              child: const Icon(Icons.shopping_cart_rounded,
                  color: AppTheme.primaryGreen),
            ),
            label: 'Grocery',
          ),
          const NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            selectedIcon:
                Icon(Icons.video_library_rounded, color: AppTheme.primaryGreen),
            label: 'Ingest',
          ),
          const NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon:
                Icon(Icons.menu_book_rounded, color: AppTheme.primaryGreen),
            label: 'Recipes',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon:
                Icon(Icons.tune_rounded, color: AppTheme.primaryGreen),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
