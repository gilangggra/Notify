import 'package:notify/features/database/domain/database_models.dart';

/// Evaluator formula ringan untuk kolom bertipe [DatabaseFieldType.formula].
///
/// Mendukung:
/// - Referensi kolom: `{Nama Kolom}`
/// - Aritmetika: `+`, `-`, `*`, `/`, tanda kurung `(...)`
/// - Fungsi: `IF(kondisi, benar, salah)`, `CONCAT(...)`, `UPPER(x)`, `LOWER(x)`, `LEN(x)`
/// - Operator perbandingan di `IF`: `==`, `!=`, `>=`, `<=`, `>`, `<`
class FormulaEvaluator {
  const FormulaEvaluator._();

  static Object? evaluate({
    required String expression,
    required List<DatabaseFieldModel> fields,
    required DatabaseRowModel row,
  }) {
    final trimmed = expression.trim();
    if (trimmed.isEmpty) return '';

    final fieldByName = <String, DatabaseFieldModel>{
      for (final f in fields) f.name.toLowerCase(): f,
    };

    try {
      final resolved = _substituteFields(trimmed, fieldByName, row);
      return _evalExpr(resolved);
    } catch (_) {
      return '#ERR';
    }
  }

  static String _substituteFields(
    String expr,
    Map<String, DatabaseFieldModel> fieldByName,
    DatabaseRowModel row,
  ) {
    final regex = RegExp(r'\{([^}]+)\}');
    return expr.replaceAllMapped(regex, (match) {
      final name = match.group(1)!.trim().toLowerCase();
      final field = fieldByName[name];
      if (field == null) return '0';
      final raw = row.cells[field.id];
      if (raw == null) {
        return field.type == DatabaseFieldType.number ||
                field.type == DatabaseFieldType.checkbox
            ? '0'
            : '""';
      }
      if (raw is bool) return raw ? 'true' : 'false';
      if (raw is num) return raw.toString();
      if (field.type == DatabaseFieldType.select) {
        for (final opt in field.options) {
          if (opt.id == raw) return _quote(opt.name);
        }
      }
      if (field.type == DatabaseFieldType.number) {
        final parsed = num.tryParse(raw.toString());
        if (parsed != null) return parsed.toString();
      }
      return _quote(raw.toString());
    });
  }

  static String _quote(String s) {
    final escaped = s.replaceAll('"', '\\"');
    return '"$escaped"';
  }

  static Object? _evalExpr(String expr) {
    final s = expr.trim();
    if (s.isEmpty) return '';

    // Cek fungsi IF(cond, a, b)
    final upper = s.toUpperCase();
    if (upper.startsWith('IF(') && s.endsWith(')')) {
      final args = _splitArgs(s.substring(3, s.length - 1));
      if (args.length != 3) throw const FormatException('IF butuh 3 argumen');
      final cond = _toBool(_evalExpr(args[0]));
      return cond ? _evalExpr(args[1]) : _evalExpr(args[2]);
    }

    if (upper.startsWith('CONCAT(') && s.endsWith(')')) {
      final args = _splitArgs(s.substring(7, s.length - 1));
      return args.map((a) => _evalExpr(a)?.toString() ?? '').join();
    }

    if (upper.startsWith('UPPER(') && s.endsWith(')')) {
      final args = _splitArgs(s.substring(6, s.length - 1));
      if (args.length != 1) throw const FormatException('UPPER butuh 1 argumen');
      return (_evalExpr(args[0])?.toString() ?? '').toUpperCase();
    }

    if (upper.startsWith('LOWER(') && s.endsWith(')')) {
      final args = _splitArgs(s.substring(6, s.length - 1));
      if (args.length != 1) throw const FormatException('LOWER butuh 1 argumen');
      return (_evalExpr(args[0])?.toString() ?? '').toLowerCase();
    }

    if (upper.startsWith('LEN(') && s.endsWith(')')) {
      final args = _splitArgs(s.substring(4, s.length - 1));
      if (args.length != 1) throw const FormatException('LEN butuh 1 argumen');
      return (_evalExpr(args[0])?.toString() ?? '').length;
    }

    // Operator perbandingan di level top (di luar kurung & string)
    for (final op in ['==', '!=', '>=', '<=', '>', '<']) {
      final idx = _findTopLevelOp(s, [op]);
      if (idx != -1) {
        final left = _evalExpr(s.substring(0, idx));
        final right = _evalExpr(s.substring(idx + op.length));
        return _compareValues(left, right, op);
      }
    }

    // Operator + dan - (kanan ke kiri untuk asosiasi kiri)
    final addIdx = _findTopLevelOpRightToLeft(s, ['+', '-']);
    if (addIdx != -1) {
      final op = s[addIdx];
      final leftStr = s.substring(0, addIdx).trim();
      final rightStr = s.substring(addIdx + 1).trim();
      if (leftStr.isEmpty && op == '-') {
        final v = _toNum(_evalExpr(rightStr));
        return -v;
      }
      if (leftStr.isNotEmpty) {
        final left = _evalExpr(leftStr);
        final right = _evalExpr(rightStr);
        if (op == '+') {
          if (left is String || right is String) {
            return '${left ?? ''}${right ?? ''}';
          }
          return _formatNumber(_toNum(left) + _toNum(right));
        }
        return _formatNumber(_toNum(left) - _toNum(right));
      }
    }

    // Operator * dan /
    final mulIdx = _findTopLevelOpRightToLeft(s, ['*', '/']);
    if (mulIdx != -1) {
      final op = s[mulIdx];
      final left = _toNum(_evalExpr(s.substring(0, mulIdx)));
      final right = _toNum(_evalExpr(s.substring(mulIdx + 1)));
      if (op == '*') return _formatNumber(left * right);
      if (right == 0) return '#DIV/0';
      return _formatNumber(left / right);
    }

    // Kurung terluar
    if (s.startsWith('(') && s.endsWith(')') && _wrapsEntireExpr(s)) {
      return _evalExpr(s.substring(1, s.length - 1));
    }

    // Literal string
    if (s.startsWith('"') && s.endsWith('"') && s.length >= 2) {
      return s.substring(1, s.length - 1).replaceAll('\\"', '"');
    }
    if (s == 'true') return true;
    if (s == 'false') return false;

    final numVal = num.tryParse(s);
    if (numVal != null) return _formatNumber(numVal);

    throw FormatException('Token tidak dikenal: $s');
  }

