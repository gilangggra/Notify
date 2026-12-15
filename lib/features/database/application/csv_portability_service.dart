import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/application/formula_evaluator.dart';
import 'package:notify/features/database/domain/database_models.dart';

/// Service untuk ekspor & impor tabel database dalam format CSV (RFC 4180).
class CsvPortabilityService {
  const CsvPortabilityService(this._databaseService);

  final DatabaseService _databaseService;

  /// Mengekspor kolom dan baris database menjadi string CSV.
  String exportToCsv({
    required List<DatabaseFieldModel> fields,
    required List<DatabaseRowModel> rows,
  }) {
    if (fields.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln(fields.map((f) => _escapeCell(f.name)).join(','));

    for (final row in rows) {
      final values = fields.map((field) {
        final raw = field.type == DatabaseFieldType.formula
            ? FormulaEvaluator.evaluate(
                expression: field.formulaExpression,
                fields: fields,
                row: row,
              )
            : row.cells[field.id];
        return _escapeCell(_formatCellValue(field, raw));
      });
      buffer.writeln(values.join(','));
    }

    return buffer.toString().trimRight();
  }

  /// Mengurai string CSV (RFC 4180, mendukung tanda kutip, koma, dan baris baru dalam kutip).
  List<List<String>> parseCsv(String rawCsv) {
    final cleaned = rawCsv.replaceFirst('\uFEFF', '');
    if (cleaned.trim().isEmpty) {
      throw const FormatException('Konten CSV tidak boleh kosong.');
    }

    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentCell = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < cleaned.length; i++) {
      final ch = cleaned[i];
      if (inQuotes) {
        if (ch == '"') {
          final hasNextQuote = i + 1 < cleaned.length && cleaned[i + 1] == '"';
          if (hasNextQuote) {
            currentCell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentCell.write(ch);
        }
        continue;
      }

      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(currentCell.toString());
        currentCell.clear();
      } else if (ch == '\r' || ch == '\n') {
        if (ch == '\r' && i + 1 < cleaned.length && cleaned[i + 1] == '\n') {
          i++;
        }
        currentRow.add(currentCell.toString());
        currentCell.clear();
        if (currentRow.any((c) => c.trim().isNotEmpty)) {
          rows.add(currentRow);
        }
        currentRow = <String>[];
      } else {
        currentCell.write(ch);
      }
    }

    if (currentCell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentCell.toString());
      if (currentRow.any((c) => c.trim().isNotEmpty)) {
        rows.add(currentRow);
      }
    }

