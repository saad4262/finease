import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/budget_check_service.dart';
import '../../services/firestore_service.dart';
import '../../models/transaction.dart';
import '../../services/notification_service.dart';
import '../../services/transaction_engine.dart';
import '../../utils/app_feedback.dart';
import '../../widgets/budget_exceeded_dialog.dart';

/// Restricts the amount field to positive numbers with up to 2 decimal places.
class _CurrencyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    // Reject anything other than digits and a single dot
    if (!RegExp(r'^\d*\.?\d*$').hasMatch(text)) return oldValue;

    // Enforce a maximum of 2 decimal places
    final parts = text.split('.');
    if (parts.length == 2 && parts[1].length > 2) return oldValue;

    // Cap the integer part to prevent absurdly large numbers
    if (parts[0].length > 10) return oldValue;

    return newValue;
  }
}

class AddTransactionPage extends StatefulWidget {
  const AddTransactionPage({super.key});

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage>
    with SingleTickerProviderStateMixin {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String _type = 'expense';
  String _category = 'Groceries';
  bool _saving = false;

  late final AnimationController _anim;
  late final Animation<double> _fadeAnim;

  final List<_Cat> _categories = const [
    _Cat('Education', Icons.school_rounded, Color(0xFF0099CC)),
    _Cat('Groceries', Icons.local_grocery_store_rounded, Color(0xFFFF6B35)),
    _Cat('Electricity', Icons.bolt_rounded, Color(0xFFFF4B5C)),
    _Cat('Transport', Icons.directions_car_rounded, AppTheme.primary),
    _Cat('Entertainment', Icons.movie_rounded, Color(0xFF8B5CF6)),
    _Cat('Healthcare', Icons.health_and_safety_rounded, Color(0xFF06C270)),
    _Cat('Salary', Icons.work_rounded, Color(0xFF06C270)),
    _Cat('Others', Icons.category_rounded, Color(0xFF6B7A99)),
  ];

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(
          'New Transaction',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        backgroundColor: AppTheme.background,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Type Toggle ──────────────────────────────────────────
                _TypeToggle(
                  value: _type,
                  onChanged: (v) {
                    AppFeedback.light();
                    setState(() => _type = v);
                  },
                ),
                const SizedBox(height: 24),

                // ── Amount ───────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _type == 'income'
                          ? [const Color(0xFF059669), const Color(0xFF047857)]
                          : [AppTheme.primary, const Color(0xFF0D8A87)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Amount',
                        style: GoogleFonts.inter(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            'PKR',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: _amountCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                _CurrencyInputFormatter(),
                              ],
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 42,
                                fontWeight: FontWeight.w800,
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                fillColor: Colors.transparent,
                                filled: false,
                                hintText: '0.00',
                                hintStyle: GoogleFonts.plusJakartaSans(
                                  color: Colors.white.withValues(alpha: 0.3),
                                  fontSize: 42,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Enter amount';
                                }
                                final amount = double.tryParse(v);
                                if (amount == null || !amount.isFinite) {
                                  return 'Invalid number';
                                }
                                if (amount <= 0) {
                                  return 'Amount must be greater than zero';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ── Title ────────────────────────────────────────────────
                _FieldLabel('Description'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _titleCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Grocery shopping',
                    prefixIcon: Icon(
                      Icons.edit_note_rounded,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Enter a description' : null,
                ),
                const SizedBox(height: 20),

                // ── Category ─────────────────────────────────────────────
                _FieldLabel('Category'),
                const SizedBox(height: 10),
                _CategoryGrid(
                  categories: _categories,
                  selected: _category,
                  onSelect: (c) {
                    AppFeedback.light();
                    setState(() => _category = c);
                  },
                ),
                const SizedBox(height: 20),

                // ── Note ─────────────────────────────────────────────────
                _FieldLabel('Note (optional)'),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteCtrl,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Add a note...',
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(bottom: 40),
                      child: Icon(
                        Icons.notes_rounded,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),

                // ── Submit ───────────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _type == 'income'
                          ? AppTheme.success
                          : AppTheme.primary,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _type == 'income'
                                    ? Icons.arrow_downward_rounded
                                    : Icons.arrow_upward_rounded,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Save ${_type == 'income' ? 'Income' : 'Expense'}',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      AppFeedback.error();
      return;
    }

    await AppFeedback.medium();
    if (!mounted) return;
    setState(() => _saving = true);

    // Capture before the async gap — keeps BuildContext usage safe.
    final authService = Provider.of<AuthService>(context, listen: false);
    final fs = authService.firestoreService;
    if (fs == null) {
      setState(() => _saving = false);
      _showError('Authentication error. Please sign in again.');
      return;
    }

    final now = DateTime.now();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final transaction = FinancialTransaction(
      id: '',
      title: _titleCtrl.text.trim(),
      amount: amount,
      date: now,
      category: _category,
      type: _type,
    );

    // ── Pre-read the monthly summary BEFORE saving ───────────────────────────
    // We snapshot income/expenses here so we can compute the overspend
    // condition without a post-save race condition on the Firestore stream.
    double snapshotIncome = 0;
    double snapshotExpenses = 0;
    if (_type == 'expense') {
      try {
        final summary = await fs.getMonthlySummary().first;
        snapshotIncome =
            (summary['monthlyIncome'] as num?)?.toDouble() ?? 0;
        snapshotExpenses =
            (summary['totalExpenses'] as num?)?.toDouble() ?? 0;
      } catch (_) {
        // Non-critical — notification simply won't fire if this fails.
      }
    }

    try {
      // ── 1. Pre-flight budget check (expense only) ────────────────────────
      if (_type == 'expense') {
        BudgetCheckResult? checkResult;
        try {
          checkResult = await BudgetCheckService(fs).preflight(
            category: _category,
            amount: amount,
            type: _type,
            date: now,
          );
        } catch (_) {
          // Pre-flight failure is non-critical; proceed without check.
          checkResult = null;
        }

        if (checkResult != null && checkResult.isExceeded) {
          if (!mounted) return;
          setState(() => _saving = false);
          await AppFeedback.warning();
          if (!mounted) return;

          // ── Step 3: hard block — budget + savings both insufficient ────────
          // canCoverFromSavings maps directly to the engine's
          // awaitingSavingsApproval verdict. When false → blocked verdict.
          if (!checkResult.canCoverFromSavings) {
            _showBlockedError(checkResult);
            return;
          }

          // ── Step 2: savings can cover — ask the user ───────────────────────
          final confirmed = await BudgetExceededDialog.show(
            context,
            checkResult,
          );
          if (confirmed != true) {
            // User explicitly chose NOT to use savings.
            _showCanceled();
            return;
          }

          if (!mounted) return;
          setState(() => _saving = true);
          await fs.addTransaction(transaction, allowSavingsWithdrawal: true);
          await AppFeedback.success();

          // ── Notification: budget-exceeded path ──────────────────────────
          // Fire directly here — _checkAndNotifyIncomeCrossed only triggers
          // when INCOME is crossed, which is a separate condition. The user
          // must always see a banner when they confirm a budget overage.
          await NotificationService.showBudgetAlert(
            title: '⚠️ ${checkResult.category} Budget Exceeded',
            body: 'PKR ${checkResult.overage.toStringAsFixed(0)} over budget '
                'was covered from your savings. '
                'Spent PKR ${checkResult.projectedSpend.toStringAsFixed(0)} '
                'of PKR ${checkResult.budgetAllocated.toStringAsFixed(0)} allocated.',
          );

          // Also notify if this simultaneously crossed total income.
          _checkAndNotifyIncomeCrossed(
            income: snapshotIncome,
            previousExpenses: snapshotExpenses,
            newAmount: amount,
            category: _category,
          );

          _showSuccess();
          return;
        }
      }

      // ── 2. Normal transaction (within budget or income) ──────────────────
      await fs.addTransaction(transaction);
      await AppFeedback.success();

      // ── 3. Client-side income-overspend alert ────────────────────────────
      // Uses the snapshot taken BEFORE saving — no post-save race condition.
      // Works fully offline; the Cloud Function handles background push.
      if (_type == 'expense') {
        _checkAndNotifyIncomeCrossed(
          income: snapshotIncome,
          previousExpenses: snapshotExpenses,
          newAmount: amount,
          category: _category,
        );
      }

      _showSuccess();
    } on SavingsUsageRequiredException catch (error) {
      // Safety-net: server-side validation caught overage that pre-flight missed.
      if (!mounted) return;
      setState(() => _saving = false);
      await AppFeedback.warning();
      final approved = await _confirmSavingsUseFallback(error.requiredAmount);
      if (approved != true) return;

      if (!mounted) return;
      setState(() => _saving = true);
      try {
        await fs.addTransaction(transaction, allowSavingsWithdrawal: true);
        await AppFeedback.success();

        // ── Notification: server-side savings fallback path ──────────────
        await NotificationService.showBudgetAlert(
          title: '⚠️ $_category Budget Exceeded',
          body: 'PKR ${amount.toStringAsFixed(0)} expense exceeded your budget '
              'and was covered from savings.',
        );

        // Also notify if this crossed total income.
        _checkAndNotifyIncomeCrossed(
          income: snapshotIncome,
          previousExpenses: snapshotExpenses,
          newAmount: amount,
          category: _category,
        );
        _showSuccess();
      } on FinanceValidationException catch (e) {
        await AppFeedback.error();
        if (mounted) _showError(e.message);
        setState(() => _saving = false);
      }
    } on FinanceValidationException catch (error) {
      await AppFeedback.error();
      if (mounted) _showError(error.message);
      setState(() => _saving = false);
    } catch (e) {
      await AppFeedback.error();
      if (mounted) _showError('Something went wrong. Please try again.');
      setState(() => _saving = false);
    }
  }

  /// Compares projected expenses against income using the snapshot taken
  /// **before** the save and fires a local notification if the new transaction
  /// pushes spending over the recorded monthly income.
  ///
  /// Using a pre-save snapshot avoids the Firestore stream race condition where
  /// the summary document might not yet reflect the just-written transaction.
  void _checkAndNotifyIncomeCrossed({
    required double income,
    required double previousExpenses,
    required double newAmount,
    required String category,
  }) {
    if (income <= 0) return; // No income recorded — nothing to compare against.

    final projectedTotal = previousExpenses + newAmount;
    final wasAlreadyOver = previousExpenses > income;

    // Only notify on the first crossing, not on every subsequent expense.
    if (!wasAlreadyOver && projectedTotal > income) {
      NotificationService.instance.showLocalOverspendAlert(
        totalExpenses: projectedTotal,
        totalIncome: income,
        category: category,
      );
    }
  }

  // ── Step 3 helper: hard-blocked transaction ─────────────────────────────────
  void _showBlockedError(BudgetCheckResult result) {
    if (!mounted) return;
    final shortfall = result.overage - result.savingsBalance;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.block_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                TransactionEngine.blockedMessage(shortfall),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 6),
      ),
    );
  }

