// lib/services/expense_storage.dart

import 'package:hive_flutter/hive_flutter.dart';
import '../models/expense.dart';

class ExpenseStorage {
  static const String boxName = 'expenses_box';
  static const String keyExpenses = 'expenses';

  static late Box _box;

  // À appeler dans main() AVANT runApp()
  static Future<void> init() async {
    _box = await Hive.openBox(boxName);
  }

  // ---------- Lecture / écriture de la liste complète ----------

  static List<Expense> getExpenses() {
    final rawList = _box.get(keyExpenses, defaultValue: []) as List<dynamic>;
    return rawList
        .map(
          (item) => Expense.fromMap(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  static Future<void> saveExpenses(List<Expense> expenses) async {
    final rawList = expenses.map((e) => e.toMap()).toList();
    await _box.put(keyExpenses, rawList);
  }

  // ---------- Ajout ----------

  static Future<void> addExpense(Expense expense) async {
    final current = getExpenses();
    current.add(expense);
    await saveExpenses(current);
  }

  // ---------- Mise à jour d’une dépense existante ----------

  static Future<void> updateExpense(Expense updated) async {
    final current = getExpenses();
    final index = current.indexWhere((e) => e.id == updated.id);
    if (index != -1) {
      current[index] = updated;
      await saveExpenses(current);
    }
  }
}
