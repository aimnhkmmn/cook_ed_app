class Household {
  final String id;
  final String name;
  final String inviteCode;
  final String createdBy;
  final DateTime? createdAt;

  Household({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.createdBy,
    this.createdAt,
  });

  factory Household.fromMap(Map<String, dynamic> map) {
    return Household(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'My Household',
      inviteCode: map['invite_code']?.toString() ?? '',
      createdBy: map['created_by']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
    );
  }
}

class HouseholdMember {
  final String householdId;
  final String userId;
  final String role;
  final String? email;
  final String? fullName;

  HouseholdMember({
    required this.householdId,
    required this.userId,
    this.role = 'member',
    this.email,
    this.fullName,
  });

  factory HouseholdMember.fromMap(Map<String, dynamic> map) {
    final profile = map['profiles'] is Map
        ? Map<String, dynamic>.from(map['profiles'])
        : null;
    return HouseholdMember(
      householdId: map['household_id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      role: map['role']?.toString() ?? 'member',
      email: profile?['email']?.toString() ?? map['email']?.toString(),
      fullName: profile?['full_name']?.toString() ?? map['full_name']?.toString(),
    );
  }
}
