/// Aksi perubahan data yang diterima dari channel Realtime.
enum RealtimeEventAction {
  upsert,
  delete,
}

/// Payload event perubahan tabel Postgres dari Supabase Realtime.
class RealtimeTableEvent {
  const RealtimeTableEvent({
    required this.table,
    required this.action,
    required this.record,
  });

  final String table;
  final RealtimeEventAction action;
  final Map<String, dynamic> record;
}

/// Representasi anggota workspace yang sedang aktif (online) via Presence.
class OnlineMember {
  const OnlineMember({
    required this.userId,
    required this.email,
    this.pageId,
    this.onlineAt,
  });

  final String userId;
  final String email;
  final String? pageId;
  final DateTime? onlineAt;

  String get displayName {
    final idx = email.indexOf('@');
    if (idx > 0) return email.substring(0, idx);
    return email.isNotEmpty ? email : userId;
  }

  String get initials {
    final name = displayName.trim();
    if (name.isEmpty) return '?';
    return name.substring(0, 1).toUpperCase();
  }

  OnlineMember copyWith({
    String? userId,
    String? email,
    String? pageId,
    bool clearPageId = false,
    DateTime? onlineAt,
  }) {
    return OnlineMember(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      pageId: clearPageId ? null : (pageId ?? this.pageId),
      onlineAt: onlineAt ?? this.onlineAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is OnlineMember &&
            runtimeType == other.runtimeType &&
            userId == other.userId &&
            email == other.email &&
            pageId == other.pageId;
  }

  @override
  int get hashCode => Object.hash(userId, email, pageId);
}
