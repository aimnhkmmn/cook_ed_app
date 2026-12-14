class PantryItem {
  final String id;
  final String userId;
  final String? householdId;
  final String name;
  final String normalizedName;
  final String category;
  final double quantity;
  final String unit;
  final DateTime? expiryDate;
  final DateTime? createdAt;

  PantryItem({
    required this.id,
    required this.userId,
    this.householdId,
    required this.name,
    String? normalizedName,
    this.category = 'Other',
    required this.quantity,
    this.unit = 'pcs',
    this.expiryDate,
    this.createdAt,
  }) : normalizedName = normalizedName ?? name.trim().toLowerCase();

  /// Days from today (date-only) until [expiryDate], or null if no expiry is set.
  int? get daysUntilExpiry {
    if (expiryDate == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final exp = DateTime(expiryDate!.year, expiryDate!.month, expiryDate!.day);
    return exp.difference(today).inDays;
  }

  bool get isExpired {
    final days = daysUntilExpiry;
    return days != null && days < 0;
  }

  bool get isExpiringSoon {
    final days = daysUntilExpiry;
    return days != null && days >= 0 && days <= 3;
  }

  PantryItem copyWith({
    String? id,
    String? userId,
    String? householdId,
    bool clearHouseholdId = false,
    String? name,
    String? normalizedName,
    String? category,
    double? quantity,
    String? unit,
    DateTime? expiryDate,
    bool clearExpiryDate = false,
    DateTime? createdAt,
  }) {
    final nextName = name ?? this.name;
    return PantryItem(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      householdId: clearHouseholdId ? null : (householdId ?? this.householdId),
      name: nextName,
      normalizedName: normalizedName ??
          (name != null ? nextName.trim().toLowerCase() : this.normalizedName),
      category: category ?? this.category,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  static String? _formatDateOnly(DateTime? date) {
    if (date == null) return null;
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'id': id,
      'user_id': userId,
      'name': name,
      'normalized_name': normalizedName,
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'expiry_date': _formatDateOnly(expiryDate),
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
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'expiry_date': _formatDateOnly(expiryDate),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (householdId != null && householdId!.isNotEmpty) {
      map['household_id'] = householdId;
    }
    return map;
  }

  factory PantryItem.fromMap(Map<String, dynamic> map) {
    return PantryItem(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      householdId: map['household_id']?.toString(),
      name: map['name']?.toString() ?? '',
      normalizedName: map['normalized_name']?.toString() ?? '',
      category: map['category']?.toString() ?? 'Other',
      quantity: (map['quantity'] is num) ? (map['quantity'] as num).toDouble() : 0.0,
      unit: map['unit']?.toString() ?? 'pcs',
      expiryDate: map['expiry_date'] != null
          ? DateTime.tryParse(map['expiry_date'].toString())
          : null,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
    );
  }
}
