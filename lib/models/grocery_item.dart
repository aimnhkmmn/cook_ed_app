class GroceryItem {
  final String id;
  final String userId;
  final String? householdId;
  final String name;
  final String normalizedName;
  final double quantity;
  final String unit;
  final String category;
  final bool isChecked;
  final String? sourceRecipeTitle;
  final DateTime? createdAt;

  GroceryItem({
    required this.id,
    required this.userId,
    this.householdId,
    required this.name,
    String? normalizedName,
    required this.quantity,
    this.unit = 'pcs',
    this.category = 'Other',
    this.isChecked = false,
    this.sourceRecipeTitle,
    this.createdAt,
  }) : normalizedName = normalizedName ?? name.trim().toLowerCase();

  GroceryItem copyWith({
    String? id,
    String? userId,
    String? householdId,
    String? name,
    String? normalizedName,
    double? quantity,
    String? unit,
    String? category,
    bool? isChecked,
    String? sourceRecipeTitle,
    DateTime? createdAt,
  }) {
    final nextName = name ?? this.name;
    return GroceryItem(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      householdId: householdId ?? this.householdId,
      name: nextName,
      normalizedName: normalizedName ??
          (name != null ? nextName.trim().toLowerCase() : this.normalizedName),
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      category: category ?? this.category,
      isChecked: isChecked ?? this.isChecked,
      sourceRecipeTitle: sourceRecipeTitle ?? this.sourceRecipeTitle,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'id': id,
      'user_id': userId,
      'name': name,
      'normalized_name': normalizedName,
      'quantity': quantity,
      'unit': unit,
      'category': category,
      'is_checked': isChecked,
      'source_recipe_title': sourceRecipeTitle,
    };
    if (householdId != null && householdId!.isNotEmpty) {
      map['household_id'] = householdId;
    }
    return map;
  }

  Map<String, dynamic> toUpdateMap() {
    final map = <String, dynamic>{
      'name': name,
      'normalized_name': normalizedName,
      'quantity': quantity,
      'unit': unit,
      'category': category,
      'is_checked': isChecked,
      'source_recipe_title': sourceRecipeTitle,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (householdId != null && householdId!.isNotEmpty) {
      map['household_id'] = householdId;
    }
    return map;
  }

  factory GroceryItem.fromMap(Map<String, dynamic> map) {
    return GroceryItem(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      householdId: map['household_id']?.toString(),
      name: map['name']?.toString() ?? '',
      normalizedName: map['normalized_name']?.toString() ?? '',
      quantity:
          (map['quantity'] is num) ? (map['quantity'] as num).toDouble() : 1.0,
      unit: map['unit']?.toString() ?? 'pcs',
      category: map['category']?.toString() ?? 'Other',
      isChecked: map['is_checked'] == true,
      sourceRecipeTitle: map['source_recipe_title']?.toString(),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
    );
  }
}
