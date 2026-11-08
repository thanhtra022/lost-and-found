class UserModel {
  final int id;
  final String email;
  final String fullName;
  final String? phone;
  final String? userCode;
  final String role;
  final String? department;
  final String? avatarUrl;
  final int reputationScore;
  final bool isVerified;
  final bool isActive;

  const UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    this.userCode,
    required this.role,
    this.department,
    this.avatarUrl,
    this.reputationScore = 0,
    required this.isVerified,
    required this.isActive,
  });

  UserModel copyWith({
    int? id,
    String? email,
    String? fullName,
    String? phone,
    String? userCode,
    String? role,
    String? department,
    String? avatarUrl,
    int? reputationScore,
    bool? isVerified,
    bool? isActive,
  }) {
    return UserModel(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      userCode: userCode ?? this.userCode,
      role: role ?? this.role,
      department: department ?? this.department,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      reputationScore: reputationScore ?? this.reputationScore,
      isVerified: isVerified ?? this.isVerified,
      isActive: isActive ?? this.isActive,
    );
  }

  bool get isAdmin => role == 'admin';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as int,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      phone: json['phone'] as String?,
      userCode: json['user_code'] as String?,
      role: json['role'] as String? ?? 'student',
      department: json['department'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      reputationScore: json['reputation_score'] as int? ?? 0,
      isVerified: json['is_verified'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'phone': phone,
      'user_code': userCode,
      'role': role,
      'department': department,
      'avatar_url': avatarUrl,
      'reputation_score': reputationScore,
      'is_verified': isVerified,
      'is_active': isActive,
    };
  }
}
