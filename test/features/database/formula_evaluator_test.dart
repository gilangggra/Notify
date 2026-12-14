import 'package:flutter_test/flutter_test.dart';

import 'package:notify/features/database/application/formula_evaluator.dart';
import 'package:notify/features/database/domain/database_models.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14);
  final fields = [
    DatabaseFieldModel(
      id: 'f_name',
      databaseId: 'db1',
      name: 'Nama',
      type: DatabaseFieldType.text,
      createdAt: now,
      updatedAt: now,
    ),
    DatabaseFieldModel(
      id: 'f_price',
      databaseId: 'db1',
      name: 'Harga',
      type: DatabaseFieldType.number,
      createdAt: now,
      updatedAt: now,
    ),
    DatabaseFieldModel(
      id: 'f_qty',
      databaseId: 'db1',
      name: 'Qty',
      type: DatabaseFieldType.number,
      createdAt: now,
      updatedAt: now,
    ),
    DatabaseFieldModel(
      id: 'f_done',
      databaseId: 'db1',
      name: 'Selesai',
      type: DatabaseFieldType.checkbox,
      createdAt: now,
      updatedAt: now,
    ),
  ];

  final row = DatabaseRowModel(
    id: 'r1',
    databaseId: 'db1',
    cells: const {
      'f_name': 'Kopi',
      'f_price': 15000,
      'f_qty': 3,
      'f_done': true,
    },
    createdAt: now,
    updatedAt: now,
  );

  test('evaluates arithmetic with field references', () {
    expect(
      FormulaEvaluator.evaluate(
        expression: '{Harga} * {Qty} + 5000',
        fields: fields,
        row: row,
      ),
      50000,
    );
  });

  test('evaluates IF, CONCAT, UPPER, and LEN functions', () {
    expect(
      FormulaEvaluator.evaluate(
        expression: 'IF({Selesai}, "Lunas", "Belum")',
        fields: fields,
        row: row,
      ),
      'Lunas',
    );
    expect(
      FormulaEvaluator.evaluate(
        expression: 'CONCAT(UPPER({Nama}), " (", LEN({Nama}), ")")',
        fields: fields,
        row: row,
      ),
      'KOPI (4)',
    );
  });

  test('handles division by zero and invalid expressions safely', () {
    expect(
      FormulaEvaluator.evaluate(
        expression: '{Harga} / 0',
        fields: fields,
        row: row,
      ),
      '#DIV/0',
    );
    expect(
      FormulaEvaluator.evaluate(
        expression: 'UNKNOWN_FN(1)',
        fields: fields,
        row: row,
      ),
      '#ERR',
    );
  });
}
