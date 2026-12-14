import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';
import '../../models/recipe.dart';
import '../../models/receipt_item.dart';
import '../../models/pantry_item.dart';
import '../../models/stock_status.dart';

/// A failure in the video-to-recipe pipeline with a message that is safe to show to the user.
class IngestException implements Exception {
  final String message;

  /// Machine-readable reason from the backend (e.g. `private_video`, `no_recipe`), if known.
  final String? code;

  IngestException(this.message, {this.code});

  @override
  String toString() => message;
}

/// Called with a value from 0.0 to 1.0 and a human-readable status line.
typedef IngestProgressCallback = void Function(double progress, String message);

class ApiService {
  ApiService({http.Client? client, Duration? pollInterval})
      : _client = client ?? http.Client(),
        _pollInterval = pollInterval ?? const Duration(milliseconds: 1200);

  final http.Client _client;
  final Duration _pollInterval;

  /// Longest we wait for one video (download + transcription + AI) before giving up.
  static const Duration ingestTimeout = Duration(minutes: 10);

  String _baseUrl = AppConstants.defaultBackendUrl;

  String get baseUrl => _baseUrl;
  set baseUrl(String url) {
    _baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  // --- Video Recipe Ingestion ---
  /// Reads a TikTok / Instagram Reel / YouTube Short link and returns a draft recipe.
  /// Throws [IngestException] with a readable message on any failure.
  Future<Recipe> ingestVideo(String url, {IngestProgressCallback? onProgress}) async {
    final jobId = await _startJob(
      () => _client
          .post(
            Uri.parse('$_baseUrl/api/recipe/jobs'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'url': url}),
          )
          .timeout(const Duration(seconds: 30)),
    );
    return _pollJob(jobId, onProgress);
  }

  /// Uploads a video file (from the gallery or files) and returns a draft recipe.
  /// Pass [path] on mobile/desktop, or [bytes] on web.
  Future<Recipe> ingestVideoFile({
    String? path,
    Uint8List? bytes,
    required String filename,
    IngestProgressCallback? onProgress,
  }) async {
    if (path == null && bytes == null) {
      throw IngestException('No video file was selected.');
    }
    final jobId = await _startJob(() async {
      final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl/api/recipe/jobs/upload'));
      request.files.add(
        bytes != null
            ? http.MultipartFile.fromBytes('file', bytes, filename: filename)
            : await http.MultipartFile.fromPath('file', path!, filename: filename),
      );
      onProgress?.call(0.03, 'Uploading video...');
      final streamed = await _client.send(request).timeout(ingestTimeout);
      return http.Response.fromStream(streamed);
    });
    return _pollJob(jobId, onProgress);
  }

  Future<String> _startJob(Future<http.Response> Function() send) async {
    final http.Response response;
    try {
      response = await send();
    } on TimeoutException {
      throw IngestException('The Cook-Ed server took too long to respond. Check your connection and try again.');
    } catch (e) {
      debugPrint('[ApiService] Could not reach backend: $e');
      throw IngestException(
        'Cannot reach the Cook-Ed server at $_baseUrl. Make sure the backend is running '
        'and the Backend URL in Settings is correct.',
      );
    }
    if (response.statusCode != 200) {
      throw IngestException(_errorDetail(response, 'Could not start reading the video.'));
    }
    final jobId = (jsonDecode(response.body) as Map<String, dynamic>)['job_id']?.toString();
    if (jobId == null || jobId.isEmpty) {
      throw IngestException('The server returned an unexpected response. Please try again.');
    }
    return jobId;
  }

  Future<Recipe> _pollJob(String jobId, IngestProgressCallback? onProgress) async {
    final deadline = DateTime.now().add(ingestTimeout);
    var consecutiveFailures = 0;

    while (DateTime.now().isBefore(deadline)) {
      await Future.delayed(_pollInterval);

      final http.Response response;
      try {
        response = await _client
            .get(Uri.parse('$_baseUrl/api/recipe/jobs/$jobId'))
            .timeout(const Duration(seconds: 15));
        consecutiveFailures = 0;
      } catch (e) {
        // A dropped poll is not fatal: the job keeps running on the server.
        consecutiveFailures++;
        debugPrint('[ApiService] Poll failed ($consecutiveFailures): $e');
        if (consecutiveFailures >= 5) {
          throw IngestException('Lost connection to the Cook-Ed server while reading the video. Please try again.');
        }
        continue;
      }

      if (response.statusCode != 200) {
        throw IngestException(_errorDetail(response, 'Lost track of the video job. Please try again.'));
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final state = data['state']?.toString();
      if (state == 'done') {
        final recipeMap = data['recipe'];
        if (recipeMap is! Map) {
          throw IngestException('The server finished but returned no recipe. Please try again.');
        }
        onProgress?.call(1.0, 'Recipe ready!');
        return Recipe.fromMap(Map<String, dynamic>.from(recipeMap));
      }
      if (state == 'error') {
        throw IngestException(
          data['error']?.toString() ?? 'The video could not be turned into a recipe.',
          code: data['error_code']?.toString(),
        );
      }
      final progress = (data['progress'] is num) ? (data['progress'] as num).toDouble() : 0.0;
      onProgress?.call(progress.clamp(0.0, 0.99).toDouble(), data['message']?.toString() ?? 'Working...');
    }

    throw IngestException('Reading this video is taking too long. Try a shorter video.');
  }

  String _errorDetail(http.Response response, String fallback) {
    try {
      final body = jsonDecode(response.body);
      final detail = body is Map ? body['detail'] : null;
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) return 'That request was not valid. Check the link and try again.';
    } catch (_) {}
    return fallback;
  }

