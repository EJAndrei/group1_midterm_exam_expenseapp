import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

// ─── Color System ─────────────────────────────────────────────────────────────

class AppColors {
  static const primary = Color(0xFF1B5E20);
  static const onPrimary = Color(0xFFFFFFFF);
  static const background = Color(0xFFF5F5F5);
  static const surface = Color(0xFFFFFFFF);
  static const amber = Color(0xFFFFB300);
  static const textPrimary = Color(0xFF212121);
  static const textSecondary = Color(0xFF757575);
  static const income = Color(0xFF2E7D32);
  static const expense = Color(0xFFC62828);
}

// ─── main ────────────────────────────────────────────────────────────────────

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ChangeNotifierProvider(
      create: (_) => ExpensesProvider(prefs),
      child: const ExpenseApp(),
    ),
  );
}

// ─── App ─────────────────────────────────────────────────────────────────────

class ExpenseApp extends StatelessWidget {
  const ExpenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Expense Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: AppColors.primary,
          onPrimary: AppColors.onPrimary,
          secondary: AppColors.amber,
          surface: AppColors.surface,
          onSurface: AppColors.textPrimary,
          error: AppColors.expense,
          onError: AppColors.onPrimary,
        ),
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          centerTitle: true,
          elevation: 0,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.background,
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0))),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 2)),
          labelStyle: const TextStyle(color: AppColors.textSecondary),
        ),
      ),
      home: const MainShell(),
    );
  }
}

// ─── Models ──────────────────────────────────────────────────────────────────

class Expense {
  final String id;
  String title;
  double amount;
  final DateTime date;

  Expense({
    required this.id,
    required this.title,
    required this.amount,
    DateTime? date,
  }) : date = date ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'date': date.toIso8601String(),
      };

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'],
        title: json['title'],
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date']),
      );
}

class BuyItem {
  final String id;
  String title;
  double estimatedCost;
  bool bought;

  BuyItem({
    required this.id,
    required this.title,
    required this.estimatedCost,
    this.bought = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'estimatedCost': estimatedCost,
        'bought': bought,
      };

  factory BuyItem.fromJson(Map<String, dynamic> json) => BuyItem(
        id: json['id'],
        title: json['title'],
        estimatedCost: (json['estimatedCost'] as num).toDouble(),
        bought: json['bought'] ?? false,
      );
}

// ─── Exchange Rate Model ──────────────────────────────────────────────────────

class ExchangeRate {
  final double usdToPhp;
  final String lastUpdated;

  ExchangeRate({required this.usdToPhp, required this.lastUpdated});

  factory ExchangeRate.fromJson(Map<String, dynamic> json) => ExchangeRate(
        usdToPhp: (json['rates']['PHP'] as num).toDouble(),
        lastUpdated: json['date'] ?? 'Unknown',
      );
}

// ─── Provider ────────────────────────────────────────────────────────────────

class ExpensesProvider extends ChangeNotifier {
  final SharedPreferences _prefs;

  List<Expense> _expenses = [];
  List<BuyItem> _buyList = [];
  double _budget = 0.0;

  ExchangeRate? _rate;
  bool _loadingApi = false;
  String? _apiError;

  ExpensesProvider(this._prefs) {
    _loadFromPrefs();
  }

  // Getters
  List<Expense> get expenses => List.unmodifiable(_expenses);
  List<BuyItem> get buyList => List.unmodifiable(_buyList);
  double get total => _expenses.fold(0, (s, e) => s + e.amount);
  double get budget => _budget;
  ExchangeRate? get rate => _rate;
  bool get loadingApi => _loadingApi;
  String? get apiError => _apiError;
  int get pendingItems => _buyList.where((i) => !i.bought).length;
  double get estimatedTotal =>
      _buyList.where((i) => !i.bought).fold(0, (s, i) => s + i.estimatedCost);

  // Budget helpers
  bool get hasBudget => _budget > 0;
  double get remaining => _budget - total;
  double get budgetPercent =>
      hasBudget ? (total / _budget).clamp(0.0, 1.0) : 0.0;

