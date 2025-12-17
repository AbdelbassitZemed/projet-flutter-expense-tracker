// lib/pages/home_page.dart

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:http/http.dart' as http;

import '../models/expense.dart';
import '../models/app_user.dart';
import '../services/expense_storage.dart';
import '../services/export_service.dart';
import '../services/user_storage.dart';
import 'edit_expense_page.dart';

enum SortMode {
  dateDesc,
  dateAsc,
  amountDesc,
  amountAsc,
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Expense> _allExpenses = [];
  String _selectedCategory = 'Toutes';
  DateTime? _selectedMonth;
  String _searchQuery = '';
  SortMode _sortMode = SortMode.dateDesc;

  AppUser? _user;

  // --- API MAD -> EUR ---
  double? _madEurRate;
  bool _isLoadingRate = false;
  String? _rateError;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _fetchMadEurRate();
  }

  void _loadInitialData() {
    final expenses = ExpenseStorage.getExpenses();
    final user = UserStorage.getCurrentUser();
    setState(() {
      _allExpenses = expenses;
      _user = user;
    });
  }

  // ----------------- FILTRES & LISTE -----------------
  DateTime get _budgetMonth {
    if (_selectedMonth != null) {
      return DateTime(_selectedMonth!.year, _selectedMonth!.month);
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  List<Expense> _expensesForMonth(DateTime month) {
    return _allExpenses
        .where((e) => e.date.year == month.year && e.date.month == month.month)
        .toList();
  }

  List<Expense> get _filteredExpenses {
    var list = List<Expense>.from(_allExpenses);

    if (_selectedCategory != 'Toutes') {
      list = list.where((e) => e.category == _selectedCategory).toList();
    }

    if (_selectedMonth != null) {
      final m = _selectedMonth!.month;
      final y = _selectedMonth!.year;
      list = list.where((e) => e.date.month == m && e.date.year == y).toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((e) => e.title.toLowerCase().contains(q)).toList();
    }

    list.sort((a, b) {
      switch (_sortMode) {
        case SortMode.dateDesc:
          return b.date.compareTo(a.date);
        case SortMode.dateAsc:
          return a.date.compareTo(b.date);
        case SortMode.amountDesc:
          return b.amount.compareTo(a.amount);
        case SortMode.amountAsc:
          return a.amount.compareTo(b.amount);
      }
    });

    return list;
  }

  double get _totalAmount {
    return _filteredExpenses.fold(0.0, (sum, e) => sum + e.amount);
  }

  String get _monthLabel {
    if (_selectedMonth == null) return 'Tous les mois';
    final m = _selectedMonth!.month.toString().padLeft(2, '0');
    final y = _selectedMonth!.year.toString();
    return '$m/$y';
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 5);
    final lastDate = DateTime(now.year + 5);

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth ?? now,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Choisir une date (mois/année)',
    );

    if (picked != null) {
      setState(() {
        _selectedMonth = DateTime(picked.year, picked.month, 1);
      });
    }
  }

  void _clearMonthFilter() {
    setState(() {
      _selectedMonth = null;
    });
  }

  Future<void> _goToAddExpense() async {
    await Navigator.pushNamed(context, '/add-expense');
    _loadInitialData();
  }

  Future<void> _deleteExpense(Expense expense) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la dépense'),
        content:
            const Text('Êtes-vous sûr de vouloir supprimer cette dépense ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final updated =
                  _allExpenses.where((e) => e.id != expense.id).toList();
              setState(() {
                _allExpenses = updated;
              });
              await ExpenseStorage.saveExpenses(updated);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Dépense supprimée avec succès'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  void _goToSettings() {
    Navigator.pushNamed(context, '/settings').then((_) {
      final user = UserStorage.getCurrentUser();
      if (mounted) {
        setState(() {
          _user = user;
        });
      }
    });
  }

  Future<void> _editExpense(Expense expense) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditExpensePage(expense: expense),
      ),
    );
    _loadInitialData();
  }

  // ----------------- API MAD -> EUR (réelle) -----------------
  Future<void> _fetchMadEurRate() async {
    if (!mounted) return;

    setState(() {
      _isLoadingRate = true;
      _rateError = null;
    });

    try {
      // API publique : https://open.er-api.com/v6/latest/MAD
      // Base = MAD, on lit la clé "rates" -> "EUR"
      final uri = Uri.parse('https://open.er-api.com/v6/latest/MAD');
      final response = await http.get(uri);

      if (response.statusCode != 200) {
        throw Exception('Code HTTP ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('Réponse JSON inattendue');
      }

      // L’API renvoie souvent "result": "success" ou "error"
      final result = decoded['result'];
      if (result != null && result != 'success') {
        final errorType = decoded['error-type'] ?? 'inconnue';
        throw Exception('API en erreur : $errorType');
      }

      final rates = decoded['rates'];
      if (rates is! Map<String, dynamic>) {
        throw Exception('Champ "rates" manquant dans la réponse');
      }

      final eur = rates['EUR'];
      if (eur is! num) {
        throw Exception('Taux EUR introuvable dans la réponse');
      }

      if (!mounted) return;
      setState(() {
        _madEurRate = eur.toDouble(); // 1 MAD = x EUR
        _rateError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _madEurRate = null;
        _rateError = 'Erreur lors du chargement du taux : $e';
      });
    } finally {
      if (!mounted) return;
      setState(() {
        _isLoadingRate = false;
      });
    }
  }

  // ----------------- WIDGETS D’EN-TÊTE -----------------
  Widget _buildBudgetCard() {
    final budget = _user?.monthlyBudget;
    final month = _budgetMonth;
    final monthLabel =
        '${month.month.toString().padLeft(2, '0')}/${month.year}';

    final monthExpenses = _expensesForMonth(month);
    final totalForMonth =
        monthExpenses.fold(0.0, (sum, e) => sum + e.amount);

    if (budget == null || budget <= 0) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade50, Colors.purple.shade50],
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withAlpha(25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet,
                      color: Colors.blue,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Budget du mois',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.grey.shade800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Aucun budget mensuel défini',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Définissez votre budget mensuel dans votre profil pour mieux gérer vos dépenses.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final remaining = budget - totalForMonth;
    final ratio = (totalForMonth / budget).clamp(0.0, 1.0);

    Color barColor;
    if (totalForMonth <= budget * 0.7) {
      barColor = const Color(0xFF4CAF50);
    } else if (totalForMonth <= budget) {
      barColor = const Color(0xFFFF9800);
    } else {
      barColor = const Color(0xFFF44336);
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.blue.shade50, Colors.purple.shade50],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet,
                    color: Colors.blue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Budget $monthLabel',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.grey.shade800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Budget total',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      Text(
                        '${budget.toStringAsFixed(0)} DH',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dépensé',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      Text(
                        '${totalForMonth.toStringAsFixed(0)} DH',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.purple,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 12,
                backgroundColor: Colors.grey.shade300,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(ratio * 100).toStringAsFixed(1)}% utilisé',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                Text(
                  'Reste : ${remaining.toStringAsFixed(0)} DH',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: remaining >= 0
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFF44336),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlySummaryCard() {
    final month = _budgetMonth;
    final monthLabel =
        '${month.month.toString().padLeft(2, '0')}/${month.year}';
    final monthExpenses = _expensesForMonth(month);

    if (monthExpenses.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.insert_chart_outlined,
                  color: Colors.orange.shade600,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mois $monthLabel',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aucune dépense enregistrée',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final total = monthExpenses.fold(0.0, (sum, e) => sum + e.amount);
    final moyenne = total / monthExpenses.length;

    final Map<String, double> perCat = {};
    for (final e in monthExpenses) {
      perCat[e.category] = (perCat[e.category] ?? 0) + e.amount;
    }
    String? mainCategory;
    double maxValue = 0;
    perCat.forEach((cat, value) {
      if (value > maxValue) {
        maxValue = value;
        mainCategory = cat;
      }
    });

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withAlpha(25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.trending_up,
                color: Colors.green.shade600,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mois  $monthLabel',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${total.toStringAsFixed(0)} DH • ${monthExpenses.length} opérations',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Moyenne : ${moyenne.toStringAsFixed(0)} DH',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  if (mainCategory != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Catégorie principale : $mainCategory',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Méthode utilitaire pour formater les dates (pour la carte API)
  String _formatDate(DateTime? date) {
    if (date == null) return '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  // ----------------- CARTE API MAD -> EUR -----------------
  Widget _buildMadEurRateCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4CAF50).withAlpha(40),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.euro,
                    color: Color(0xFF4CAF50),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Taux de change MAD → EUR',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFF333333),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isLoadingRate)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_rateError != null)
              Column(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 32,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _rateError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 13,
                    ),
                  ),
                ],
              )
            else if (_madEurRate != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1 MAD ≈ ${_madEurRate!.toStringAsFixed(4)} €',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4CAF50),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Source : open.er-api.com (données de taux de change publiques).',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF666666),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Utile pour comparer vos dépenses en DH avec un budget exprimé en euros.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF666666),
                    ),
                  ),
                ],
              )
            else
              const Text(
                'Taux non disponible pour l’instant.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF666666),
                ),
              ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isLoadingRate ? null : _fetchMadEurRate,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4CAF50),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                elevation: 0,
              ),
              icon: _isLoadingRate
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: const Text(
                'Actualiser le taux',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------- FILTRES / CHART / LISTE -----------------
  Widget _buildFiltersCard(List<Expense> expenses) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, color: Color(0xFF6C757D)),
                hintText: 'Rechercher par titre...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
                ),
                filled: true,
                fillColor: const Color(0xFFF8F9FA),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 16,
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.category, color: Colors.grey.shade600),
                const SizedBox(width: 12),
                Text(
                  'Catégorie',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: _selectedCategory,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(
                            value: 'Toutes',
                            child: Text('Toutes les catégories'),
                          ),
                          DropdownMenuItem(
                            value: 'Nourriture',
                            child: Text('Nourriture'),
                          ),
                          DropdownMenuItem(
                            value: 'Transport',
                            child: Text('Transport'),
                          ),
                          DropdownMenuItem(
                            value: 'Logement',
                            child: Text('Logement'),
                          ),
                          DropdownMenuItem(
                            value: 'Loisirs',
                            child: Text('Loisirs'),
                          ),
                          DropdownMenuItem(
                            value: 'Autres',
                            child: Text('Autres'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() {
                            _selectedCategory = value;
                          });
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.calendar_today, color: Colors.grey.shade600),
                const SizedBox(width: 12),
                Text(
                  'Période',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_monthLabel),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: _pickMonth,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE3F2FD),
                    foregroundColor: const Color(0xFF1976D2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Choisir'),
                ),
                if (_selectedMonth != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _clearMonthFilter,
                    child: const Text(
                      'Réinitialiser',
                      style: TextStyle(color: Color(0xFF6C757D)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.sort, color: Colors.grey.shade600),
                const SizedBox(width: 12),
                Text(
                  'Trier par',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButton<SortMode>(
                        isExpanded: true,
                        value: _sortMode,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(
                            value: SortMode.dateDesc,
                            child: Text('Date (plus récent)'),
                          ),
                          DropdownMenuItem(
                            value: SortMode.dateAsc,
                            child: Text('Date (plus ancien)'),
                          ),
                          DropdownMenuItem(
                            value: SortMode.amountDesc,
                            child: Text('Montant (plus élevé)'),
                          ),
                          DropdownMenuItem(
                            value: SortMode.amountAsc,
                            child: Text('Montant (plus faible)'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() {
                            _sortMode = value;
                          });
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (expenses.isNotEmpty)
              ElevatedButton.icon(
                onPressed: () =>
                    ExportService.showCsvDialog(context, expenses),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 24,
                  ),
                ),
                icon: const Icon(Icons.download, size: 20),
                label: const Text('Exporter les données'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChart(List<Expense> expenses) {
    if (expenses.isEmpty) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.pie_chart_outline,
                size: 48,
                color: Color(0xFF6C757D),
              ),
              SizedBox(height: 12),
              Text(
                'Aucune donnée disponible\npour le graphique',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF6C757D),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final Map<String, double> totals = {};
    for (final e in expenses) {
      totals[e.category] = (totals[e.category] ?? 0) + e.amount;
    }

    final categories = totals.keys.toList();
    final values = totals.values.toList();

    final List<Color> palette = [
      const Color(0xFF6C63FF),
      const Color(0xFF36BFFA),
      const Color(0xFFFF9F1C),
      const Color(0xFF4CAF50),
      const Color(0xFFF44336),
      const Color(0xFF9C27B0),
    ];

    final sections = <PieChartSectionData>[];
    for (var i = 0; i < categories.length; i++) {
      final value = values[i];
      final color = palette[i % palette.length];
      final percentage = (value / _totalAmount * 100).toStringAsFixed(1);

      sections.add(
        PieChartSectionData(
          color: color,
          value: value,
          title: '$percentage%',
          radius: 60,
          titleStyle: const TextStyle(
            fontSize: 14,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: PieChart(
            PieChartData(
              sections: sections,
              sectionsSpace: 2,
              centerSpaceRadius: 40,
              centerSpaceColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (var i = 0; i < categories.length; i++)
              Chip(
                backgroundColor: palette[i % palette.length].withAlpha(25),
                label: Text(
                  '${categories[i]} (${values[i].toStringAsFixed(0)} DH)',
                  style: TextStyle(
                    color: palette[i % palette.length],
                    fontSize: 12,
                  ),
                ),
                avatar: CircleAvatar(
                  backgroundColor: palette[i % palette.length],
                  radius: 6,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildExpensesListSection(List<Expense> expenses) {
    if (expenses.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.receipt_long,
              size: 64,
              color: Color(0xFF6C757D),
            ),
            SizedBox(height: 16),
            Text(
              'Aucune dépense trouvée',
              style: TextStyle(
                fontSize: 16,
                color: Color(0xFF6C757D),
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Essayez de modifier vos filtres\nou ajoutez une nouvelle dépense',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF6C757D),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${expenses.length} dépenses',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Color(0xFF333333),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Total: ${_totalAmount.toStringAsFixed(2)} DH',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1976D2),
                  ),
                ),
              ),
            ],
          ),
        ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: expenses.length,
          itemBuilder: (context, index) {
            final expense = expenses[index];
            final categoryColors = {
              'Nourriture': const Color(0xFF4CAF50),
              'Transport': const Color(0xFF2196F3),
              'Logement': const Color(0xFFFF9800),
              'Loisirs': const Color(0xFF9C27B0),
              'Autres': const Color(0xFF9E9E9E),
            };

            final color = categoryColors[expense.category] ??
                const Color(0xFF9E9E9E);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _editExpense(expense),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Icône de catégorie
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: color.withAlpha(25),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            _getCategoryIcon(expense.category),
                            color: color,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Infos principales
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                expense.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF333333),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: color.withAlpha(25),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      expense.category,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: color,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatDate(expense.date),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF666666),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Montant + actions
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${expense.amount.toStringAsFixed(2)} DH',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF333333),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                  ),
                                  color: const Color(0xFF2196F3),
                                  onPressed: () => _editExpense(expense),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 20,
                                  ),
                                  color: const Color(0xFFF44336),
                                  onPressed: () => _deleteExpense(expense),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Nourriture':
        return Icons.restaurant;
      case 'Transport':
        return Icons.directions_car;
      case 'Logement':
        return Icons.home;
      case 'Loisirs':
        return Icons.movie;
      case 'Autres':
        return Icons.category;
      default:
        return Icons.attach_money;
    }
  }

  // ----------------- BUILD -----------------
  @override
  Widget build(BuildContext context) {
    final expenses = _filteredExpenses;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text(
          'Tableau de bord',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF6C63FF),
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _goToSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              _buildBudgetCard(),
              const SizedBox(height: 16),
              _buildMonthlySummaryCard(),
              const SizedBox(height: 16),
              _buildMadEurRateCard(),
              const SizedBox(height: 24),
              _buildFiltersCard(expenses),
              const SizedBox(height: 24),
              Text(
                'Répartition par catégorie',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade800,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: _buildCategoryChart(expenses),
                ),
              ),
              const SizedBox(height: 24),
              _buildExpensesListSection(expenses),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _goToAddExpense,
        backgroundColor: const Color(0xFF6C63FF),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle dépense'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}
