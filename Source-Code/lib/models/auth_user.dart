enum UserRole {
  admin,
  security,
  resident;

  static UserRole parse(Object? value) {
    return switch (value) {
      'admin' => UserRole.admin,
      'security' => UserRole.security,
      'resident' => UserRole.resident,
      _ => throw FormatException('Unknown Visora user role: $value'),
    };
  }

  String get displayName => switch (this) {
        UserRole.admin => 'Admin',
        UserRole.security => 'Security Guard',
        UserRole.resident => 'Resident',
      };
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.unit = '',
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String unit;

  factory AuthUser.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The server returned an invalid user.');
    }
    final Object? rawId = value['_id'] ?? value['id'];
    final Object? rawName = value['name'];
    final Object? rawEmail = value['email'];
    final Object? rawUnit = value['unit'];
    if (rawId is! String ||
        rawName is! String ||
        rawEmail is! String ||
        (rawUnit != null && rawUnit is! String)) {
      throw const FormatException('The server returned incomplete user data.');
    }
    return AuthUser(
      id: rawId,
      name: rawName,
      email: rawEmail,
      role: UserRole.parse(value['role']),
      unit: rawUnit as String? ?? '',
    );
  }
}