  // ── Step 2 helper: user canceled the savings dialog ──────────────────────────
  void _showCanceled() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.cancel_outlined, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Text(TransactionEngine.canceledMessage),
          ],
        ),
        backgroundColor: AppTheme.textSecondary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccess() {
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            const Text('Transaction saved successfully'),
          ],
        ),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Fallback dialog used only when the Firestore transaction itself throws
  /// [SavingsUsageRequiredException] (edge-case where pre-flight data was stale).
  Future<bool?> _confirmSavingsUseFallback(double amount) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.savings_rounded, color: AppTheme.warning),
            const SizedBox(width: 8),
            const Text('Use Savings?'),
          ],
        ),
        content: Text(
          'This expense needs PKR ${amount.toStringAsFixed(0)} from your savings. '
          'Do you want to proceed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.success),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Use Savings'),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _Cat {
  final String name;
  final IconData icon;
  final Color color;
  const _Cat(this.name, this.icon, this.color);
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: AppTheme.textPrimary,
    ),
  );
}

class _TypeToggle extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TypeToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          _ToggleBtn(
            label: 'Expense',
            icon: Icons.arrow_upward_rounded,
            selected: value == 'expense',
            color: AppTheme.error,
            onTap: () => onChanged('expense'),
          ),
          _ToggleBtn(
            label: 'Income',
            icon: Icons.arrow_downward_rounded,
            selected: value == 'income',
            color: AppTheme.success,
            onTap: () => onChanged('income'),
          ),
        ],
      ),
    );
  }
}

class _ToggleBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _ToggleBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : AppTheme.textSecondary,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  final List<_Cat> categories;
  final String selected;
  final ValueChanged<String> onSelect;
  const _CategoryGrid({
    required this.categories,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: categories
          .map(
            (cat) => GestureDetector(
              onTap: () => onSelect(cat.name),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected == cat.name
                      ? cat.color.withValues(alpha: 0.15)
                      : AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected == cat.name ? cat.color : AppTheme.border,
                    width: selected == cat.name ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      cat.icon,
                      color: selected == cat.name
                          ? cat.color
                          : AppTheme.textSecondary,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      cat.name,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected == cat.name
                            ? cat.color
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
