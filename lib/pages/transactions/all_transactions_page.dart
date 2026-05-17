import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../models/transaction.dart';

class AllTransactionsPage extends StatefulWidget {
  const AllTransactionsPage({super.key});

  @override
  State<AllTransactionsPage> createState() => _AllTransactionsPageState();
}

class _AllTransactionsPageState extends State<AllTransactionsPage> {
  String _filter = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fs = Provider.of<AuthService>(context).firestoreService;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildFilterRow(),
          const Divider(height: 1),
          Expanded(
            child: fs != null
                ? StreamBuilder<List<FinancialTransaction>>(
                    stream: fs.getTransactions(),
                    builder: (ctx, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: AppTheme.primary,
                            strokeWidth: 2,
                          ),
                        );
                      }
                      var txns = snap.data ?? [];
                      if (_filter != 'all') {
                        txns = txns.where((t) => t.type == _filter).toList();
                      }
                      if (_searchQuery.isNotEmpty) {
                        txns = txns
                            .where(
                              (t) =>
                                  t.title.toLowerCase().contains(_searchQuery) ||
                                  t.category.toLowerCase().contains(_searchQuery),
                            )
                            .toList();
                      }
                      if (txns.isEmpty) {
                        return _EmptySearch(query: _searchQuery);
                      }
                      final grouped = _groupByDate(txns);
                      return _TransactionList(
                        grouped: grouped,
                        fs: fs,
                      );
                    },
                  )
                : const Center(child: Text('Please log in')),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.surface,
      elevation: 0,
      title: Text(
        'Transactions',
        style: GoogleFonts.inter(
          fontWeight: FontWeight.w800,
          fontSize: 18,
          color: AppTheme.textPrimary,
          letterSpacing: -0.4,
        ),
      ),
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 18,
          color: AppTheme.textPrimary,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: AppTheme.border),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
          boxShadow: AppTheme.softShadow,
        ),
        child: TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
          style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textPrimary),
          decoration: InputDecoration(
            filled: false,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 13,
            ),
            hintText: 'Search by name or category',
            hintStyle: GoogleFonts.inter(
              color: AppTheme.textHint,
              fontSize: 14,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppTheme.textHint,
              size: 20,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppTheme.textHint,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          _FilterChip(
            label: 'All',
            value: 'all',
            selected: _filter == 'all',
            onTap: () => setState(() => _filter = 'all'),
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Income',
            value: 'income',
            selected: _filter == 'income',
            onTap: () => setState(() => _filter = 'income'),
            selectedColor: AppTheme.success,
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Expenses',
            value: 'expense',
            selected: _filter == 'expense',
            onTap: () => setState(() => _filter = 'expense'),
            selectedColor: AppTheme.error,
          ),
        ],
      ),
    );
  }

  static Map<String, List<FinancialTransaction>> _groupByDate(
    List<FinancialTransaction> txns,
  ) {
    final result = <String, List<FinancialTransaction>>{};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    for (final t in txns) {
      final date = DateTime(t.date.year, t.date.month, t.date.day);
      final String label;
      if (date == today) {
        label = 'Today';
      } else if (date == yesterday) {
        label = 'Yesterday';
      } else if (today.difference(date).inDays < 7) {
        label = DateFormat('EEEE').format(date);
      } else {
        label = DateFormat('MMMM d, yyyy').format(date);
      }
      result.putIfAbsent(label, () => []).add(t);
    }
    return result;
  }
}

// ─── Transaction List ─────────────────────────────────────────────────────────

class _TransactionList extends StatelessWidget {
  const _TransactionList({required this.grouped, required this.fs});
  final Map<String, List<FinancialTransaction>> grouped;
  final dynamic fs;

  @override
  Widget build(BuildContext context) {
    final sections = grouped.keys.toList();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: sections.length,
      itemBuilder: (ctx, sIdx) {
        final label = sections[sIdx];
        final items = grouped[label]!;
        final dayTotal = items.fold<double>(
          0,
          (sum, t) => sum + (t.type == 'expense' ? -t.amount : t.amount),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DateHeader(label: label, dayTotal: dayTotal),
            ...items.map(
              (t) => _DismissibleRow(txn: t, fs: fs),
            ),
          ],
        );
      },
    );
  }
}

class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.label, required this.dayTotal});
  final String label;
  final double dayTotal;

  @override
  Widget build(BuildContext context) {
    final isPositive = dayTotal >= 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
              letterSpacing: 0.1,
            ),
          ),
          Text(
            '${isPositive ? '+' : ''}PKR ${dayTotal.abs().toStringAsFixed(0).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isPositive ? AppTheme.success : AppTheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Transaction Row ──────────────────────────────────────────────────────────

const _kCatColors = {
  'Groceries': Color(0xFF0B6B68),
  'Education': Color(0xFF4F46E5),
  'Electricity': Color(0xFFD97706),
  'Transport': Color(0xFF0EA5E9),
  'Entertainment': Color(0xFF8B5CF6),
  'Healthcare': Color(0xFF059669),
  'Salary': Color(0xFF00A878),
  'Others': Color(0xFF6B7A8D),
};

const _kCatIcons = {
  'Groceries': Icons.local_grocery_store_rounded,
  'Education': Icons.school_rounded,
  'Electricity': Icons.bolt_rounded,
  'Transport': Icons.directions_car_rounded,
  'Entertainment': Icons.movie_rounded,
  'Healthcare': Icons.health_and_safety_rounded,
  'Salary': Icons.work_rounded,
  'Others': Icons.category_rounded,
};

class _DismissibleRow extends StatelessWidget {
  const _DismissibleRow({required this.txn, required this.fs});
  final FinancialTransaction txn;
  final dynamic fs;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(txn.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppTheme.error,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Delete',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 20),
          ],
        ),
      ),
      confirmDismiss: (_) async => true,
      onDismissed: (_) {
        fs.deleteTransaction(txn.id);
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text('"${txn.title}" deleted'),
              backgroundColor: AppTheme.charcoal,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'UNDO',
                textColor: AppTheme.secondary,
                onPressed: () => fs.addTransaction(txn),
              ),
            ),
          );
      },
      child: _TransactionRow(txn: txn),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.txn});
  final FinancialTransaction txn;

  @override
  Widget build(BuildContext context) {
    final isIncome = txn.type == 'income';
    final amountColor = isIncome ? AppTheme.success : AppTheme.error;
    final catColor = _kCatColors[txn.category] ?? AppTheme.textSecondary;
    final catIcon = _kCatIcons[txn.category] ?? Icons.category_rounded;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(catIcon, color: catColor, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  txn.title,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: catColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      txn.category,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '·',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textHint,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('h:mm a').format(txn.date),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textHint,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isIncome ? '+' : '-'}PKR ${txn.amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: amountColor,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Filter Chip ──────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
    this.selectedColor = AppTheme.primary,
  });
  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;
  final Color selectedColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? selectedColor.withValues(alpha: 0.10)
              : AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? selectedColor : AppTheme.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? selectedColor : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptySearch extends StatelessWidget {
  const _EmptySearch({required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.border,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 36,
              color: AppTheme.textHint,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            query.isEmpty ? 'No transactions' : 'No results for "$query"',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            query.isEmpty
                ? 'Start by adding your first transaction'
                : 'Try a different search term',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.textHint,
            ),
          ),
        ],
      ),
    );
  }
}
