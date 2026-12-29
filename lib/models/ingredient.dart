class Ingredient {
  final String name;
  final double amount;
  final String unit;
  final String category;
  final String? mappedPantryId;
  final String? mappedPantryName;

  Ingredient({
    required this.name,
    required this.amount,
    required this.unit,
    this.category = 'Other',
    this.mappedPantryId,
    this.mappedPantryName,
  });

  bool get hasManualMapping =>
      mappedPantryId != null && mappedPantryId!.trim().isNotEmpty;

  Ingredient copyWith({
    String? name,
    double? amount,
    String? unit,
    String? category,
    String? mappedPantryId,
    String? mappedPantryName,
    bool clearMapping = false,
  }) {
    return Ingredient(
      name: name ?? this.name,
      amount: amount ?? this.amount,
      unit: unit ?? this.unit,
      category: category ?? this.category,
      mappedPantryId:
          clearMapping ? null : (mappedPantryId ?? this.mappedPantryId),
      mappedPantryName:
          clearMapping ? null : (mappedPantryName ?? this.mappedPantryName),
    );
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'name': name,
      'amount': amount,
      'unit': unit,
      'category': category,
    };
    if (mappedPantryId != null && mappedPantryId!.isNotEmpty) {
      map['mapped_pantry_id'] = mappedPantryId;
    }
    if (mappedPantryName != null && mappedPantryName!.isNotEmpty) {
      map['mapped_pantry_name'] = mappedPantryName;
    }
    return map;
  }

  factory Ingredient.fromMap(Map<String, dynamic> map) {
    return Ingredient(
      name: map['name']?.toString() ?? '',
      amount: (map['amount'] is num) ? (map['amount'] as num).toDouble() : 1.0,
      unit: map['unit']?.toString() ?? 'pcs',
      category: map['category']?.toString() ?? 'Other',
      mappedPantryId: map['mapped_pantry_id']?.toString(),
      mappedPantryName: map['mapped_pantry_name']?.toString(),
    );
  }
}
