// Pure, stateless financial rules engine for the Finease transaction flow.
// Zero Flutter, zero Firebase — fully unit-testable.
//
// Architecture:
//   FirestoreService   → calls verify() + computeBalanceAdjustment() inside
//                         the Firestore transaction (server-side enforcement).
//   BudgetCheckService → calls verify() for the pre-flight client dialog.
//   AddTransactionPage → reads the verdict to show the correct UI branch.
//
// Three-step verification contract:
//   Step 1  amount <= remainingBudget
//             -> TransactionVerdict.approved
//             -> Deduct from budget. Savings untouched.
//
//   Step 2  amount > remainingBudget
//           AND remainingBudget + savingsBalance >= amount
//             -> TransactionVerdict.awaitingSavingsApproval
//             -> Exhaust budget, cover the rest from savings.
//             -> Requires explicit user confirmation.
//
//   Step 3  amount > remainingBudget + savingsBalance
//             -> TransactionVerdict.blocked
//             -> Hard block: "Insufficient funds in Budget AND Savings."

// ─── Verdict enum ─────────────────────────────────────────────────────────────

/// The outcome of [TransactionEngine.verify].
enum TransactionVerdict {
  /// Amount fits within the remaining budget — proceed immediately.
  approved,

  /// Budget is exceeded but savings can fill the gap — ask the user first.
  awaitingSavingsApproval,

  /// Neither budget nor savings can cover the amount — hard block, no dialog.
  blocked,
}

// ─── Verification result ──────────────────────────────────────────────────────

/// Immutable snapshot describing whether a transaction can proceed and what
/// it will cost in budget vs savings.
class TransactionVerification {
  const TransactionVerification({
    required this.verdict,
    required this.amount,
    required this.remainingBudget,
    required this.savingsBalance,
    required this.savingsRequired,
  });

  final TransactionVerdict verdict;

  /// The transaction amount that was evaluated.
  final double amount;

  /// Effective remaining budget available before this transaction.
  final double remainingBudget;

  /// Combined savings pool (primary + extra) available before this transaction.
  final double savingsBalance;

  /// How much would be drawn from savings if the user approves.
  /// Zero when [verdict] is [TransactionVerdict.approved].
  final double savingsRequired;

  /// Maximum spendable right now: remaining budget + all savings.
  double get totalAvailable => remainingBudget + savingsBalance;

  /// How far short the combined pool falls.
  /// Positive (> 0) only when [verdict] is [TransactionVerdict.blocked].
  double get shortfall =>
      (amount - totalAvailable).clamp(0.0, double.infinity);

  bool get isApproved => verdict == TransactionVerdict.approved;
  bool get requiresSavings =>
      verdict == TransactionVerdict.awaitingSavingsApproval;
  bool get isBlocked => verdict == TransactionVerdict.blocked;
}

// ─── Balance adjustment ────────────────────────────────────────────────────────

/// Immutable record of the exact balance changes produced by a confirmed
/// transaction.  Returned by [TransactionEngine.computeBalanceAdjustment].
class BalanceAdjustment {
  const BalanceAdjustment({
    required this.budgetConsumed,
    required this.savingsConsumed,
    required this.newRemainingBudget,
    required this.newSavingsBalance,
  });

  /// Portion of the transaction that came from the budget allocation.
  final double budgetConsumed;

  /// Portion of the transaction that came from the savings pool.
  final double savingsConsumed;

  /// Remaining budget after this transaction (≥ 0).
  final double newRemainingBudget;

  /// Combined savings balance after this transaction (≥ 0).
  final double newSavingsBalance;
}

// ─── TransactionEngine ────────────────────────────────────────────────────────

/// Stateless financial rules engine.  All methods are static; never instantiate.
class TransactionEngine {
  // Private constructor — this class is purely static.
  const TransactionEngine._();

  // ── Step 1 / 2 / 3: Verification ────────────────────────────────────────────

  /// Evaluates whether [amount] can be spent given the current [remainingBudget]
  /// and [savingsBalance], and returns a [TransactionVerification] that tells
  /// callers exactly what to do next.
  ///
  /// [remainingBudget]:
  ///   • For a budgeted category  → allocatedAmount − alreadySpent (≥ 0)
  ///   • For an unbudgeted expense → current mainBalance (free cash)
  ///
  /// [savingsBalance]:
  ///   Combined primary + extra savings balance.
  static TransactionVerification verify({
    required double amount,
    required double remainingBudget,
    required double savingsBalance,
  }) {
    assert(amount > 0, 'Transaction amount must be positive.');

    final budget = remainingBudget.clamp(0.0, double.infinity);
    final savings = savingsBalance.clamp(0.0, double.infinity);

    // ── Step 1: within budget ─────────────────────────────────────────────────
    if (amount <= budget) {
      return TransactionVerification(
        verdict: TransactionVerdict.approved,
        amount: amount,
        remainingBudget: budget,
        savingsBalance: savings,
        savingsRequired: 0,
      );
    }

    final savingsRequired = amount - budget;

    // ── Step 2: budget exceeded but savings cover the gap ─────────────────────
    if (savingsRequired <= savings) {
      return TransactionVerification(
        verdict: TransactionVerdict.awaitingSavingsApproval,
        amount: amount,
        remainingBudget: budget,
        savingsBalance: savings,
        savingsRequired: savingsRequired,
      );
    }

    // ── Step 3: both budget AND savings insufficient — hard block ─────────────
    return TransactionVerification(
      verdict: TransactionVerdict.blocked,
      amount: amount,
      remainingBudget: budget,
      savingsBalance: savings,
      savingsRequired: savingsRequired,
    );
  }

  // ── Post-approval: balance delta ─────────────────────────────────────────────

  /// Computes the exact balance changes for a confirmed savings-usage
  /// transaction.
  ///
  /// Always exhausts the remaining budget first, then draws the shortfall from
  /// savings — matching the spec: "Deduct the remaining budget to 0, and deduct
  /// the rest of the amount from the Savings."
  ///
  /// Precondition: [verify] must have returned
  /// [TransactionVerdict.awaitingSavingsApproval] (or [approved]) for the same
  /// inputs.  Calling this on a blocked transaction is a programmer error.
  static BalanceAdjustment computeBalanceAdjustment({
    required double amount,
    required double remainingBudget,
    required double savingsBalance,
  }) {
    final budget = remainingBudget.clamp(0.0, double.infinity);
    final savings = savingsBalance.clamp(0.0, double.infinity);

    assert(
      amount <= budget + savings,
      'computeBalanceAdjustment called with insufficient combined funds '
      '(amount=$amount, budget=$budget, savings=$savings). '
      'Always call verify() first and only proceed on approved/awaitingApproval.',
    );

    // Exhaust budget first, then pull the remainder from savings.
    final budgetConsumed = amount.clamp(0.0, budget);
    final savingsConsumed = (amount - budgetConsumed).clamp(0.0, savings);

    return BalanceAdjustment(
      budgetConsumed: budgetConsumed,
      savingsConsumed: savingsConsumed,
      newRemainingBudget: budget - budgetConsumed,
      newSavingsBalance: savings - savingsConsumed,
    );
  }

  // ── Human-readable error messages ────────────────────────────────────────────

  /// The exact error string shown when a transaction is hard-blocked.
  static String blockedMessage(double shortfall) =>
      'Transaction Failed. Insufficient funds in both Budget and Savings '
      'combined. This transaction cannot be completed '
      '(short by PKR ${shortfall.toStringAsFixed(0)}).';

  /// The snackbar message shown when the user cancels the savings dialog.
  static const String canceledMessage =
      'Transaction canceled. Budget exceeded.';
}