    if (rows.isEmpty || rows.first.every((h) => h.trim().isEmpty)) {
      throw const FormatException('Header CSV tidak ditemukan.');
    }
    return rows;
  }

  /// Mengimpor baris CSV ke database yang sudah ada (membuat kolom teks baru bila header belum ada).
  Future<int> importIntoDatabase({
    required String databaseId,
    required List<DatabaseFieldModel> existingFields,
    required String rawCsv,
  }) async {
    final table = parseCsv(rawCsv);
    final headers = table.first;
    final dataRows = table.skip(1).toList();

    final fieldByName = {
      for (final f in existingFields) f.name.trim().toLowerCase(): f,
    };

    final targetFields = <DatabaseFieldModel?>[];
    for (final rawHeader in headers) {
      final cleanHeader = rawHeader.trim();
      if (cleanHeader.isEmpty) {
        targetFields.add(null);
        continue;
      }
      final existing = fieldByName[cleanHeader.toLowerCase()];
      if (existing != null) {
        targetFields.add(
          existing.type == DatabaseFieldType.formula ? null : existing,
        );
      } else {
        final created = await _databaseService.addField(
          databaseId: databaseId,
          name: cleanHeader,
          type: DatabaseFieldType.text,
        );
        fieldByName[cleanHeader.toLowerCase()] = created;
        targetFields.add(created);
      }
    }

    return _insertRows(
      databaseId: databaseId,
      targetFields: targetFields,
      dataRows: dataRows,
    );
  }

  /// Membuat database baru langsung dari data CSV (dengan inferensi tipe kolom).
  Future<DatabaseModel> importAsNewDatabase({
    required String workspaceId,
    required String title,
    required String rawCsv,
  }) async {
    final table = parseCsv(rawCsv);
    final headers = table.first;
    final dataRows = table.skip(1).toList();

    final db = await _databaseService.createDatabase(
      workspaceId: workspaceId,
      title: title,
      createDefaultFields: false,
    );

    final targetFields = <DatabaseFieldModel?>[];
    var createdFirstText = false;
    for (var col = 0; col < headers.length; col++) {
      final header = headers[col].trim();
      if (header.isEmpty) {
        targetFields.add(null);
        continue;
      }
      final inferred = !createdFirstText
          ? DatabaseFieldType.text
          : _inferColumnType(col, dataRows);
      if (inferred == DatabaseFieldType.text) {
        createdFirstText = true;
      }
      final field = await _databaseService.addField(
        databaseId: db.id,
        name: header,
        type: inferred,
      );
      targetFields.add(field);
    }

    await _insertRows(
      databaseId: db.id,
      targetFields: targetFields,
      dataRows: dataRows,
    );
    return db;
  }

  Future<int> _insertRows({
    required String databaseId,
    required List<DatabaseFieldModel?> targetFields,
    required List<List<String>> dataRows,
  }) async {
    var count = 0;
    for (final rowValues in dataRows) {
      final cells = <String, Object?>{};
      for (var i = 0; i < targetFields.length && i < rowValues.length; i++) {
        final field = targetFields[i];
        if (field == null) continue;
        final parsed = _parseCellValue(field, rowValues[i]);
        if (parsed != null) {
          cells[field.id] = parsed;
        }
      }
      await _databaseService.addRow(databaseId: databaseId, cells: cells);
      count++;
    }
    return count;
  }

  DatabaseFieldType _inferColumnType(int colIndex, List<List<String>> rows) {
    final nonEmpty = <String>[];
    for (final r in rows) {
      if (colIndex < r.length) {
        final v = r[colIndex].trim();
        if (v.isNotEmpty) nonEmpty.add(v);
      }
    }
    if (nonEmpty.isEmpty) return DatabaseFieldType.text;

    final allBool = nonEmpty.every(
      (v) => v.toLowerCase() == 'true' || v.toLowerCase() == 'false',
    );
    if (allBool) return DatabaseFieldType.checkbox;

    final allNumber = nonEmpty.every((v) => num.tryParse(v) != null);
    if (allNumber) return DatabaseFieldType.number;

    return DatabaseFieldType.text;
  }

  Object? _parseCellValue(DatabaseFieldModel field, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    switch (field.type) {
      case DatabaseFieldType.checkbox:
        final lower = trimmed.toLowerCase();
        return lower == 'true' || lower == '1' || lower == 'ya' || lower == 'yes';
      case DatabaseFieldType.number:
        return num.tryParse(trimmed) ?? trimmed;
      case DatabaseFieldType.select:
        final lower = trimmed.toLowerCase();
        for (final opt in field.options) {
          if (opt.name.trim().toLowerCase() == lower || opt.id == trimmed) {
            return opt.id;
          }
        }
        return trimmed;
      case DatabaseFieldType.multiSelect:
        final parts = trimmed
            .split(';')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty);
        final resolved = <String>[];
        for (final part in parts) {
          final lower = part.toLowerCase();
          String matchedId = part;
          for (final opt in field.options) {
            if (opt.name.trim().toLowerCase() == lower || opt.id == part) {
              matchedId = opt.id;
              break;
            }
          }
          resolved.add(matchedId);
        }
        return resolved;
      case DatabaseFieldType.text:
      case DatabaseFieldType.date:
      case DatabaseFieldType.url:
      case DatabaseFieldType.relation:
      case DatabaseFieldType.formula:
        return trimmed;
    }
  }

  String _formatCellValue(DatabaseFieldModel field, Object? value) {
    if (value == null) return '';
    switch (field.type) {
      case DatabaseFieldType.checkbox:
        return value == true ? 'true' : 'false';
      case DatabaseFieldType.select:
        final id = value.toString();
        for (final opt in field.options) {
          if (opt.id == id) return opt.name;
        }
        return id;
      case DatabaseFieldType.multiSelect:
        if (value is List) {
          final names = value.map((item) {
            final id = item.toString();
            for (final opt in field.options) {
              if (opt.id == id) return opt.name;
            }
            return id;
          });
          return names.join('; ');
        }
        return value.toString();
      case DatabaseFieldType.relation:
        if (value is List) return value.join('; ');
        return value.toString();
      case DatabaseFieldType.text:
      case DatabaseFieldType.number:
      case DatabaseFieldType.date:
      case DatabaseFieldType.url:
      case DatabaseFieldType.formula:
        return value.toString();
    }
  }

  String _escapeCell(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}

final csvPortabilityServiceProvider = Provider<CsvPortabilityService>((ref) {
  return CsvPortabilityService(ref.watch(databaseServiceProvider));
});
