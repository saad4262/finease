import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/budget_check_service.dart';
import '../theme/app_theme.dart';

/// A polished dialog shown when an expense would exceed the monthly category
/// budget.  The user can either cancel or confirm savings withdrawal.
class BudgetExceededDialog extends StatelessWidget {
  const BudgetExceededDialog({super.key, required this.result});

  final BudgetCheckResult result;

  /// Convenience: shows the dialog and returns `true` if the user confirms.
  static Future<bool?> show(
    BuildContext context,
    BudgetCheckResult result,
  ) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BudgetExceededDialog(result: result),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCover = result.canCoverFromSavings;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: _DialogCard(result: result, canCover: canCover),
    );
  }
}

class _DialogCard extends StatelessWidget {
  const _DialogCard({required this.result, required this.canCover});

  final BudgetCheckResult result;
  final bool canCover;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Header(category: result.category),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BudgetBar(result: result),
                const SizedBox(height: 20),
                _BreakdownTable(result: result),
                const SizedBox(height: 16),
                _SavingsRow(result: result),
                const SizedBox(height: 20),
                if (!canCover) ...[
                  _InsufficientSavingsWarning(result: result),
                  const SizedBox(height: 20),
                ],
                _ActionButtons(canCover: canCover),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Header ──────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.category});

  final String category;

  static const _categoryIcons = <String, IconData>{
    'Groceries': Icons.local_grocery_store_rounded,
    'Education': Icons.school_rounded,
    'Electricity': Icons.bolt_rounded,
    'Transport': Icons.directions_car_rounded,
    'Entertainment': Icons.movie_rounded,
    'Healthcare': Icons.health_and_safety_rounded,
    'Savings': Icons.savings_rounded,
    'Others': Icons.category_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final icon = _categoryIcons[category] ?? Icons.category_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFBA1A1A), Color(0xFFE53935)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.warning_amber_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            'Budget Exceeded!',
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.8), size: 14),
              const SizedBox(width: 4),
              Text(
                category,
                style: GoogleFonts.inter(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Budget Progress Bar ──────────────────────────────────────────────────────

class _BudgetBar extends StatelessWidget {
  const _BudgetBar({required this.result});

  final BudgetCheckResult result;

  @override
  Widget build(BuildContext context) {
    final spentFraction = result.budgetAllocated > 0
        ? (result.alreadySpent / result.budgetAllocated).clamp(0.0, 1.0)
        : 0.0;
    final newFraction = result.budgetAllocated > 0
        ? ((result.newAmount) / result.budgetAllocated).clamp(0.0, 1.0)
        : 0.0;
    final combined = (spentFraction + newFraction).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Monthly Budget Used',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            Text(
              '${(result.projectedPercent * 100).toStringAsFixed(0)}%',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.error,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Stack(
              children: [
                // Background
                Container(color: AppTheme.border),
                // Already spent (primary blue)
                FractionallySizedBox(
                  widthFactor: spentFraction,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: AppTheme.cardGradient,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                // New transaction (red overage portion)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: combined,
                    child: Row(
                      children: [
                        Expanded(flex: (spentFraction * 100).round(), child: const SizedBox()),
                        Expanded(
                          flex: (newFraction * 100).round().clamp(1, 100),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.error.withValues(alpha: 0.75),
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _BarLegend(color: AppTheme.primary, label: 'Already spent'),
            _BarLegend(color: AppTheme.error, label: 'This transaction'),
          ],
        ),
      ],
    );
  }
}

class _BarLegend extends StatelessWidget {
  const _BarLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ─── Breakdown Table ──────────────────────────────────────────────────────────

class _BreakdownTable extends StatelessWidget {
  const _BreakdownTable({required this.result});

  final BudgetCheckResult result;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          _Row(
            label: 'Budget Allocated',
            value: result.budgetAllocated,
            color: AppTheme.textPrimary,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(color: AppTheme.border, height: 1),
          ),
          _Row(
            label: 'Already Spent',
            value: result.alreadySpent,
            color: AppTheme.primary,
          ),
          const SizedBox(height: 6),
          _Row(
            label: 'This Transaction',
            value: result.newAmount,
            color: AppTheme.warning,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(color: AppTheme.border, height: 1),
          ),
          _Row(
            label: 'Projected Total',
            value: result.projectedSpend,
            color: AppTheme.error,
            bold: true,
          ),
          const SizedBox(height: 6),
          _Row(
            label: 'Over Budget By',
            value: result.overage,
            prefix: '+',
            color: AppTheme.error,
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    required this.color,
    this.prefix = '',
    this.bold = false,
  });

  final String label;
  final double value;
  final Color color;
  final String prefix;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: bold ? color : AppTheme.textSecondary,
          ),
        ),
        Text(
          '$prefix PKR ${value.toStringAsFixed(0)}',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ─── Savings Row ──────────────────────────────────────────────────────────────

class _SavingsRow extends StatelessWidget {
  const _SavingsRow({required this.result});

  final BudgetCheckResult result;

  @override
  Widget build(BuildContext context) {
    final canCover = result.canCoverFromSavings;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: canCover
            ? AppTheme.success.withValues(alpha: 0.08)
            : AppTheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: canCover
              ? AppTheme.success.withValues(alpha: 0.3)
              : AppTheme.error.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.savings_rounded,
            size: 18,
            color: canCover ? AppTheme.success : AppTheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Savings Available',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          Text(
            'PKR ${result.savingsBalance.toStringAsFixed(0)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: canCover ? AppTheme.success : AppTheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Insufficient Savings Warning ─────────────────────────────────────────────

class _InsufficientSavingsWarning extends StatelessWidget {
  const _InsufficientSavingsWarning({required this.result});

  final BudgetCheckResult result;

  @override
  Widget build(BuildContext context) {
    final shortfall = result.overage - result.savingsBalance;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Savings insufficient by PKR ${shortfall.toStringAsFixed(0)}. '
              'Add income or reduce the expense to proceed.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppTheme.warning,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Action Buttons ───────────────────────────────────────────────────────────

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({required this.canCover});

  final bool canCover;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textSecondary,
              side: const BorderSide(color: AppTheme.border),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: canCover ? () => Navigator.pop(context, true) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.success,
              disabledBackgroundColor: AppTheme.border,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.savings_rounded, size: 16),
                const SizedBox(width: 6),
                Text(
                  'Use Savings',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
