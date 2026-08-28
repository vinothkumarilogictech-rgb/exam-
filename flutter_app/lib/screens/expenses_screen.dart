import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../app_theme.dart';
import '../models.dart';
import '../services/dio_client.dart';
import '../widgets/common.dart';

class ExpensesScreen extends StatefulWidget {
  final bool openAddOnStart;
  const ExpensesScreen({super.key, this.openAddOnStart = false});

  @override
  State<ExpensesScreen> createState() => ExpensesScreenState();
}

class ExpensesScreenState extends State<ExpensesScreen> {
  final api = DioClient();

  // Tab: 0 = Expenses, 1 = Categories
  int _selectedTab = 0;

  // Expenses state
  List<Expense> _allExpenses = [];
  List<Expense> _filteredExpenses = [];
  List<Branch> _branches = [];
  List<ExpenseCategoryItem> _categories = [];
  bool _isLoading = true;
  String? _errorMessage;

  // Search & Period filter values (Search, Branch, Days / Week / Month)
  final TextEditingController _searchCtrl = TextEditingController();
  int? _selectedBranchId; // null = All Branches
  String _selectedPeriod = 'All'; // 'All', 'Days', 'Week', 'Month'

  // Category tab form controller
  final TextEditingController _newCategoryCtrl = TextEditingController();
  bool _isAddingCategory = false;

  // Calculated stats
  double _totalExpenses = 0.0;
  double _thisMonthExpenses = 0.0;
  double _thisQuarterExpenses = 0.0;
  double _thisYearExpenses = 0.0;

  static const List<String> _paymentModes = [
    'Cash',
    'UPI',
    'Card',
    'Net Banking',
    'Bank Transfer',
    'Cheque',
    'Other',
  ];

