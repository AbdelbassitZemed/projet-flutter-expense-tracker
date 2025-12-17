// lib/services/export_service.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/expense.dart';

class ExportService {
  /// Construit une chaîne CSV à partir de la liste des dépenses
  /// Séparateur simple : point-virgule (Excel l’ouvre très bien)
  static String buildCsv(List<Expense> expenses) {
    final buffer = StringBuffer();

    // Entête
    buffer.writeln('Titre;Montant(DH);Categorie;Date');

    for (final e in expenses) {
      final dateStr =
          '${e.date.day.toString().padLeft(2, '0')}/'
          '${e.date.month.toString().padLeft(2, '0')}/'
          '${e.date.year}';

      // On échappe les ; éventuels dans le titre ou la catégorie
      final safeTitle = e.title.replaceAll(';', ',');
      final safeCategory = e.category.replaceAll(';', ',');

      buffer.writeln(
        '$safeTitle;${e.amount.toStringAsFixed(2)};'
        '$safeCategory;$dateStr',
      );
    }

    return buffer.toString();
  }

  /// Affiche une fenêtre avec le CSV + bouton "Copier".
  /// Le prof pourra coller ça directement dans Excel ou Google Sheets.
  static Future<void> showCsvDialog(
    BuildContext context,
    List<Expense> expenses,
  ) async {
    if (expenses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucune dépense à exporter.')),
      );
      return;
    }

    final csv = buildCsv(expenses);

    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Export CSV / Excel'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: SelectableText(
                csv,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: csv));
                if (Navigator.of(ctx).canPop()) {
                  Navigator.of(ctx).pop();
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('CSV copié. Collez-le dans Excel.'),
                  ),
                );
              },
              child: const Text('Copier le CSV'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }
}
