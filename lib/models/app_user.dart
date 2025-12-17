// lib/models/app_user.dart

class AppUser {
  final String email;
  final String password;
  final String? fullName;
  final String? phone;

  /// Chemin local de la photo de profil (image de la galerie)
  final String? avatarPath;

  /// Budget mensuel de référence en DH
  final double? monthlyBudget;

  AppUser({
    required this.email,
    required this.password,
    this.fullName,
    this.phone,
    this.avatarPath,
    this.monthlyBudget,
  });

  // ---------- Sérialisation pour Hive (Map) ----------

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'password': password,
      'fullName': fullName,
      'phone': phone,
      'avatarPath': avatarPath,
      'monthlyBudget': monthlyBudget,
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      email: map['email'] as String? ?? '',
      password: map['password'] as String? ?? '',
      fullName: map['fullName'] as String?,
      phone: map['phone'] as String?,
      avatarPath: map['avatarPath'] as String?,
      monthlyBudget: (map['monthlyBudget'] is num)
          ? (map['monthlyBudget'] as num).toDouble()
          : null,
    );
  }
}