  // --- Receipt OCR Scanning ---
  Future<List<ReceiptScannedItem>> scanReceipt({
    required Uint8List imageBytes,
    String filename = 'receipt.jpg',
  }) async {
    final endpoint = Uri.parse('$_baseUrl/api/receipt/scan');
    try {
      final request = http.MultipartRequest('POST', endpoint);
      request.files.add(
        http.MultipartFile.fromBytes('file', imageBytes, filename: filename),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 35),
      );
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List rawItems = data['items'] ?? [];
        return rawItems
            .map((item) => ReceiptScannedItem.fromMap(item))
            .toList();
      } else {
        throw Exception('Receipt OCR failed with code: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint(
        '[ApiService] Backend receipt OCR failed: $e. Using simulated receipt items.',
      );
      return _generateSimulatedReceiptItems();
    }
  }

  // --- Clientside & Serverside Portion Scaling & Stock Checking ---
  List<IngredientStockStatus> checkStock({
    required Recipe recipe,
    required int targetServings,
    required List<PantryItem> pantryItems,
  }) {
    final scaleFactor =
        targetServings /
        (recipe.defaultServings > 0 ? recipe.defaultServings : 2);
    final List<IngredientStockStatus> results = [];

    // Map pantry for fast case-insensitive lookup
    final Map<String, PantryItem> pantryMap = {};
    for (final p in pantryItems) {
      pantryMap[p.normalizedName] = p;
    }

    for (final ing in recipe.ingredients) {
      final scaledAmount = double.parse(
        (ing.amount * scaleFactor).toStringAsFixed(1),
      );
      final normName = ing.name.toLowerCase().trim();

      // Find matching item
      PantryItem? match;
      if (pantryMap.containsKey(normName)) {
        match = pantryMap[normName];
      } else {
        for (final entry in pantryMap.entries) {
          if (entry.key.contains(normName) || normName.contains(entry.key)) {
            match = entry.value;
            break;
          }
        }
      }

      if (match == null) {
        // Missing entirely \u00d7
        results.add(
          IngredientStockStatus(
            ingredientName: ing.name,
            requiredAmount: scaledAmount,
            requiredUnit: ing.unit,
            pantryAmount: 0.0,
            pantryUnit: ing.unit,
            badgeType: StockBadgeType.missing,
            difference: -scaledAmount,
          ),
        );
      } else {
        final pQty = match.quantity;
        final diff = double.parse((pQty - scaledAmount).toStringAsFixed(1));

        StockBadgeType badge;
        if (pQty >= scaledAmount) {
          badge = StockBadgeType.adequate; // \u2713
        } else if (pQty > 0) {
          badge = StockBadgeType.insufficient; // !
        } else {
          badge = StockBadgeType.missing; // \u00d7
        }

        results.add(
          IngredientStockStatus(
            ingredientName: ing.name,
            requiredAmount: scaledAmount,
            requiredUnit: ing.unit,
            pantryAmount: pQty,
            pantryUnit: match.unit,
            badgeType: badge,
            difference: diff,
          ),
        );
      }
    }

    return results;
  }

  List<ReceiptScannedItem> _generateSimulatedReceiptItems() {
    return [
      ReceiptScannedItem(
        name: 'Chicken Breast Fillet',
        quantity: 600.0,
        unit: 'g',
        category: 'Meat & Seafood',
        estimatedPrice: 12.90,
      ),
      ReceiptScannedItem(
        name: 'Fresh Garlic Bulb',
        quantity: 5.0,
        unit: 'cloves',
        category: 'Produce',
        estimatedPrice: 2.50,
      ),
      ReceiptScannedItem(
        name: 'Yellow Onions (Net)',
        quantity: 3.0,
        unit: 'pcs',
        category: 'Produce',
        estimatedPrice: 3.20,
      ),
      ReceiptScannedItem(
        name: 'Extra Virgin Olive Oil 500ml',
        quantity: 500.0,
        unit: 'ml',
        category: 'Pantry & Dry Goods',
        estimatedPrice: 22.00,
      ),
      ReceiptScannedItem(
        name: 'Farm Fresh Eggs (10s)',
        quantity: 10.0,
        unit: 'pcs',
        category: 'Dairy & Eggs',
        estimatedPrice: 7.50,
      ),
    ];
  }
}