  BudgetStatus get budgetStatus {
    if (!hasBudget) return BudgetStatus.none;
    if (budgetPercent >= 1.0) return BudgetStatus.over;
    if (budgetPercent >= 0.8) return BudgetStatus.warning;
    return BudgetStatus.safe;
  }

  // ── Persistence ──────────────────────────────────────────────────────────

  void _loadFromPrefs() {
    final rawExp = _prefs.getStringList('expenses') ?? [];
    _expenses = rawExp.map((e) => Expense.fromJson(jsonDecode(e))).toList();

    final rawBuy = _prefs.getStringList('buylist') ?? [];
    _buyList = rawBuy.map((e) => BuyItem.fromJson(jsonDecode(e))).toList();

    _budget = _prefs.getDouble('budget') ?? 0.0;
    notifyListeners();
  }

  Future<void> _saveExpenses() async {
    await _prefs.setStringList(
        'expenses', _expenses.map((e) => jsonEncode(e.toJson())).toList());
  }

  Future<void> _saveBuyList() async {
    await _prefs.setStringList(
        'buylist', _buyList.map((e) => jsonEncode(e.toJson())).toList());
  }

  // ── Budget ───────────────────────────────────────────────────────────────

  Future<void> setBudget(double value) async {
    _budget = value;
    await _prefs.setDouble('budget', value);
    notifyListeners();
  }

  // ── Expense CRUD ─────────────────────────────────────────────────────────

  Future<void> addExpense(Expense expense) async {
    _expenses.add(expense);
    await _saveExpenses();
    notifyListeners();
  }

  Future<void> updateExpense(int index, Expense expense) async {
    _expenses[index] = expense;
    await _saveExpenses();
    notifyListeners();
  }

  Future<void> deleteExpense(String id) async {
    _expenses.removeWhere((e) => e.id == id);
    await _saveExpenses();
    notifyListeners();
  }

  // ── Buy List CRUD ─────────────────────────────────────────────────────────

  Future<void> addBuyItem(BuyItem item) async {
    _buyList.add(item);
    await _saveBuyList();
    notifyListeners();
  }

  Future<void> toggleBuyItem(String id) async {
    final index = _buyList.indexWhere((i) => i.id == id);
    if (index != -1) {
      _buyList[index].bought = !_buyList[index].bought;
      await _saveBuyList();
      notifyListeners();
    }
  }

  Future<void> deleteBuyItem(String id) async {
    _buyList.removeWhere((i) => i.id == id);
    await _saveBuyList();
    notifyListeners();
  }

  // ✅ Move from Buy List → Expenses
  Future<void> moveToExpenses(BuyItem item) async {
    final expense = Expense(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: item.title,
      amount: item.estimatedCost,
    );
    _expenses.add(expense);
    _buyList.removeWhere((i) => i.id == item.id);
    await _saveExpenses();
    await _saveBuyList();
    notifyListeners();
  }

  // ── REST API ─────────────────────────────────────────────────────────────

