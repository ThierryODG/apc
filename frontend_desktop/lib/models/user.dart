class User {
  final int id;
  final String name;
  final String email;
  final String role; // 'admin', 'secretary', 'accounting'
  final String? roleName;
  final Map<String, dynamic> permissions;
  final String? phone;

  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.roleName,
    this.permissions = const {},
    this.phone,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      name: json['name'] as String,
      email: json['email'] as String,
      role: json['role'] as String,
      roleName: json['role_name'] as String?,
      permissions: json['permissions'] is Map
          ? Map<String, dynamic>.from(json['permissions'] as Map)
          : const {},
      phone: json['phone'] as String?,
    );
  }
}
