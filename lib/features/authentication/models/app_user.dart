enum UserRole { owner, staff, customer }

class AppUser {
  final String id;
  final String fullName;
  final UserRole role;
  final bool isActive;

  const AppUser({
    required this.id,
    required this.fullName,
    required this.role,
    required this.isActive,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['user_id'] as String,
      fullName: json['full_name'] as String,
      role: UserRole.values.byName(json['role'] as String),
      isActive: json['is_active'] as bool,
    );
  }
}
