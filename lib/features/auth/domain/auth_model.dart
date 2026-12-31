import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Model data pengguna terautentikasi di Notify.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String email;
  final String? displayName;
  final String? avatarUrl;

  factory AppUser.fromSupabase(sb.User user) {
    final metadata = user.userMetadata;
    final name = metadata?['display_name'] as String? ??
        metadata?['full_name'] as String? ??
        metadata?['name'] as String?;
    final rawAvatar = metadata?['avatar_url'] as String? ??
        metadata?['picture'] as String?;
    final avatar =
        rawAvatar != null && rawAvatar.trim().isNotEmpty ? rawAvatar.trim() : null;

    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: name,
      avatarUrl: avatar,
    );
  }

  AppUser copyWith({
    String? id,
    String? email,
    String? displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUser &&
        other.id == id &&
        other.email == email &&
        other.displayName == displayName &&
        other.avatarUrl == avatarUrl;
  }

  @override
  int get hashCode => Object.hash(id, email, displayName, avatarUrl);
}
