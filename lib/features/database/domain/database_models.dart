/// Jenis tampilan untuk sebuah database.
enum DatabaseViewType {
  table,
  board,
  calendar,
}

/// Kriteria filter aktif pada tampilan database.
class DatabaseFilter {
  const DatabaseFilter({
    required this.fieldId,
    required this.value,
  });

  final String fieldId;

  /// Nilai filter (String kata kunci/opsi ID atau bool untuk checkbox).
  final Object value;
}

/// Kriteria pengurutan aktif pada tampilan database.
class DatabaseSort {
  const DatabaseSort({
    required this.fieldId,
    this.ascending = true,
  });

  final String fieldId;
  final bool ascending;
}

/// Kelompok kartu pada Kanban Board berdasarkan satu opsi [SelectOption].
class BoardGroup {
  const BoardGroup({
    required this.option,
    required this.rows,
  });

  /// `null` menandakan baris yang belum memiliki status/kategori.
  final SelectOption? option;
  final List<DatabaseRowModel> rows;
}

/// Mengonversi kode warna hex `#RRGGBB` menjadi ARGB int untuk UI.
int parseHexColorValue(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  if (cleaned.length == 6) {
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    if (parsed != null) return parsed;
  }
  return 0xFF64748B;
}

/// Tipe kolom/properti yang didukung pada database dinamis Notify.
enum DatabaseFieldType {
  text('text'),
  number('number'),
  checkbox('checkbox'),
  date('date'),
  url('url'),
  select('select'),
  multiSelect('multi_select'),
  relation('relation'),
  formula('formula');

  const DatabaseFieldType(this.value);

  final String value;

  static DatabaseFieldType fromValue(String raw) {
    for (final type in DatabaseFieldType.values) {
      if (type.value == raw) return type;
    }
    return DatabaseFieldType.text;
  }
}

/// Opsi pilihan untuk kolom bertipe [DatabaseFieldType.select] / [DatabaseFieldType.multiSelect].
class SelectOption {
  const SelectOption({
    required this.id,
    required this.name,
    required this.colorHex,
  });

  final String id;
  final String name;
  final String colorHex;

  factory SelectOption.fromJson(Map<String, dynamic> json) {
    return SelectOption(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      colorHex: json['color'] as String? ?? '#64748B',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': colorHex,
      };
}

/// Metadata sebuah database (kumpulan kolom + baris).
class DatabaseModel {
  const DatabaseModel({
    required this.id,
    required this.workspaceId,
    this.pageId,
    required this.title,
    this.icon,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
  });

  final String id;
  final String workspaceId;
  final String? pageId;
  final String title;
  final String? icon;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;
}

/// Definisi satu kolom/properti pada database.
class DatabaseFieldModel {
  const DatabaseFieldModel({
    required this.id,
    required this.databaseId,
    required this.name,
    required this.type,
    this.options = const [],
    this.position = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
  });

  final String id;
  final String databaseId;
  final String name;
  final DatabaseFieldType type;
  final List<SelectOption> options;
  final int position;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;

  /// ID database target jika kolom bertipe [DatabaseFieldType.relation].
  String? get relationTargetDatabaseId {
    if (type != DatabaseFieldType.relation || options.isEmpty) return null;
    final id = options.first.name.trim();
    return id.isEmpty ? null : id;
  }

  /// Ekspresi formula jika kolom bertipe [DatabaseFieldType.formula].
  String get formulaExpression {
    if (type != DatabaseFieldType.formula || options.isEmpty) return '';
    return options.first.name;
  }
}

/// Satu baris data pada database; [cells] memetakan `fieldId` -> nilai.
class DatabaseRowModel {
  const DatabaseRowModel({
    required this.id,
    required this.databaseId,
    this.cells = const {},
    this.position = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
  });

  final String id;
  final String databaseId;
  final Map<String, Object?> cells;
  final int position;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;
}