  Future<void> fetchExchangeRate() async {
    _loadingApi = true;
    _apiError = null;
    notifyListeners();
    try {
      final res =
          await http.get(Uri.parse('https://open.er-api.com/v6/latest/USD'));
      if (res.statusCode == 200) {
        _rate = ExchangeRate.fromJson(jsonDecode(res.body));
      } else {
        _apiError = 'Server error: ${res.statusCode}';
      }
    } catch (_) {
      _apiError = 'Network error. Check your connection.';
    } finally {
      _loadingApi = false;
      notifyListeners();
    }
  }
}

enum BudgetStatus { none, safe, warning, over }

// ─── Main Shell (Bottom Nav) ──────────────────────────────────────────────────

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  final _screens = const [
    ExpenseListScreen(),
    BuyListScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ExpensesProvider>(context, listen: false).fetchExchangeRate();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Consumer<ExpensesProvider>(
        builder: (_, provider, __) => NavigationBar(
          selectedIndex: _currentIndex,
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.primary.withOpacity(0.15),
          onDestinationSelected: (i) => setState(() => _currentIndex = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long, color: AppColors.primary),
              label: 'Expenses',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: provider.pendingItems > 0,
                label: Text('${provider.pendingItems}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: provider.pendingItems > 0,
                label: Text('${provider.pendingItems}'),
                child:
                    const Icon(Icons.shopping_cart, color: AppColors.primary),
              ),
              label: 'Buy List',
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Screen 1: Expense List ───────────────────────────────────────────────────

class ExpenseListScreen extends StatelessWidget {
  const ExpenseListScreen({super.key});

  // ✅ FIXED: replaced Navigator.pushNamed with Navigator.push + MaterialPageRoute
  Future<void> _openAddScreen(BuildContext context) async {
    final result = await Navigator.push<Expense>(
      context,
      MaterialPageRoute(builder: (_) => const AddEditExpenseScreen()),
    );
    if (result != null && context.mounted) {
      Provider.of<ExpensesProvider>(context, listen: false).addExpense(result);
    }
  }

  Future<void> _openEditScreen(BuildContext context, Expense existing) async {
    final provider = Provider.of<ExpensesProvider>(context, listen: false);
    final index = provider.expenses.indexWhere((e) => e.id == existing.id);
    final result = await Navigator.push<Expense>(
      context,
      MaterialPageRoute(
          builder: (_) => AddEditExpenseScreen(existing: existing)),
    );
    if (result != null && context.mounted) {
      provider.updateExpense(index, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Expense Tracker',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            // ✅ FIXED: replaced Navigator.pushNamed with Navigator.push
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Consumer<ExpensesProvider>(
        builder: (context, provider, _) {
          final expenses = provider.expenses;
          return Column(
            children: [
              _TotalBanner(provider: provider),
              Expanded(
                child: expenses.isEmpty
                    ? const _EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No expenses yet',
                        subtitle: 'Tap + to add your first expense',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                        itemCount: expenses.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => Dismissible(
                          key: Key(expenses[index].id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            decoration: BoxDecoration(
                              color: AppColors.expense,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.delete_outline,
                                color: Colors.white),
                          ),
                          onDismissed: (_) {
                            final expense = expenses[index];
                            final provider = Provider.of<ExpensesProvider>(
                                context,
                                listen: false);
                            provider.deleteExpense(expense.id);
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(SnackBar(
                                content: Text('"${expense.title}" deleted'),
                                backgroundColor: AppColors.textPrimary,
                                duration: const Duration(seconds: 3),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  textColor: AppColors.amber,
                                  onPressed: () => provider.addExpense(expense),
                                ),
                              ));
                          },
                          child: _ExpenseTile(
                            expense: expenses[index],
                            onTap: () =>
                                _openEditScreen(context, expenses[index]),
                          ),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddScreen(context),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        icon: const Icon(Icons.add),
        label: const Text('Add Expense',
            style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ─── Screen 2: Buy List ───────────────────────────────────────────────────────

class BuyListScreen extends StatelessWidget {
  const BuyListScreen({super.key});

  void _showAddDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text('Add to Buy List',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 16),
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Item name',
                hintText: 'e.g. Bag of rice',
                prefixIcon:
                    Icon(Icons.shopping_bag_outlined, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Estimated cost',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 14, right: 8),
                  child: Text('₱',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary)),
                ),
                prefixIconConstraints:
                    BoxConstraints(minWidth: 0, minHeight: 0),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () {
                final title = titleCtrl.text.trim();
                final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
                if (title.isEmpty) return;
                Provider.of<ExpensesProvider>(ctx, listen: false)
                    .addBuyItem(BuyItem(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  title: title,
                  estimatedCost: amount,
                ));
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.add),
              label: const Text('Add Item'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Buy List',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            // ✅ FIXED: replaced Navigator.pushNamed with Navigator.push
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Consumer<ExpensesProvider>(
        builder: (context, provider, _) {
          final items = provider.buyList;

          return Column(
            children: [
              // ── Buy List Summary Banner ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                decoration: const BoxDecoration(color: AppColors.primary),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Items to Buy',
                            style: TextStyle(
                                fontSize: 13, color: Color(0xFFB9F6CA))),
                        const SizedBox(height: 2),
                        Text(
                          '${provider.pendingItems} pending',
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.onPrimary),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Est. Total',
                            style: TextStyle(
                                fontSize: 13, color: Color(0xFFB9F6CA))),
                        const SizedBox(height: 2),
                        Text(
                          '₱${provider.estimatedTotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.onPrimary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── List ──
              Expanded(
                child: items.isEmpty
                    ? const _EmptyState(
                        icon: Icons.shopping_cart_outlined,
                        title: 'Your buy list is empty',
                        subtitle: 'Tap + to add items to buy',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _BuyItemTile(
                            item: item,
                            onToggle: () => provider.toggleBuyItem(item.id),
                            onDelete: () => provider.deleteBuyItem(item.id),
                            onMoveToExpenses: () async {
                              await provider.moveToExpenses(item);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(SnackBar(
                                    content: Text(
                                        '"${item.title}" added to expenses'),
                                    backgroundColor: AppColors.income,
                                    duration: const Duration(seconds: 3),
                                  ));
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(context),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        icon: const Icon(Icons.add),
        label: const Text('Add Item',
            style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ─── Buy Item Tile ────────────────────────────────────────────────────────────

class _BuyItemTile extends StatelessWidget {
  final BuyItem item;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onMoveToExpenses;

  const _BuyItemTile({
    required this.item,
    required this.onToggle,
    required this.onDelete,
    required this.onMoveToExpenses,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: item.bought
                ? AppColors.income.withOpacity(0.4)
                : const Color(0xFFE0E0E0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Checkbox
            GestureDetector(
              onTap: onToggle,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: item.bought ? AppColors.income : Colors.transparent,
                  border: Border.all(
                      color: item.bought
                          ? AppColors.income
                          : AppColors.textSecondary,
                      width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: item.bought
                    ? const Icon(Icons.check, color: Colors.white, size: 18)
                    : null,
              ),
            ),
            const SizedBox(width: 12),

            // Title + cost
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: item.bought
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      decoration:
                          item.bought ? TextDecoration.lineThrough : null,
                      decorationColor: AppColors.textSecondary,
                    ),
                  ),
                  if (item.estimatedCost > 0)
                    Text(
                      '≈ ₱${item.estimatedCost.toStringAsFixed(2)}',
                      style: TextStyle(
                          fontSize: 12,
                          color: item.bought
                              ? AppColors.textSecondary
                              : AppColors.income),
                    ),
                ],
              ),
            ),

            // Action buttons
            if (!item.bought)
              // Move to Expenses button
              IconButton(
                tooltip: 'Add to Expenses',
                icon: const Icon(Icons.move_down_rounded,
                    color: AppColors.primary, size: 22),
                onPressed: onMoveToExpenses,
              ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline,
                  color: AppColors.expense, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Total Banner (Expenses) ──────────────────────────────────────────────────

class _TotalBanner extends StatelessWidget {
  final ExpensesProvider provider;
  const _TotalBanner({required this.provider});

  Color get _barColor {
    switch (provider.budgetStatus) {
      case BudgetStatus.over:
        return AppColors.expense;
      case BudgetStatus.warning:
        return AppColors.amber;
      default:
        return AppColors.income;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      decoration: const BoxDecoration(color: AppColors.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total Expenses',
              style: TextStyle(
                  fontSize: 13, color: Color(0xFFB9F6CA), letterSpacing: 0.8)),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            transitionBuilder: (child, anim) =>
                FadeTransition(opacity: anim, child: child),
            child: Text(
              '₱${provider.total.toStringAsFixed(2)}',
              key: ValueKey(provider.total),
              style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: AppColors.onPrimary),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${provider.expenses.length} expense${provider.expenses.length == 1 ? '' : 's'}',
            style: const TextStyle(fontSize: 12, color: Color(0xFFB9F6CA)),
          ),

          // ── Budget Bar ──
          if (provider.hasBudget) ...[
            const SizedBox(height: 16),
            const Divider(color: Color(0x33FFFFFF), height: 1),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Monthly Budget',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB9F6CA))),
                Text(
                  provider.budgetStatus == BudgetStatus.over
                      ? '⚠ Over by ₱${(provider.total - provider.budget).toStringAsFixed(2)}'
                      : '₱${provider.remaining.toStringAsFixed(2)} left',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: provider.budgetStatus == BudgetStatus.over
                          ? AppColors.expense
                          : provider.budgetStatus == BudgetStatus.warning
                              ? AppColors.amber
                              : const Color(0xFFB9F6CA)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Container(height: 10, color: Colors.white.withOpacity(0.2)),
                  LayoutBuilder(
                    builder: (context, constraints) => AnimatedContainer(
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      height: 10,
                      width: constraints.maxWidth * provider.budgetPercent,
                      decoration: BoxDecoration(
                        color: _barColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(provider.budgetPercent * 100).toStringAsFixed(0)}% used',
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFFB9F6CA)),
                ),
                Text(
                  'Budget: ₱${provider.budget.toStringAsFixed(2)}',
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFFB9F6CA)),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0x33FFFFFF), height: 1),
            const SizedBox(height: 10),
            const Text(
              'No budget set — go to Settings to set one',
              style: TextStyle(fontSize: 12, color: Color(0x99FFFFFF)),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  State<_EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<_EmptyState> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) setState(() => _opacity = 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _opacity,
      duration: const Duration(milliseconds: 600),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(40),
              ),
              child: Icon(widget.icon, size: 40, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 6),
            Text(widget.subtitle,
                style: const TextStyle(
                    fontSize: 14, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

// ─── Expense Tile ─────────────────────────────────────────────────────────────

class _ExpenseTile extends StatefulWidget {
  final Expense expense;
  final VoidCallback onTap;

  const _ExpenseTile({required this.expense, required this.onTap});

  @override
  State<_ExpenseTile> createState() => _ExpenseTileState();
}

class _ExpenseTileState extends State<_ExpenseTile> {
  bool _pressed = false;

  String _formatDate(DateTime date) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${m[date.month - 1]} ${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        transform: Matrix4.identity()..scale(_pressed ? 0.97 : 1.0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE0E0E0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(Icons.receipt_outlined,
                    color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.expense.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            color: AppColors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(_formatDate(widget.expense.date),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Text(
                '₱${widget.expense.amount.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.expense),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Screen: Add / Edit Expense ───────────────────────────────────────────────

class AddEditExpenseScreen extends StatefulWidget {
  final Expense? existing;
  const AddEditExpenseScreen({super.key, this.existing});

  @override
  State<AddEditExpenseScreen> createState() => _AddEditExpenseScreenState();
}

class _AddEditExpenseScreenState extends State<AddEditExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _titleController =
        TextEditingController(text: widget.existing?.title ?? '');
    _amountController = TextEditingController(
      text: widget.existing != null
          ? widget.existing!.amount.toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final expense = Expense(
      id: widget.existing?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      amount: double.parse(_amountController.text.trim()),
      date: widget.existing?.date ?? DateTime.now(),
    );
    Navigator.pop(context, expense);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(_isEditing ? 'Edit Expense' : 'Add Expense')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.only(bottom: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(36),
                ),
                child: Icon(
                  _isEditing ? Icons.edit_note : Icons.add_circle_outline,
                  size: 36,
                  color: AppColors.primary,
                ),
              ),
              Text(
                _isEditing ? 'Update your expense' : 'Enter expense details',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 28),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. Palengke',
                  prefixIcon:
                      Icon(Icons.label_outline, color: AppColors.primary),
                ),
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: AppColors.textPrimary),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Title cannot be empty'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  hintText: 'e.g. 850.00',
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(left: 14, right: 8),
                    child: Text('₱',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary)),
                  ),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 0, minHeight: 0),
                ),
                style: const TextStyle(color: AppColors.textPrimary),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Amount cannot be empty';
                  }
                  final p = double.tryParse(v.trim());
                  if (p == null) return 'Enter a valid number';
                  if (p <= 0) return 'Amount must be > 0';
                  return null;
                },
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: Text(_isEditing ? 'Update Expense' : 'Save Expense'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, null),
                icon: const Icon(Icons.close),
                label: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Screen: Settings ─────────────────────────────────────────────────────────

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _budgetController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<ExpensesProvider>(context, listen: false);
      provider.fetchExchangeRate();
      if (provider.budget > 0) {
        _budgetController.text = provider.budget.toStringAsFixed(2);
      }
    });
  }

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  void _saveBudget() {
    final text = _budgetController.text.trim();

    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a budget amount')),
      );
      return;
    }

    final value = double.tryParse(text);

    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid number')),
      );
      return;
    }

    if (value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Budget must be greater than 0')),
      );
      return;
    }

    Provider.of<ExpensesProvider>(context, listen: false).setBudget(value);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Budget set to ₱${value.toStringAsFixed(2)}'),
        backgroundColor: AppColors.income,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── App Info ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: const [
                Icon(Icons.account_balance_wallet,
                    size: 48, color: AppColors.onPrimary),
                SizedBox(height: 8),
                Text('Expense Tracker',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.onPrimary)),
                Text('Midterm Edition',
                    style: TextStyle(fontSize: 13, color: Color(0xFFB9F6CA))),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Summary ──
          const _SectionHeader(label: 'Summary'),
          Consumer<ExpensesProvider>(
            builder: (_, p, __) => Column(
              children: [
                _SettingsTile(
                  icon: Icons.receipt_long,
                  label: 'Total Expenses',
                  value: '${p.expenses.length} items',
                ),
                _SettingsTile(
                  icon: Icons.payments,
                  label: 'Total Amount',
                  value: '₱${p.total.toStringAsFixed(2)}',
                  valueColor: AppColors.expense,
                ),
                _SettingsTile(
                  icon: Icons.shopping_cart_outlined,
                  label: 'Buy List Items',
                  value: '${p.pendingItems} pending',
                ),
                if (p.hasBudget)
                  _SettingsTile(
                    icon: Icons.savings_outlined,
                    label: 'Remaining Budget',
                    value: p.remaining >= 0
                        ? '₱${p.remaining.toStringAsFixed(2)}'
                        : '-₱${p.remaining.abs().toStringAsFixed(2)}',
                    valueColor: p.budgetStatus == BudgetStatus.over
                        ? AppColors.expense
                        : p.budgetStatus == BudgetStatus.warning
                            ? AppColors.amber
                            : AppColors.income,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Budget ──
          const _SectionHeader(label: 'Monthly Budget'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE0E0E0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set your monthly spending limit. The progress bar on the home screen will track how close you are.',
                  style:
                      TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _budgetController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Budget Amount',
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 14, right: 8),
                            child: Text('₱',
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary)),
                          ),
                          prefixIconConstraints:
                              BoxConstraints(minWidth: 0, minHeight: 0),
                        ),
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _saveBudget,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 16),
                      ),
                      child: const Text('Save'),
                    ),
                  ],
                ),
                Consumer<ExpensesProvider>(
                  builder: (_, p, __) {
                    if (!p.hasBudget) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
                          Icon(
                            p.budgetStatus == BudgetStatus.over
                                ? Icons.warning_rounded
                                : p.budgetStatus == BudgetStatus.warning
                                    ? Icons.warning_amber_rounded
                                    : Icons.check_circle_outline,
                            size: 16,
                            color: p.budgetStatus == BudgetStatus.over
                                ? AppColors.expense
                                : p.budgetStatus == BudgetStatus.warning
                                    ? AppColors.amber
                                    : AppColors.income,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            p.budgetStatus == BudgetStatus.over
                                ? 'Over budget by ₱${(p.total - p.budget).toStringAsFixed(2)}'
                                : p.budgetStatus == BudgetStatus.warning
                                    ? 'Warning: ${(p.budgetPercent * 100).toStringAsFixed(0)}% used'
                                    : 'On track — ${(p.budgetPercent * 100).toStringAsFixed(0)}% used',
                            style: TextStyle(
                              fontSize: 12,
                              color: p.budgetStatus == BudgetStatus.over
                                  ? AppColors.expense
                                  : p.budgetStatus == BudgetStatus.warning
                                      ? AppColors.amber
                                      : AppColors.income,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── REST API ──
          const _SectionHeader(label: 'Live Exchange Rate (REST API)'),
          Consumer<ExpensesProvider>(
            builder: (_, provider, __) {
              if (provider.loadingApi) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE0E0E0)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.primary),
                      ),
                      SizedBox(width: 12),
                      Text('Fetching exchange rate...',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ],
                  ),
                );
              }

              if (provider.apiError != null) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.expense.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: AppColors.expense.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: AppColors.expense, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(provider.apiError!,
                                style: const TextStyle(
                                    color: AppColors.expense, fontSize: 13)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => provider.fetchExchangeRate(),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                );
              }

              if (provider.rate != null) {
                final rate = provider.rate!;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE0E0E0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.amber.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.currency_exchange,
                              color: AppColors.amber, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('USD → PHP',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.textPrimary)),
                              Text(
                                  '1 USD = ₱${rate.usdToPhp.toStringAsFixed(2)}  •  Updated: ${rate.lastUpdated}',
                                  style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.amber.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('LIVE',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.amber)),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          const SizedBox(height: 20),

          // ── Data ──
          const _SectionHeader(label: 'Data'),
          _SettingsTile(
            icon: Icons.refresh,
            label: 'Refresh Exchange Rate',
            value: 'Fetch from API',
            onTap: () => Provider.of<ExpensesProvider>(context, listen: false)
                .fetchExchangeRate(),
          ),
          _SettingsTile(
            icon: Icons.delete_forever_outlined,
            label: 'Clear All Expenses',
            value: 'Cannot be undone',
            iconColor: AppColors.expense,
            valueColor: AppColors.expense,
            onTap: () => _showClearDialog(context),
          ),
          const SizedBox(height: 20),

          // ── About ──
          const _SectionHeader(label: 'About'),
          const _SettingsTile(
            icon: Icons.storage_outlined,
            label: 'Storage',
            value: 'shared_preferences',
          ),
          const _SettingsTile(
            icon: Icons.api_outlined,
            label: 'API',
            value: 'open.er-api.com',
          ),
          const _SettingsTile(
            icon: Icons.info_outline,
            label: 'Version',
            value: '1.0.0 — Midterm Build',
          ),
        ],
      ),
    );
  }

  void _showClearDialog(BuildContext context) {
    final provider = Provider.of<ExpensesProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Expenses?'),
        content: const Text(
            'This will permanently delete all expenses. Cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () async {
              final ids = provider.expenses.map((e) => e.id).toList();
              for (final id in ids) {
                await provider.deleteExpense(id);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('All expenses cleared.')),
                );
              }
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }
}

// ─── Reusable Widgets ─────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? valueColor;

  const _SettingsTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.iconColor,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E0E0)),
      ),
      child: ListTile(
        leading: Icon(icon, color: iconColor ?? AppColors.primary, size: 22),
        title: Text(label,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary)),
        trailing: Text(value,
            style: TextStyle(
                fontSize: 12, color: valueColor ?? AppColors.textSecondary)),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
