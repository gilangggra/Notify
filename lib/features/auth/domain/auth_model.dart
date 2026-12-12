import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Model data pengguna terautentikasi di Notify.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    this.displayName,
  });

  final String id;
  final String email;
  final String? displayName;

  factory AppUser.fromSupabase(sb.User user) {
    final metadata = user.userMetadata;
    final name = metadata?['display_name'] as String? ??
        metadata?['full_name'] as String?;

    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: name,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUser &&
        other.id == id &&
        other.email == email &&
        other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(id, email, displayName);
}
