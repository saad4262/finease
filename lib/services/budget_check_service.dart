import 'firestore_service.dart';

/// The result of a pre-flight budget check for a single expense transaction.
class BudgetCheckResult {
  const BudgetCheckResult({
    required this.isExceeded,
    required this.category,
    required this.budgetAllocated,
    required this.alreadySpent,
    required this.newAmount,
    required this.overage,
    required this.savingsBalance,
  });

  /// True when adding [newAmount] to [alreadySpent] would exceed [budgetAllocated].
  final bool isExceeded;

  final String category;

  /// Total PKR budgeted for [category] this month (0 = no budget set).
  final double budgetAllocated;

  /// PKR already spent in [category] this month.
  final double alreadySpent;

  /// The expense amount the user is about to add.
  final double newAmount;

  /// How much the transaction overshoots the budget (0 when not exceeded).
  final double overage;

  /// Combined `savingsBalance + extraSavingsBalance` available to the user.
  final double savingsBalance;

  /// Whether savings cover the entire overage.
  bool get canCoverFromSavings => savingsBalance >= overage;

  /// Projected total spend after this transaction.
  double get projectedSpend => alreadySpent + newAmount;

  /// Percentage the projected spend represents of the allocated budget.
  double get projectedPercent =>
      budgetAllocated > 0 ? (projectedSpend / budgetAllocated).clamp(0, 2) : 0;

  /// Convenience: a "no-issue" result for income or categories without budgets.
  factory BudgetCheckResult.noIssue() => const BudgetCheckResult(
    isExceeded: false,
    category: '',
    budgetAllocated: 0,
    alreadySpent: 0,
    newAmount: 0,
    overage: 0,
    savingsBalance: 0,
  );
}

/// Runs a client-side budget pre-flight check before writing to Firestore.
///
/// This avoids relying solely on the Firestore transaction exception path; the
/// UI can show a rich dialog BEFORE the write attempt.
class BudgetCheckService {
  const BudgetCheckService(this._fs);

  final FirestoreService _fs;

  /// Returns a [BudgetCheckResult] describing whether this expense would
  /// exceed the monthly category budget and how much savings would be needed.
  ///
  /// Always returns [BudgetCheckResult.noIssue] for income transactions.
  Future<BudgetCheckResult> preflight({
    required String category,
    required double amount,
    required String type,
    required DateTime date,
  }) async {
    if (type != 'expense' || amount <= 0) return BudgetCheckResult.noIssue();

    final monthKey =
        '${date.year}-${date.month.toString().padLeft(2, '0')}';

    // Fetch monthly summary and budget plans in parallel.
    final results = await Future.wait([
      _fs.getMonthlySummary(monthKey: monthKey).first,
      _fs.getBudgetPlans(monthKey: monthKey).first,
    ]);

    final summary = results[0] as Map<String, dynamic>;
    final budgets = results[1] as List;

    // Sum all budget allocations for this category.
    final categoryBudget = budgets.fold<double>(
      0,
      (total, b) {
        if (b.category == category) return total + (b.allocatedAmount as double);
        return total;
      },
    );

    // No budget set → nothing to check.
    if (categoryBudget <= 0) return BudgetCheckResult.noIssue();

    final categorySpentMap =
        (summary['categorySpent'] as Map<String, dynamic>?) ?? {};
    final alreadySpent = (categorySpentMap[category] ?? 0.0).toDouble();
    final projected = alreadySpent + amount;

    if (projected <= categoryBudget) return BudgetCheckResult.noIssue();

    final savingsBalance =
        (summary['savingsBalance'] ?? 0.0).toDouble() +
        (summary['extraSavingsBalance'] ?? 0.0).toDouble();

    return BudgetCheckResult(
      isExceeded: true,
      category: category,
      budgetAllocated: categoryBudget,
      alreadySpent: alreadySpent,
      newAmount: amount,
      overage: projected - categoryBudget,
      savingsBalance: savingsBalance,
    );
  }
}
