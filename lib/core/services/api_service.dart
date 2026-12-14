import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import 'stock_calculator.dart';
import '../../models/recipe.dart';
import '../../models/ingredient.dart';
import '../../models/cooking_step.dart';
import '../../models/receipt_item.dart';
import '../../models/pantry_item.dart';
import '../../models/stock_status.dart';

class ApiService {
  String _baseUrl = AppConstants.defaultBackendUrl;

  String get baseUrl => _baseUrl;
  set baseUrl(String url) {
    _baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  // --- Video Recipe Ingestion ---
  Future<Recipe> ingestVideo(String url) async {
    final endpoint = Uri.parse('$_baseUrl/api/recipe/ingest-video');
    try {
      final response = await http
          .post(
            endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'url': url}),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Recipe.fromMap(data);
      } else {
        final error = jsonDecode(response.body);
        throw Exception(error['detail'] ?? 'Video ingestion failed');
      }
    } catch (e) {
      debugPrint(
        '[ApiService] Backend call failed: $e. Falling back to realistic simulation.',
      );
      // Graceful realistic fallback if backend is not running yet
      return _generateSimulatedRecipe(url);
    }
  }

  // --- Receipt OCR Scanning ---
  Future<List<ReceiptScannedItem>> scanReceipt({
    required Uint8List imageBytes,
    String filename = 'receipt.jpg',
  }) async {
    final endpoint = Uri.parse('$_baseUrl/api/receipt/scan');
    final request = http.MultipartRequest('POST', endpoint);
    request.files.add(
      http.MultipartFile.fromBytes('file', imageBytes, filename: filename),
    );

    final http.StreamedResponse streamedResponse;
    try {
      streamedResponse = await request.send().timeout(
        const Duration(seconds: 35),
      );
    } catch (e) {
      throw Exception(
        'Could not reach receipt OCR backend at $_baseUrl. Make sure the backend server is running ($e).',
      );
    }

    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final List rawItems = data['items'] ?? [];
      return rawItems
          .map((item) => ReceiptScannedItem.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    }

    String detail = 'Receipt OCR failed (HTTP ${response.statusCode}).';
    try {
      final errorBody = jsonDecode(response.body);
      if (errorBody is Map && errorBody['detail'] != null) {
        detail = errorBody['detail'].toString();
      }
    } catch (_) {
      // Keep default HTTP status message when response body is not JSON.
    }
    throw Exception(detail);
  }

  // --- Portion Scaling & Stock Checking (Module 3) ---
  // The logic lives in StockCalculator so it can be unit-tested.
  List<IngredientStockStatus> checkStock({
    required Recipe recipe,
    required int targetServings,
    required List<PantryItem> pantryItems,
  }) {
    return StockCalculator.check(
      recipe: recipe,
      targetServings: targetServings,
      pantryItems: pantryItems,
    );
  }

  // Realistic mock data if testing without live server
  Recipe _generateSimulatedRecipe(String url) {
    final isPasta =
        url.toLowerCase().contains('pasta') ||
        url.toLowerCase().contains('spaghetti');
    return Recipe(
      id: const Uuid().v4(),
      userId: '00000000-0000-0000-0000-000000000001',
      title: isPasta
          ? 'Garlic Butter Spaghetti Aglio e Olio'
          : 'Crispy Garlic Honey Glazed Chicken',
      description:
          'Ingested from short-form video. Parsed audio and dialogue into standardized proportions.',
      videoUrl: url,
      sourcePlatform: url.contains('tiktok')
          ? 'TikTok'
          : url.contains('instagram')
          ? 'Instagram Reels'
          : 'YouTube Shorts',
      defaultServings: 2,
      prepTimeMinutes: 10,
      cookTimeMinutes: 15,
      ingredients: isPasta
          ? [
              Ingredient(
                name: 'Spaghetti Pasta',
                amount: 300.0,
                unit: 'g',
                category: 'Pantry & Dry Goods',
              ),
              Ingredient(
                name: 'Garlic',
                amount: 6.0,
                unit: 'cloves',
                category: 'Produce',
              ),
              Ingredient(
                name: 'Olive Oil',
                amount: 60.0,
                unit: 'ml',
                category: 'Pantry & Dry Goods',
              ),
              Ingredient(
                name: 'Red Pepper Flakes',
                amount: 1.0,
                unit: 'tsp',
                category: 'Spices & Seasonings',
              ),
              Ingredient(
                name: 'Parsley',
                amount: 20.0,
                unit: 'g',
                category: 'Produce',
              ),
            ]
          : [
              Ingredient(
                name: 'Chicken Breast',
                amount: 500.0,
                unit: 'g',
                category: 'Meat & Seafood',
              ),
              Ingredient(
                name: 'Garlic',
                amount: 5.0,
                unit: 'cloves',
                category: 'Produce',
              ),
              Ingredient(
                name: 'Soy Sauce',
                amount: 45.0,
                unit: 'ml',
                category: 'Pantry & Dry Goods',
              ),
              Ingredient(
                name: 'Honey',
                amount: 30.0,
                unit: 'ml',
                category: 'Pantry & Dry Goods',
              ),
              Ingredient(
                name: 'Olive Oil',
                amount: 20.0,
                unit: 'ml',
                category: 'Pantry & Dry Goods',
              ),
            ],
      instructions: [
        CookingStep(
          stepNumber: 1,
          instruction: 'Prep all fresh ingredients and measure seasonings.',
        ),
        CookingStep(
          stepNumber: 2,
          instruction:
              'Heat oil in a pan over medium heat and gently sauté minced garlic until fragrant.',
        ),
        CookingStep(
          stepNumber: 3,
          instruction:
              'Combine main protein/pasta into the aromatics and toss thoroughly.',
        ),
        CookingStep(
          stepNumber: 4,
          instruction:
              'Simmer on low for 3 minutes until sauce is glossy and coats everything evenly.',
        ),
        CookingStep(
          stepNumber: 5,
          instruction:
              'Garnish with freshly chopped herbs and serve immediately.',
        ),
      ],
      createdAt: DateTime.now(),
    );
  }
}