  static num _formatNumber(num value) {
    if (value is int) return value;
    if (value == value.roundToDouble()) return value.toInt();
    return double.parse(value.toStringAsFixed(4));
  }

  static num _toNum(Object? value) {
    if (value is num) return value;
    if (value is bool) return value ? 1 : 0;
    final parsed = num.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
    throw FormatException('Bukan angka: $value');
  }

  static bool _toBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final s = value?.toString().trim().toLowerCase() ?? '';
    return s.isNotEmpty && s != 'false' && s != '0';
  }

  static bool _compareValues(Object? left, Object? right, String op) {
    if (op == '==') return left.toString() == right.toString();
    if (op == '!=') return left.toString() != right.toString();
    final a = _toNum(left);
    final b = _toNum(right);
    return switch (op) {
      '>' => a > b,
      '<' => a < b,
      '>=' => a >= b,
      '<=' => a <= b,
      _ => false,
    };
  }

  static List<String> _splitArgs(String raw) {
    final result = <String>[];
    var depth = 0;
    var inQuotes = false;
    var start = 0;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '"' && (i == 0 || raw[i - 1] != '\\')) {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == '(') depth++;
        if (ch == ')') depth--;
        if (ch == ',' && depth == 0) {
          result.add(raw.substring(start, i).trim());
          start = i + 1;
        }
      }
    }
    final tail = raw.substring(start).trim();
    if (tail.isNotEmpty) result.add(tail);
    return result;
  }

  static int _findTopLevelOp(String s, List<String> ops) {
    var depth = 0;
    var inQuotes = false;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '"' && (i == 0 || s[i - 1] != '\\')) {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == '(') depth++;
        if (ch == ')') depth--;
        if (depth == 0) {
          for (final op in ops) {
            if (s.startsWith(op, i)) return i;
          }
        }
      }
    }
    return -1;
  }

  static int _findTopLevelOpRightToLeft(String s, List<String> ops) {
    var depth = 0;
    var inQuotes = false;
    for (var i = s.length - 1; i >= 0; i--) {
      final ch = s[i];
      if (ch == '"' && (i == 0 || s[i - 1] != '\\')) {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == ')') depth++;
        if (ch == '(') depth--;
        if (depth == 0 && ops.contains(ch)) return i;
      }
    }
    return -1;
  }

  static bool _wrapsEntireExpr(String s) {
    var depth = 0;
    var inQuotes = false;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '"' && (i == 0 || s[i - 1] != '\\')) {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == '(') depth++;
        if (ch == ')') depth--;
        if (depth == 0 && i < s.length - 1) return false;
      }
    }
    return depth == 0;
  }
}
