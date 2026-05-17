import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/budget_plan.dart';
import '../../models/saving_goal.dart';
import '../../models/transaction.dart';
import '../../app_constants.dart';
import '../../models/app_config.dart';
import '../../services/app_config_service.dart';
import '../../services/ai_service.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_feedback.dart';
import '../../utils/currency_utils.dart';
import '../../widgets/shimmer_loader.dart';

class AIBudgetAdvisorPage extends StatefulWidget {
  const AIBudgetAdvisorPage({super.key});

  @override
  State<AIBudgetAdvisorPage> createState() => _AIBudgetAdvisorPageState();
}

class _AIBudgetAdvisorPageState extends State<AIBudgetAdvisorPage> {
  final AIService _aiService = AIService();

  String get _monthKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final firestoreService = context.watch<AuthService>().firestoreService;

    if (firestoreService == null) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: StreamBuilder<List<FinancialTransaction>>(
        stream: firestoreService.getTransactions(),
        builder: (context, transactionSnapshot) {
          if (transactionSnapshot.connectionState == ConnectionState.waiting) {
            return _buildShimmer();
          }

          final transactions =
              transactionSnapshot.data ?? const <FinancialTransaction>[];
          final monthlyTransactions = transactions
              .where((txn) => _sameMonth(txn.date, DateTime.now()))
              .toList();

          return StreamBuilder<List<SavingGoal>>(
            stream: firestoreService.getSavingGoals(),
            builder: (context, goalsSnapshot) {
              final goals = goalsSnapshot.data ?? const <SavingGoal>[];

              return StreamBuilder<List<BudgetPlan>>(
                stream: firestoreService.getBudgetPlans(monthKey: _monthKey),
                builder: (context, budgetSnapshot) {
                  final budgets =
                      budgetSnapshot.data ?? const <BudgetPlan>[];
                  final analytics = _BudgetAnalytics.from(
                    budgets,
                    monthlyTransactions,
                    goals,
                  );

                  return SafeArea(
                    child: CustomScrollView(
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        // ── Header ───────────────────────────────────────────
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        AppFeedback.light();
                                        Navigator.pop(context);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppTheme.surface,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: AppTheme.border,
                                          ),
                                          boxShadow: AppTheme.softShadow,
                                        ),
                                        child: const Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          size: 16,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Budget Advisor',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          'AI-powered monthly planning',
                                          style: GoogleFonts.inter(
                                            fontSize: 13,
                                            color: AppTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        SliverPadding(
                          padding:
                              const EdgeInsets.fromLTRB(20, 20, 20, 120),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              // ── Summary Hero Card ─────────────────────────
                              _SummaryCard(analytics: analytics),
                              const SizedBox(height: 28),

                              // ── Budget Plans ──────────────────────────────
                              _SectionHeader(
                                title: "This Month's Budgets",
                                action: _AddButton(
                                  onTap: () => _showBudgetEditor(
                                    context,
                                    firestoreService,
                                    budgets: budgets,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (budgets.isEmpty)
                                _EmptyBudgetState(
                                  onCreate: () => _showBudgetEditor(
                                    context,
                                    firestoreService,
                                    budgets: budgets,
                                  ),
                                )
                              else
                                ...budgets.map(
                                  (budget) => Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _BudgetPlanCard(
                                      budget: budget,
                                      spent: analytics.spentForCategory(
                                        budget.category,
                                      ),
                                      onEdit: () => _showBudgetEditor(
                                        context,
                                        firestoreService,
                                        budgets: budgets,
                                      ),
                                      onDelete: () {
                                        AppFeedback.warning();
                                        firestoreService
                                            .deleteBudgetPlan(budget.id);
                                      },
                                    ),
                                  ),
                                ),

                              const SizedBox(height: 28),

                              // ── Budget Health Metrics ─────────────────────
                              const _SectionHeader(title: 'Budget Health'),
                              const SizedBox(height: 14),
                              _HealthMetricsGrid(analytics: analytics),

                              const SizedBox(height: 28),

                              // ── Category Breakdown ────────────────────────
                              const _SectionHeader(
                                title: 'Category Breakdown',
                              ),
                              const SizedBox(height: 14),
                              _DistributionCard(analytics: analytics),

                              const SizedBox(height: 28),

                              // ── AI Recommendations ────────────────────────
                              const _SectionHeader(
                                title: 'AI Recommendations',
                              ),
                              const SizedBox(height: 14),
                              StreamBuilder<AppConfig>(
                                stream: AppConfigService().watchConfig(),
                                initialData: AppConfig.defaults(),
                                builder: (context, configSnapshot) {
                                  final config =
                                      configSnapshot.data ??
                                      AppConfig.defaults();
                                  if (!config.budgetAiEnabled) {
                                    return Column(
                                      children: [
                                        _InsightCard(
                                          title: 'Budget Plan Coach',
                                          body:
                                              'AI budget recommendations are paused. You can still create and edit budgets manually.',
                                          icon: Icons.pause_circle_rounded,
                                          accentColor: AppTheme.primary,
                                        ),
                                        const SizedBox(height: 12),
                                        _InsightCard(
                                          title: 'Spending Pattern Insights',
                                          body: config.supportMessage,
                                          icon: Icons.insights_rounded,
                                          accentColor: AppTheme.secondary,
                                        ),
                                      ],
                                    );
                                  }

                                  return Column(
                                    children: [
                                      FutureBuilder<String>(
                                        future: _aiService
                                            .getBudgetPlanRecommendations(
                                          budgets,
                                          monthlyTransactions,
                                        ),
                                        builder: (context, snapshot) {
                                          final body = snapshot.hasError
                                              ? 'AI unavailable: ${snapshot.error}'
                                              : snapshot.data ??
                                                    'Generating recommendations…';
                                          return _InsightCard(
                                            title: 'Budget Plan Coach',
                                            body: body,
                                            icon: Icons.auto_awesome_rounded,
                                            accentColor: AppTheme.primary,
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      FutureBuilder<String>(
                                        future: _aiService.getBudgetAdvice(
                                          monthlyTransactions,
                                        ),
                                        builder: (context, snapshot) {
                                          final body = snapshot.hasError
                                              ? 'AI unavailable: ${snapshot.error}'
                                              : snapshot.data ??
                                                    'Analysing spending patterns…';
                                          return _InsightCard(
                                            title: 'Spending Pattern Insights',
                                            body: body,
                                            icon: Icons.insights_rounded,
                                            accentColor: AppTheme.secondary,
                                          );
                                        },
                                      ),
                                    ],
                                  );
                                },
                              ),

                              const SizedBox(height: 28),

                              // ── Goal Alignment ────────────────────────────
                              if (goals.isNotEmpty) ...[
                                const _SectionHeader(title: 'Goal Alignment'),
                                const SizedBox(height: 14),
                                ...goals.take(3).map(
                                  (goal) => Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _GoalTile(goal: goal),
                                  ),
                                ),
                              ],
                            ]),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildShimmer() {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
        children: const [
          ShimmerBox(height: 180, borderRadius: 28),
          SizedBox(height: 20),
          ShimmerBox(height: 120, borderRadius: 20),
          SizedBox(height: 16),
          ShimmerBox(height: 120, borderRadius: 20),
          SizedBox(height: 20),
          ShimmerBox(height: 200, borderRadius: 20),
        ],
      ),
    );
  }

  bool _sameMonth(DateTime first, DateTime second) =>
      first.year == second.year && first.month == second.month;

  void _showBudgetEditor(
    BuildContext context,
    FirestoreService firestoreService, {
    required List<BudgetPlan> budgets,
  }) {
    AppFeedback.medium();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CategoryBudgetManagerSheet(
        firestoreService: firestoreService,
        budgets: budgets,
        monthKey: _monthKey,
      ),
    );
  }
}

// ─── Analytics model ─────────────────────────────────────────────────────────

class _BudgetAnalytics {
  _BudgetAnalytics({
    required this.budgets,
    required this.transactions,
    required this.goals,
    required this.totalBudgeted,
    required this.totalSpent,
    required this.totalIncome,
    required this.categorySpend,
  });

  final List<BudgetPlan> budgets;
  final List<FinancialTransaction> transactions;
  final List<SavingGoal> goals;
  final double totalBudgeted;
  final double totalSpent;
  final double totalIncome;
  final Map<String, double> categorySpend;

  factory _BudgetAnalytics.from(
    List<BudgetPlan> budgets,
    List<FinancialTransaction> transactions,
    List<SavingGoal> goals,
  ) {
    final totalBudgeted = budgets.fold<double>(
      0,
      (sum, b) => sum + b.allocatedAmount,
    );
    final totalSpent = transactions
        .where((t) => t.type == 'expense')
        .fold<double>(0, (sum, t) => sum + t.amount);
    final totalIncome = transactions
        .where((t) => t.type == 'income')
        .fold<double>(0, (sum, t) => sum + t.amount);
    final categorySpend = <String, double>{};
    for (final t in transactions.where((t) => t.type == 'expense')) {
      categorySpend[t.category] = (categorySpend[t.category] ?? 0) + t.amount;
    }

    return _BudgetAnalytics(
      budgets: budgets,
      transactions: transactions,
      goals: goals,
      totalBudgeted: totalBudgeted,
      totalSpent: totalSpent,
      totalIncome: totalIncome,
      categorySpend: categorySpend,
    );
  }

  double get remainingBudget => totalBudgeted - totalSpent;
  double get spendingRatio =>
      totalBudgeted == 0 ? 0 : (totalSpent / totalBudgeted).clamp(0.0, 2.0);
  double get savingsRate {
    if (totalIncome <= 0) return 0;
    final saved = totalIncome - totalSpent;
    return ((saved > 0 ? saved : 0) / totalIncome) * 100;
  }

  double spentForCategory(String category) => categorySpend[category] ?? 0;

  List<MapEntry<String, double>> get topCategories {
    final entries = categorySpend.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(5).toList();
  }
}

// ─── Section header ───────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        ?action,
      ],
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(20),
          boxShadow: AppTheme.tealShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_rounded, color: Colors.white, size: 16),
            const SizedBox(width: 4),
            Text(
              'Add',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Summary hero card ────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.analytics});
  final _BudgetAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final isOverBudget = analytics.totalSpent > analytics.totalBudgeted &&
        analytics.totalBudgeted > 0;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppTheme.tealShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Monthly Budget',
                style: GoogleFonts.inter(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              if (isOverBudget)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.error.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.error.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Over Budget',
                    style: GoogleFonts.inter(
                      color: const Color(0xFFFFB4B0),
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            CurrencyUtils.format(analytics.remainingBudget),
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          Text(
            'remaining to allocate',
            style: GoogleFonts.inter(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: analytics.spendingRatio.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              color: isOverBudget
                  ? AppTheme.error
                  : AppTheme.secondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '${(analytics.spendingRatio * 100).clamp(0, 200).toStringAsFixed(0)}% used',
                style: GoogleFonts.inter(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _SummaryStat(
                label: 'Budgeted',
                value: CurrencyUtils.format(analytics.totalBudgeted),
              ),
              _SummaryStat(
                label: 'Spent',
                value: CurrencyUtils.format(analytics.totalSpent),
              ),
              _SummaryStat(
                label: 'Income',
                value: CurrencyUtils.format(analytics.totalIncome),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Budget plan card ─────────────────────────────────────────────────────────

class _BudgetPlanCard extends StatelessWidget {
  const _BudgetPlanCard({
    required this.budget,
    required this.spent,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetPlan budget;
  final double spent;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final remaining = budget.allocatedAmount - spent;
    final isOver = remaining < 0;
    final progress = budget.allocatedAmount == 0
        ? 0.0
        : (spent / budget.allocatedAmount).clamp(0.0, 1.0);
    final progressColor = isOver
        ? AppTheme.error
        : progress >= 0.85
            ? AppTheme.warning
            : AppTheme.secondary;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isOver
              ? AppTheme.error.withValues(alpha: 0.25)
              : AppTheme.border,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: progressColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _categoryIcon(budget.category),
                  color: progressColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      budget.title,
                      style: GoogleFonts.plusJakartaSans(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (budget.notes.isNotEmpty)
                      Text(
                        budget.notes,
                        style: GoogleFonts.inter(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (isOver)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Over',
                    style: GoogleFonts.inter(
                      color: AppTheme.error,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              IconButton(
                onPressed: onEdit,
                icon: const Icon(
                  Icons.edit_outlined,
                  color: AppTheme.textSecondary,
                  size: 18,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
              IconButton(
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.error.withValues(alpha: 0.7),
                  size: 18,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: AppTheme.border,
              color: progressColor,
            ),
          ),
          const SizedBox(height: 12),

          // Figures
          Row(
            children: [
              _BudgetFigure(
                label: 'Allocated',
                value: CurrencyUtils.format(budget.allocatedAmount),
              ),
              _BudgetFigure(
                label: 'Spent',
                value: CurrencyUtils.format(spent),
                valueColor: isOver ? AppTheme.error : AppTheme.textPrimary,
              ),
              _BudgetFigure(
                label: 'Remaining',
                value: CurrencyUtils.format(remaining),
                valueColor: isOver
                    ? AppTheme.error
                    : AppTheme.success,
              ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _categoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'education':
        return Icons.school_rounded;
      case 'groceries':
        return Icons.local_grocery_store_rounded;
      case 'electricity':
        return Icons.bolt_rounded;
      case 'transport':
        return Icons.directions_car_rounded;
      case 'entertainment':
        return Icons.movie_rounded;
      case 'healthcare':
        return Icons.health_and_safety_rounded;
      case 'salary':
        return Icons.work_rounded;
      default:
        return Icons.category_rounded;
    }
  }
}

class _BudgetFigure extends StatelessWidget {
  const _BudgetFigure({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              color: AppTheme.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              color: valueColor ?? AppTheme.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Health Metrics 2×2 grid ──────────────────────────────────────────────────

class _HealthMetricsGrid extends StatelessWidget {
  const _HealthMetricsGrid({required this.analytics});
  final _BudgetAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _Metric(
        title: 'Budgeted',
        value: CurrencyUtils.format(analytics.totalBudgeted),
        subtitle: 'Monthly allocation',
        icon: Icons.donut_large_rounded,
        color: AppTheme.primary,
      ),
      _Metric(
        title: 'Spent',
        value: CurrencyUtils.format(analytics.totalSpent),
        subtitle: 'Month expenses',
        icon: Icons.trending_up_rounded,
        color: AppTheme.warning,
      ),
      _Metric(
        title: 'Remaining',
        value: CurrencyUtils.format(analytics.remainingBudget),
        subtitle: 'Still available',
        icon: Icons.savings_rounded,
        color: AppTheme.secondary,
      ),
      _Metric(
        title: 'Savings Rate',
        value: '${analytics.savingsRate.toStringAsFixed(0)}%',
        subtitle: 'Of monthly income',
        icon: Icons.percent_rounded,
        color: AppTheme.success,
      ),
    ];

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.55,
      children: metrics.map((m) => _MetricTile(metric: m)).toList(),
    );
  }
}

class _Metric {
  const _Metric({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});
  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: metric.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(metric.icon, color: metric.color, size: 16),
          ),
          const Spacer(),
          Text(
            metric.value,
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            metric.subtitle,
            style: GoogleFonts.inter(
              color: AppTheme.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Category distribution card ───────────────────────────────────────────────

class _DistributionCard extends StatelessWidget {
  const _DistributionCard({required this.analytics});
  final _BudgetAnalytics analytics;

  static const _chartColors = [
    AppTheme.primary,
    AppTheme.secondary,
    Color(0xFF8B5CF6),
    AppTheme.warning,
    AppTheme.error,
  ];

  @override
  Widget build(BuildContext context) {
    final categories = analytics.topCategories;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: categories.isEmpty
          ? Row(
              children: [
                const Icon(Icons.bar_chart_rounded,
                    color: AppTheme.textSecondary, size: 22),
                const SizedBox(width: 12),
                Text(
                  'Add transactions to see your category breakdown.',
                  style: GoogleFonts.inter(color: AppTheme.textSecondary),
                ),
              ],
            )
          : Column(
              children: [
                // Donut chart
                SizedBox(
                  height: 200,
                  child: PieChart(
                    PieChartData(
                      centerSpaceRadius: 54,
                      sectionsSpace: 3,
                      sections: List.generate(categories.length, (i) {
                        return PieChartSectionData(
                          value: categories[i].value,
                          color: _chartColors[i % _chartColors.length],
                          radius: 20,
                          showTitle: false,
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(height: 1, color: AppTheme.border),
                const SizedBox(height: 16),
                // Legend
                ...List.generate(categories.length, (i) {
                  final entry = categories[i];
                  final color = _chartColors[i % _chartColors.length];
                  final pct = analytics.totalSpent == 0
                      ? 0.0
                      : entry.value / analytics.totalSpent * 100;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: GoogleFonts.inter(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          '${pct.toStringAsFixed(0)}%',
                          style: GoogleFonts.inter(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          CurrencyUtils.format(entry.value),
                          style: GoogleFonts.plusJakartaSans(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
    );
  }
}

// ─── AI Insight card ──────────────────────────────────────────────────────────

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    required this.title,
    required this.body,
    required this.icon,
    required this.accentColor,
  });

  final String title;
  final String body;
  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accentColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  style: GoogleFonts.inter(
                    color: AppTheme.textSecondary,
                    height: 1.55,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Goal alignment tile ──────────────────────────────────────────────────────

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal});
  final SavingGoal goal;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.secondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.flag_rounded,
                  color: AppTheme.secondary,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  goal.title,
                  style: GoogleFonts.plusJakartaSans(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.secondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${(goal.progress * 100).round()}%',
                  style: GoogleFonts.inter(
                    color: AppTheme.secondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: goal.progress,
              minHeight: 6,
              backgroundColor: AppTheme.border,
              color: AppTheme.secondary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${CurrencyUtils.format(goal.currentAmount)} of ${CurrencyUtils.format(goal.targetAmount)} saved · ${goal.daysLeft} days left',
            style: GoogleFonts.inter(
              color: AppTheme.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Empty state ──────────────────────────────────────────────────────────────

class _EmptyBudgetState extends StatelessWidget {
  const _EmptyBudgetState({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.primary.withValues(alpha: 0.15),
          width: 1.5,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Budgets Yet',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create monthly budgets for categories like food, transport, housing, and savings.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              color: AppTheme.textSecondary,
              height: 1.5,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Create First Budget'),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Bottom Sheet: Category Budget Manager ────────────────────────────────────

class _CategoryBudgetManagerSheet extends StatefulWidget {
  const _CategoryBudgetManagerSheet({
    required this.firestoreService,
    required this.monthKey,
    required this.budgets,
  });

  final FirestoreService firestoreService;
  final String monthKey;
  final List<BudgetPlan> budgets;

  @override
  State<_CategoryBudgetManagerSheet> createState() =>
      _CategoryBudgetManagerSheetState();
}

class _CategoryBudgetManagerSheetState
    extends State<_CategoryBudgetManagerSheet> {
  final _inputs = <String, _CategoryBudgetInput>{};
  final _incomeController = TextEditingController();
  bool _incomeSeeded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final category in AppConstants.budgetCategories) {
      final existing = widget.budgets
          .where((b) => b.category == category)
          .cast<BudgetPlan?>()
          .firstWhere((_) => true, orElse: () => null);
      _inputs[category] = _CategoryBudgetInput(existing);
    }
  }

  @override
  void dispose() {
    _incomeController.dispose();
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  double _totalAmount(double monthlyIncome) => _inputs.values
      .fold<double>(0, (total, input) => total + input.amount(monthlyIncome));

  double _totalPercent() =>
      _inputs.values.fold<double>(0, (total, input) => total + input.percent);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return FutureBuilder<double>(
      future: widget.firestoreService.monthlyIncomeForCurrentMonth(),
      builder: (context, snapshot) {
        if (!_incomeSeeded && snapshot.hasData) {
          _incomeController.text =
              snapshot.data == null || snapshot.data == 0
                  ? ''
                  : snapshot.data!.toStringAsFixed(0);
          _incomeSeeded = true;
        }
        final monthlyIncome =
            double.tryParse(_incomeController.text.trim()) ??
            snapshot.data ??
            0;
        final totalAmount = _totalAmount(monthlyIncome);
        final totalPercent = _totalPercent();
        final remaining = monthlyIncome - totalAmount;
        final hasIncome = monthlyIncome > 0;
        final hasError = !hasIncome || totalPercent > 100 || remaining < 0;

        return Container(
          padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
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
                        color: AppTheme.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Category Budgeting',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Allocate monthly income manually or by percentage.',
                    style: GoogleFonts.inter(
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _BudgetTotalsPanel(
                    monthlyIncome: monthlyIncome,
                    totalAmount: totalAmount,
                    totalPercent: totalPercent,
                    remaining: remaining,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _incomeController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d*$'),
                      ),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Monthly salary / income',
                      prefixText: 'PKR ',
                    ),
                  ),
                  if (hasError) ...[
                    const SizedBox(height: 12),
                    _ValidationBanner(
                      message: !hasIncome
                          ? 'Add monthly income first.'
                          : totalPercent > 100
                          ? 'Total percentage cannot exceed 100%.'
                          : 'Allocated budget cannot exceed monthly income.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  ...AppConstants.budgetCategories.map(
                    (category) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _CategoryBudgetRow(
                        category: category,
                        input: _inputs[category]!,
                        monthlyIncome: monthlyIncome,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving || hasError
                          ? null
                          : () {
                              AppFeedback.medium();
                              _save(monthlyIncome: monthlyIncome);
                            },
                      child: Text(
                        _saving ? 'Saving…' : 'Save Category Budgets',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _save({
    required double monthlyIncome,
    bool allowSavingsAdjustment = false,
  }) async {
    final totalAmount = _totalAmount(monthlyIncome);
    final totalPercent = _totalPercent();
    if (monthlyIncome <= 0) {
      _showError('Monthly income is required before creating budgets.');
      return;
    }
    if (totalPercent > 100) {
      _showError('Total budget percentage cannot exceed 100%.');
      return;
    }
    if (totalAmount > monthlyIncome) {
      _showError('Total allocated budget cannot exceed monthly income.');
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.firestoreService.saveUserProfile({
        'monthlyIncome': monthlyIncome,
      });
      final existingByCategory = {
        for (final b in widget.budgets) b.category: b,
      };

      for (final category in AppConstants.budgetCategories) {
        final input = _inputs[category]!;
        final amount = input.amount(monthlyIncome);
        final existing = existingByCategory[category];
        if (amount <= 0) {
          if (existing != null) {
            await widget.firestoreService.deleteBudgetPlan(existing.id);
          }
          continue;
        }

        final data = {
          'title': category,
          'category': category,
          'allocatedAmount': amount,
          'allocationMode': input.mode,
          'allocationPercent': input.mode == 'percent' ? input.percent : null,
          'notes': input.mode == 'percent'
              ? '${input.percent.toStringAsFixed(2)}% of monthly income'
              : 'Manual category allocation',
          'monthKey': widget.monthKey,
        };

        if (existing == null) {
          await widget.firestoreService.addBudgetPlan(
            BudgetPlan(
              id: '',
              title: category,
              category: category,
              allocatedAmount: amount,
              notes: data['notes'] as String,
              monthKey: widget.monthKey,
              createdAt: DateTime.now(),
              allocationMode: input.mode,
              allocationPercent:
                  input.mode == 'percent' ? input.percent : null,
            ),
            allowSavingsAdjustment: allowSavingsAdjustment,
          );
        } else {
          await widget.firestoreService.updateBudgetPlan(
            existing.id,
            data,
            allowSavingsAdjustment: allowSavingsAdjustment,
          );
        }
      }

      if (!mounted) return;
      AppFeedback.success();
      Navigator.pop(context);
    } on SavingsUsageRequiredException catch (error) {
      if (!mounted) return;
      final approved = await _confirmSavingsUse(error.requiredAmount);
      if (approved == true) {
        await _save(
          monthlyIncome: monthlyIncome,
          allowSavingsAdjustment: true,
        );
      } else if (mounted) {
        setState(() => _saving = false);
      }
    } on FinanceValidationException catch (error) {
      if (mounted) {
        AppFeedback.error();
        _showError(error.message);
        setState(() => _saving = false);
      }
    } catch (_) {
      if (mounted) {
        AppFeedback.error();
        _showError('Could not save budgets. Please check your connection.');
        setState(() => _saving = false);
      }
    }
  }

  Future<bool?> _confirmSavingsUse(double amount) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.savings_rounded, color: AppTheme.warning),
            const SizedBox(width: 8),
            Text(
              'Use Savings?',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: Text(
          'This budget increase needs PKR ${amount.toStringAsFixed(0)} from savings. Continue?',
          style: GoogleFonts.inter(height: 1.5),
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Colors.white, size: 18),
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

// ─── Supporting models and widgets for bottom sheet ──────────────────────────

class _CategoryBudgetInput {
  _CategoryBudgetInput(BudgetPlan? budget)
    : mode = budget?.allocationMode ?? 'manual',
      amountController = TextEditingController(
        text: budget == null || budget.allocatedAmount == 0
            ? ''
            : budget.allocatedAmount.toStringAsFixed(0),
      ),
      percentController = TextEditingController(
        text: budget?.allocationPercent == null
            ? ''
            : budget!.allocationPercent!.toStringAsFixed(2),
      );

  String mode;
  final TextEditingController amountController;
  final TextEditingController percentController;

  double get percent {
    final value = double.tryParse(percentController.text.trim()) ?? 0;
    return value.isFinite && value > 0 ? value : 0;
  }

  double amount(double monthlyIncome) {
    if (mode == 'percent') {
      if (monthlyIncome <= 0) return 0;
      return monthlyIncome * (percent / 100);
    }
    final value = double.tryParse(amountController.text.trim()) ?? 0;
    return value.isFinite && value > 0 ? value : 0;
  }

  void dispose() {
    amountController.dispose();
    percentController.dispose();
  }
}

class _BudgetTotalsPanel extends StatelessWidget {
  const _BudgetTotalsPanel({
    required this.monthlyIncome,
    required this.totalAmount,
    required this.totalPercent,
    required this.remaining,
  });

  final double monthlyIncome;
  final double totalAmount;
  final double totalPercent;
  final double remaining;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          _row('Monthly income', CurrencyUtils.format(monthlyIncome)),
          _row('Allocated', CurrencyUtils.format(totalAmount)),
          _row('Percent used', '${totalPercent.toStringAsFixed(1)}%'),
          _row(
            'Remaining salary',
            CurrencyUtils.format(remaining),
            highlight: true,
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              color: highlight ? AppTheme.primary : AppTheme.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _ValidationBanner extends StatelessWidget {
  const _ValidationBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppTheme.error, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                color: AppTheme.error,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBudgetRow extends StatelessWidget {
  const _CategoryBudgetRow({
    required this.category,
    required this.input,
    required this.monthlyIncome,
    required this.onChanged,
  });

  final String category;
  final _CategoryBudgetInput input;
  final double monthlyIncome;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final calculatedAmount = input.amount(monthlyIncome);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'manual', label: Text('Amount')),
                  ButtonSegment(value: 'percent', label: Text('%')),
                ],
                selected: {input.mode},
                onSelectionChanged: (value) {
                  AppFeedback.light();
                  input.mode = value.first;
                  onChanged();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (input.mode == 'manual')
            TextField(
              controller: input.amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$')),
              ],
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                labelText: 'Manual amount',
                prefixText: 'PKR ',
              ),
            )
          else
            TextField(
              controller: input.percentController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$')),
              ],
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                labelText: 'Salary percentage',
                suffixText: '%',
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.calculate_outlined,
                  size: 14, color: AppTheme.textSecondary),
              const SizedBox(width: 4),
              Text(
                'Budget: ${CurrencyUtils.format(calculatedAmount)}',
                style: GoogleFonts.inter(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