  static const List<String> _periodOptions = [
    'All',
    'Days',
    'Week',
    'Month',
  ];

  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.openAddOnStart && !_opened) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => addExpense());
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _newCategoryCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        api.expenses(),
        api.branches(),
        api.expenseCategories(),
      ]);

      final expensesResp = results[0];
      final branchesResp = results[1];
      final categoriesResp = results[2];

      final expensesList = (expensesResp.data['data'] as List? ?? const [])
          .map((x) => Expense.fromMap(Map<String, dynamic>.from(x)))
          .toList();

      final branchesList = (branchesResp.data['data'] as List? ?? const [])
          .map((x) => Branch.fromMap(Map<String, dynamic>.from(x)))
          .toList();

      final categoriesList = (categoriesResp.data['data'] as List? ?? const [])
          .map((x) => ExpenseCategoryItem.fromMap(Map<String, dynamic>.from(x)))
          .where((c) => c.name.trim().toLowerCase() != 'marketing')
          .toList();

      // Sort categories alphabetically A-Z with 'Other' placed at the very end
      categoriesList.sort((a, b) {
        final aIsOther = a.name.trim().toLowerCase() == 'other';
        final bIsOther = b.name.trim().toLowerCase() == 'other';
        if (aIsOther && !bIsOther) return 1;
        if (!aIsOther && bIsOther) return -1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      _allExpenses = expensesList;
      _branches = branchesList;
      _categories = categoriesList;

      _calculateStats(expensesList);
      _applyLocalFilters();

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load data: $e';
        });
      }
    }
  }

  Future<void> reload() => _loadInitialData();

  void _calculateStats(List<Expense> list) {
    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;
    final currentQuarter = (currentMonth - 1) ~/ 3;

    double total = 0.0;
    double month = 0.0;
    double quarter = 0.0;
    double year = 0.0;

    for (final e in list) {
      if (e.status == 'Cancelled') continue;
      total += e.amount;

      DateTime? dt = _parseDate(e.date);
      if (dt != null) {
        if (dt.year == currentYear) {
          year += e.amount;
          if (dt.month == currentMonth) {
            month += e.amount;
          }
          final q = (dt.month - 1) ~/ 3;
          if (q == currentQuarter) {
            quarter += e.amount;
          }
        }
      }
    }

    _totalExpenses = total;
    _thisMonthExpenses = month;
    _thisQuarterExpenses = quarter;
    _thisYearExpenses = year;
  }

  DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      if (raw.contains('T')) {
        return DateTime.parse(raw);
      }
      final parts = raw.trim().split('-');
      if (parts.length >= 3) {
        return DateTime(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2].split(' ')[0]),
        );
      }
    } catch (_) {}
    return null;
  }

  String _formatDateDisplay(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '-';
    final dt = _parseDate(raw);
    if (dt == null) return raw;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${dt.day.toString().padLeft(2, '0')}-${months[dt.month - 1]}-${dt.year}';
  }

  void _applyLocalFilters() {
    final query = _searchCtrl.text.trim().toLowerCase();
    final now = DateTime.now();

    // Bounds for Days (Today)
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    // Bounds for Week (Current Week Monday to Sunday)
    final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));

    // Bounds for Month (Current Month)
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59);

    _filteredExpenses = _allExpenses.where((e) {
      // 1. Branch filter (All Branches or specific branch)
      if (_selectedBranchId != null) {
        if (e.branchId != null && e.branchId != _selectedBranchId) {
          return false;
        }
        if (e.branchId == null) {
          final branchObj = _branches.firstWhere(
            (b) => b.id == _selectedBranchId,
            orElse: () => Branch(id: -1, name: '', address: '', contact: '', region: '', status: ''),
          );
          if (branchObj.id != -1 && e.branch.toLowerCase() != branchObj.name.toLowerCase()) {
            return false;
          }
        }
      }

      // 2. Period Filter: 'All', 'Days' (Today), 'Week', 'Month'
      final dt = _parseDate(e.date);
      if (_selectedPeriod != 'All' && dt != null) {
        if (_selectedPeriod == 'Days') {
          if (dt.isBefore(todayStart) || dt.isAfter(todayEnd)) return false;
        } else if (_selectedPeriod == 'Week') {
          if (dt.isBefore(weekStart) || dt.isAfter(weekEnd)) return false;
        } else if (_selectedPeriod == 'Month') {
          if (dt.isBefore(monthStart) || dt.isAfter(monthEnd)) return false;
        }
      }

      // 3. Search Query (Matches category, description, branch, payment mode, amount)
      if (query.isNotEmpty) {
        final matchCategory = e.category.toLowerCase().contains(query);
        final matchDescription = e.description.toLowerCase().contains(query);
        final matchPaymentMode = e.paymentMode.toLowerCase().contains(query);
        final matchBranch = e.branch.toLowerCase().contains(query);
        final matchAmount = e.amount.toString().contains(query);
        if (!matchCategory && !matchDescription && !matchPaymentMode && !matchBranch && !matchAmount) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  // --- Category Actions ---
  Future<void> _addCategory() async {
    final name = _newCategoryCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter category name')),
      );
      return;
    }

    setState(() => _isAddingCategory = true);
    try {
      await api.createExpenseCategory(name);
      _newCategoryCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Category "$name" created successfully!'),
            backgroundColor: AppColors.green,
          ),
        );
      }
      await reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating category: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isAddingCategory = false);
    }
  }

  Future<void> _toggleCategoryStatus(ExpenseCategoryItem cat) async {
    final newStatus = cat.status == 'Active' ? 'Inactive' : 'Active';
    try {
      await api.toggleExpenseCategory(cat.id, status: newStatus);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Category "${cat.name}" is now $newStatus.'),
            backgroundColor: newStatus == 'Active' ? AppColors.green : Colors.grey[800],
          ),
        );
      }
      await reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating category: $e')),
        );
      }
    }
  }

  // --- Add Expense Modal ---
  Future<void> addExpense() async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    int? branchId = _branches.isNotEmpty ? _branches.first.id : null;
    int? categoryId = _categories.isNotEmpty ? _categories.first.id : null;
    String paymentMode = 'Cash';
    DateTime selectedDate = DateTime.now();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF7C3AED), Color(0xFF5B21B6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Add Expense',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Amount
                const Text(
                  'Amount *',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: '0.00',
                    prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Category Dropdown
                const Text(
                  'Category *',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: categoryId,
                      hint: const Text('Select Category'),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: _categories.map((c) {
                        return DropdownMenuItem<int>(
                          value: c.id,
                          child: Text(c.name),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setSheetState(() => categoryId = val);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Branch Dropdown
                const Text(
                  'Branch',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      value: branchId,
                      hint: const Text('All / Select Branch'),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('- None / General -'),
                        ),
                        ..._branches.map((b) => DropdownMenuItem<int?>(value: b.id, child: Text(b.name))),
                      ],
                      onChanged: (val) {
                        setSheetState(() => branchId = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Payment Mode Dropdown
                const Text(
                  'Payment Mode *',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: paymentMode,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: _paymentModes
                          .map((m) => DropdownMenuItem<String>(value: m, child: Text(m)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setSheetState(() => paymentMode = val);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Date Incurred
                const Text(
                  'Date Incurred',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setSheetState(() => selectedDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month_outlined, size: 20, color: Color(0xFF6B7280)),
                        const SizedBox(width: 10),
                        Text(
                          '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Description Note
                const Text(
                  'Description / Note',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Enter expense note or description',
                    prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF7C3AED),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      final val = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (val <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('Please enter a valid amount')),
                        );
                        return;
                      }

                      final catObj = _categories.firstWhere(
                        (c) => c.id == categoryId,
                        orElse: () => ExpenseCategoryItem(id: 0, name: 'Other', status: 'Active', createdAt: ''),
                      );

                      try {
                        await api.createExpense({
                          'amount': val,
                          'category_id': categoryId,
                          'category': catObj.name,
                          'branch_id': branchId,
                          'payment_mode': paymentMode,
                          'description': noteCtrl.text.trim(),
                          'date_incurred': selectedDate.toIso8601String(),
                          'status': 'Active',
                        });

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Expense added successfully!'),
                                backgroundColor: AppColors.green,
                              ),
                            );
                            reload();
                          }
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      }
                    },
                    child: const Text(
                      'Save Expense',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Edit Expense Modal ---
  Future<void> _editExpense(Expense e) async {
    final amountCtrl = TextEditingController(text: e.amount.toString());
    final noteCtrl = TextEditingController(text: e.description);
    int? branchId = e.branchId;
    int? categoryId = e.categoryId;
    if (categoryId == null && _categories.isNotEmpty) {
      final found = _categories.where((c) => c.name.toLowerCase() == e.category.toLowerCase()).toList();
      if (found.isNotEmpty) categoryId = found.first.id;
    }
    String paymentMode = e.paymentMode.isNotEmpty ? e.paymentMode : 'Cash';
    String status = e.status.isNotEmpty ? e.status : 'Active';
    DateTime selectedDate = _parseDate(e.date) ?? DateTime.now();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.edit_note_rounded,
                        color: Color(0xFF4338CA),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Edit Expense',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Amount
                const Text('Amount *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                const SizedBox(height: 6),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Category
                const Text('Category', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      value: categoryId,
                      items: _categories.map((c) {
                        return DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(c.name),
                        );
                      }).toList(),
                      onChanged: (val) => setSheetState(() => categoryId = val),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Branch
                const Text('Branch', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      value: branchId,
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('- None / General -')),
                        ..._branches.map((b) => DropdownMenuItem<int?>(value: b.id, child: Text(b.name))),
                      ],
                      onChanged: (val) => setSheetState(() => branchId = val),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Payment Mode & Status Row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Payment Mode', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9FAFB),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: paymentMode,
                                items: _paymentModes
                                    .map((m) => DropdownMenuItem<String>(value: m, child: Text(m)))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setSheetState(() => paymentMode = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Status', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9FAFB),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: status,
                                items: const [
                                  DropdownMenuItem(value: 'Active', child: Text('Active')),
                                  DropdownMenuItem(value: 'Cancelled', child: Text('Cancelled')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setSheetState(() => status = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Date Incurred
                const Text('Date Incurred', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setSheetState(() => selectedDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month_outlined, size: 20, color: Color(0xFF6B7280)),
                        const SizedBox(width: 10),
                        Text(
                          '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Description
                const Text('Description', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF4B5563))),
                const SizedBox(height: 6),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Save Updates Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF4338CA),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      final val = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (val <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('Please enter a valid amount')),
                        );
                        return;
                      }

                      final catObj = _categories.firstWhere(
                        (c) => c.id == categoryId,
                        orElse: () => ExpenseCategoryItem(id: 0, name: e.category, status: 'Active', createdAt: ''),
                      );

                      try {
                        await api.updateExpense(e.id, {
                          'amount': val,
                          'category_id': categoryId,
                          'category': catObj.name,
                          'branch_id': branchId,
                          'payment_mode': paymentMode,
                          'description': noteCtrl.text.trim(),
                          'date_incurred': selectedDate.toIso8601String(),
                          'status': status,
                        });

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Expense updated successfully!'),
                                backgroundColor: AppColors.green,
                              ),
                            );
                            reload();
                          }
                        }
                      } catch (err) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Error: $err')),
                          );
                        }
                      }
                    },
                    child: const Text('Update Expense', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- View Expense Detail Modal ---
  void _viewExpense(Expense e) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        color: Color(0xFF5B21B6),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Expense Details',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: e.status == 'Cancelled' ? const Color(0xFFFEE2E2) : const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    e.status,
                    style: TextStyle(
                      color: e.status == 'Cancelled' ? const Color(0xFFDC2626) : const Color(0xFF5B21B6),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF3F4F6)),
              ),
              child: Column(
                children: [
                  _detailRow('Amount', '₹${e.amount.toStringAsFixed(2)}', isBold: true, fontSize: 18),
                  const Divider(height: 20, color: Color(0xFFE5E7EB)),
                  _detailRow('Category', e.category),
                  const SizedBox(height: 8),
                  _detailRow('Date', _formatDateDisplay(e.date)),
                  const SizedBox(height: 8),
                  _detailRow('Branch', e.branch.isNotEmpty ? e.branch : '-'),
                  const SizedBox(height: 8),
                  _detailRow('Payment Mode', e.paymentMode.isNotEmpty ? e.paymentMode : '-'),
                  if (e.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _detailRow('Description', e.description),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Close'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF7C3AED),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _editExpense(e);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool isBold = false, double fontSize = 14}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF6B7280), fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: const Color(0xFF111827),
              fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
              fontSize: fontSize,
            ),
          ),
        ),
      ],
    );
  }

  // --- PDF Export ---
  Future<void> _exportPdf() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Expense Management Report', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
                  pw.Text(_formatDateDisplay(DateTime.now().toIso8601String()), style: const pw.TextStyle(fontSize: 12)),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Total Expenses: Rs ${_totalExpenses.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text('Total Records: ${_filteredExpenses.length}', style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
            pw.SizedBox(height: 14),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Branch', 'Category', 'Amount (Rs)', 'Payment Mode', 'Status'],
              data: _filteredExpenses.map((e) {
                return [
                  _formatDateDisplay(e.date),
                  e.branch.isNotEmpty ? e.branch : '-',
                  e.category,
                  e.amount.toStringAsFixed(2),
                  e.paymentMode,
                  e.status,
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF5B2A86)),
              cellAlignment: pw.Alignment.centerLeft,
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
              ),
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'expense_report_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  // --- Excel / CSV Export ---
  Future<void> _exportExcel() async {
    final buffer = StringBuffer();
    buffer.writeln('Date,Branch,Category,Amount,Payment Mode,Status,Description');

    for (final e in _filteredExpenses) {
      final date = _formatDateDisplay(e.date);
      final branch = '"${e.branch.replaceAll('"', '""')}"';
      final cat = '"${e.category.replaceAll('"', '""')}"';
      final amt = e.amount.toStringAsFixed(2);
      final pm = '"${e.paymentMode.replaceAll('"', '""')}"';
      final st = '"${e.status.replaceAll('"', '""')}"';
      final desc = '"${e.description.replaceAll('"', '""')}"';
      buffer.writeln('$date,$branch,$cat,$amt,$pm,$st,$desc');
    }

    final bytes = Uint8List.fromList(buffer.toString().codeUnits);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'expense_export_${DateTime.now().millisecondsSinceEpoch}.csv',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        title: const Text(
          'Expense Management',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 22,
            color: Color(0xFF2E1065),
          ),
        ),
        actions: [
          IconButton(
            onPressed: reload,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF5B2A86)),
          ),
        ],
      ),
      body: _isLoading
          ? const LoadingView()
          : _errorMessage != null
              ? ErrorView(message: _errorMessage!, onRetry: reload)
              : RefreshIndicator(
                  color: const Color(0xFF7C3AED),
                  onRefresh: reload,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Tabs selector (Expenses & Categories ONLY)
                        _buildTabSelector(),
                        const SizedBox(height: 16),

                        // Switch Tab View
                        if (_selectedTab == 0) _buildExpensesTab() else _buildCategoriesTab(),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
    );
  }

  // --- Top Tabs Pill Row ---
  Widget _buildTabSelector() {
    return Row(
      children: [
        _tabButton(label: 'Expenses', index: 0),
        const SizedBox(width: 8),
        _tabButton(label: 'Categories', index: 1),
      ],
    );
  }

  Widget _tabButton({required String label, required int index}) {
    final isSelected = _selectedTab == index;
    return InkWell(
      onTap: () {
        setState(() => _selectedTab = index);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF5B2A86) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? const Color(0xFF5B2A86) : const Color(0xFFDDD6FE),
            width: 1.2,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF5B2A86).withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  )
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF5B2A86),
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: EXPENSES TAB
  // ==========================================
  Widget _buildExpensesTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Manage and track branch-wise expenses.',
          style: TextStyle(
            color: Color(0xFF6B7280),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 16),

        // 1. Clean Search & Branch / Period Bar (At TOP)
        _buildSearchAndPeriodBar(),
        const SizedBox(height: 20),

        // 2. Summary Metric Cards
        _buildSummaryGrid(),
        const SizedBox(height: 20),

        // 3. Data Table / List
        _buildExpensesTable(),
      ],
    );
  }

  // Summary Metrics Grid / Row
  Widget _buildSummaryGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 650;
        if (isWide) {
          return Row(
            children: [
              Expanded(child: _metricCard('TOTAL EXPENSES', _totalExpenses, const Color(0xFF7C3AED))),
              const SizedBox(width: 12),
              Expanded(child: _metricCard('THIS MONTH', _thisMonthExpenses, const Color(0xFF7C3AED))),
              const SizedBox(width: 12),
              Expanded(child: _metricCard('THIS QUARTER', _thisQuarterExpenses, const Color(0xFF7C3AED))),
              const SizedBox(width: 12),
              Expanded(child: _metricCard('THIS YEAR', _thisYearExpenses, const Color(0xFFEC4899))),
            ],
          );
        } else {
          return GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.85,
            children: [
              _metricCard('TOTAL EXPENSES', _totalExpenses, const Color(0xFF7C3AED)),
              _metricCard('THIS MONTH', _thisMonthExpenses, const Color(0xFF7C3AED)),
              _metricCard('THIS QUARTER', _thisQuarterExpenses, const Color(0xFF7C3AED)),
              _metricCard('THIS YEAR', _thisYearExpenses, const Color(0xFFEC4899)),
            ],
          );
        }
      },
    );
  }

  Widget _metricCard(String title, double amount, Color accentColor) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: accentColor, width: 4),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  amount.toStringAsFixed(2),
                  style: const TextStyle(
                    color: Color(0xFF111827),
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Clean Search & Period / Branch Bar (Replaces bulky filter box)
  Widget _buildSearchAndPeriodBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Search Bar (Full width input like Image 2)
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(Icons.search, size: 20, color: Color(0xFF64748B)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(_applyLocalFilters),
                    style: const TextStyle(fontSize: 13.5, color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      hintText: 'Search branch by name or location...',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 16, color: Color(0xFF64748B)),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(_applyLocalFilters);
                    },
                  ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Branch Dropdown & Period Chips (All, Days, Week, Month)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              // Branch Selector Dropdown
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    value: _selectedBranchId,
                    hint: const Text('All Branches', style: TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600)),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF64748B)),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All Branches')),
                      ..._branches.map((b) => DropdownMenuItem<int?>(value: b.id, child: Text(b.name))),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedBranchId = val;
                        _applyLocalFilters();
                      });
                    },
                  ),
                ),
              ),

              // Period Pills: All, Days (Today), Week, Month
              Row(
                mainAxisSize: MainAxisSize.min,
                children: _periodOptions.map((period) {
                  final isSelected = _selectedPeriod == period;
                  return Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _selectedPeriod = period;
                          _applyLocalFilters();
                        });
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF5B2A86) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF5B2A86) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Text(
                          period == 'Days' ? 'Days (Today)' : period,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? Colors.white : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),

          // 3. Action Buttons: Export PDF, Export Excel, + Add Expense (Clean & No Overflow)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Export PDF
              InkWell(
                onTap: _exportPdf,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFC4B5FD)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.picture_as_pdf_rounded, size: 14, color: Color(0xFF5B21B6)),
                      SizedBox(width: 5),
                      Text(
                        'Export PDF',
                        style: TextStyle(
                          color: Color(0xFF5B21B6),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Export Excel
              InkWell(
                onTap: _exportExcel,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFC4B5FD)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.table_chart_rounded, size: 14, color: Color(0xFF5B21B6)),
                      SizedBox(width: 5),
                      Text(
                        'Export Excel',
                        style: TextStyle(
                          color: Color(0xFF5B21B6),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // + Add Expense
              InkWell(
                onTap: addExpense,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFF5B21B6)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 15, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Add Expense',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Data Table of Expenses
  Widget _buildExpensesTable() {
    if (_filteredExpenses.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(color: Color(0x08000000), blurRadius: 10, offset: Offset(0, 2)),
          ],
        ),
        child: Column(
          children: [
            Icon(Icons.receipt_long_outlined, size: 54, color: Colors.grey[300]),
            const SizedBox(height: 12),
            const Text(
              'No expenses found',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF4B5563)),
            ),
            const SizedBox(height: 4),
            const Text(
              'Try changing your search term or period filter',
              style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF7F2FA)),
          headingTextStyle: const TextStyle(
            color: Color(0xFF7C3AED),
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
          dataTextStyle: const TextStyle(
            color: Color(0xFF374151),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          horizontalMargin: 18,
          columnSpacing: 22,
          columns: const [
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Branch')),
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Amount')),
            DataColumn(label: Text('Payment Mode')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Center(child: Text('Actions'))),
          ],
          rows: _filteredExpenses.map((e) {
            final isCancelled = e.status == 'Cancelled';
            return DataRow(
              cells: [
                DataCell(Text(_formatDateDisplay(e.date))),
                DataCell(Text(e.branch.isNotEmpty ? e.branch : '-')),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      e.category,
                      style: const TextStyle(
                        color: Color(0xFF5B21B6),
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    e.amount.toStringAsFixed(2),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF111827)),
                  ),
                ),
                DataCell(Text(e.paymentMode.isNotEmpty ? e.paymentMode : '-')),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: isCancelled ? const Color(0xFFFEE2E2) : const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      e.status.isNotEmpty ? e.status : 'Active',
                      style: TextStyle(
                        color: isCancelled ? const Color(0xFFDC2626) : const Color(0xFF5B21B6),
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => _viewExpense(e),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE9FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'View',
                            style: TextStyle(
                              color: Color(0xFF5B21B6),
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _editExpense(e),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Edit',
                            style: TextStyle(
                              color: Color(0xFF4338CA),
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 2: CATEGORIES TAB (Image 2 design)
  // ==========================================
  Widget _buildCategoriesTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 750;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: _buildAddCategoryPanel()),
              const SizedBox(width: 18),
              Expanded(flex: 3, child: _buildCategoriesPanel()),
            ],
          );
        } else {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAddCategoryPanel(),
              const SizedBox(height: 18),
              _buildCategoriesPanel(),
            ],
          );
        }
      },
    );
  }

  // Left Card: Add Category
  Widget _buildAddCategoryPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add Category',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF5B2A86),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'CATEGORY NAME *',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF475569),
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newCategoryCtrl,
            decoration: InputDecoration(
              hintText: 'e.g. Travel',
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF5B2A86),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 2,
            ),
            onPressed: _isAddingCategory ? null : _addCategory,
            icon: _isAddingCategory
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.add, size: 18),
            label: const Text(
              'Add Category',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }

  // Right Card: Categories Table
  Widget _buildCategoriesPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 18, 18, 12),
            child: Text(
              'Categories',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1E293B),
              ),
            ),
          ),
          // Purple Header Row
          Container(
            color: const Color(0xFF5B2A86),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: const Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'Name',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Status',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Actions',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),

          // Categories List
          if (_categories.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28.0),
              child: Center(
                child: Text('No categories yet.', style: TextStyle(color: Color(0xFF94A3B8))),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _categories.length,
              separatorBuilder: (ctx, i) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (ctx, i) {
                final cat = _categories[i];
                final isInactive = cat.status == 'Inactive';
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Row(
                    children: [
                      // Name
                      Expanded(
                        flex: 3,
                        child: Text(
                          cat.name,
                          style: const TextStyle(
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),

                      // Status
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: isInactive ? const Color(0xFFFEE2E2) : const Color(0xFFEDE9FE),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              cat.status,
                              style: TextStyle(
                                color: isInactive ? const Color(0xFFDC2626) : const Color(0xFF5B21B6),
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Action (Deactivate / Activate)
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: InkWell(
                            onTap: () => _toggleCategoryStatus(cat),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                cat.status == 'Active' ? 'Deactivate' : 'Activate',
                                style: const TextStyle(
                                  color: Color(0xFF4338CA),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}