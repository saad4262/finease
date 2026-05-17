import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/app_config.dart';
import '../../models/saving_goal.dart';
import '../../models/transaction.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_feedback.dart';
import '../../utils/currency_utils.dart';
import '../../widgets/shimmer_loader.dart';
import '../budget/ai_budget_advisor_page.dart';
import '../chatbot/chatbot_page.dart';
import '../forum/community_forum_page.dart';
import '../analytics/analytics_screen.dart';
import '../literacy/literacy_hub_page.dart';
import '../loans/loan_simulator_page.dart';
import '../marketplace/marketplace_screen.dart';
import '../profile/profile_page.dart';
import '../savings/savings_tracker_page.dart';
import '../transactions/add_transaction_page.dart';
import '../transactions/all_transactions_page.dart';
import '../welfare/welfare_programs_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.appConfig});

  final AppConfig? appConfig;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final GlobalKey<RefreshIndicatorState> _refreshKey =
      GlobalKey<RefreshIndicatorState>();

  Future<void> _handleRefresh() async {
    await Future.delayed(const Duration(milliseconds: 700));
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final firestoreService = authService.firestoreService;
    final appConfig = widget.appConfig ?? AppConfig.defaults();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          key: _refreshKey,
          onRefresh: _handleRefresh,
          color: AppTheme.primary,
          displacement: 20,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // ── Header ──────────────────────────────────────────────────
              SliverToBoxAdapter(
                child: _Header(
                  appConfig: appConfig,
                  onProfileTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfilePage()),
                  ),
                  onRefreshTap: () => _refreshKey.currentState?.show(),
                ),
              ),

              // ── Balance Hero Card ────────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: firestoreService == null
                      ? const _BalanceSkeleton()
                      : StreamBuilder<Map<String, dynamic>>(
                          stream: firestoreService.getMonthlySummary(),
                          builder: (context, summarySnap) {
                            final summary = summarySnap.data ?? {};
                            return StreamBuilder<List<FinancialTransaction>>(
                              stream: firestoreService.getTransactions(),
                              builder: (context, txnSnap) {
                                final txns = txnSnap.data ?? [];
                                final now = DateTime.now();
                                final monthly = txns.where(
                                  (t) =>
                                      t.date.year == now.year &&
                                      t.date.month == now.month,
                                ).toList();
                                final income = monthly
                                    .where((t) => t.type == 'income')
                                    .fold<double>(0, (s, t) => s + t.amount);
                                final expense = monthly
                                    .where((t) => t.type == 'expense')
                                    .fold<double>(0, (s, t) => s + t.amount);
                                final balance =
                                    (summary['totalBalance'] as num?)
                                        ?.toDouble() ??
                                    income - expense;
                                final savings =
                                    (summary['savingsBalance'] as num?)
                                        ?.toDouble() ??
                                    0;
                                final isLive = summarySnap.connectionState ==
                                    ConnectionState.active;
                                return _BalanceCard(
                                  balance: balance,
                                  income: (summary['monthlyIncome'] as num?)
                                          ?.toDouble() ??
                                      income,
                                  expense: (summary['totalExpenses'] as num?)
                                          ?.toDouble() ??
                                      expense,
                                  savings: savings,
                                  isLive: isLive,
                                );
                              },
                            );
                          },
                        ),
                ),
              ),

              // ── Quick Actions ──────────────────────────────────────────
              SliverToBoxAdapter(
                child: _QuickActions(
                  appConfig: appConfig,
                  onAddTap: () {
                    AppFeedback.medium();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddTransactionPage(),
                      ),
                    );
                  },
                  onBudgetTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AIBudgetAdvisorPage(),
                    ),
                  ),
                  onSavingsTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SavingsTrackerPage(),
                    ),
                  ),
                  onAnalyticsTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AnalyticsScreen(),
                    ),
                  ),
                  onLoansTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LoanSimulatorPage(),
                    ),
                  ),
                  onChatbotTap: () => _openFeature(
                    enabled: appConfig.chatbotEnabled,
                    title: 'AI chatbot is paused',
                    message: appConfig.supportMessage,
                    page: const ChatbotPage(),
                  ),
                ),
              ),

              // ── Budget Snapshot ────────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: firestoreService == null
                      ? const SizedBox.shrink()
                      : StreamBuilder<Map<String, dynamic>>(
                          stream: firestoreService.getMonthlySummary(),
                          builder: (context, snap) {
                            final summary = snap.data ?? {};
                            return _BudgetSnapshot(
                              summary: summary,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AIBudgetAdvisorPage(),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),

              // ── Explore Grid ───────────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _SectionTitle(title: 'Explore'),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ExploreGrid(
                    appConfig: appConfig,
                    onTap: _openFeature,
                  ),
                ),
              ),

              // ── Progress Panel ─────────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: firestoreService == null
                      ? const SizedBox.shrink()
                      : StreamBuilder<List<SavingGoal>>(
                          stream: firestoreService.getSavingGoals(),
                          builder: (context, goalSnap) {
                            return StreamBuilder<List<FinancialTransaction>>(
                              stream: firestoreService.getTransactions(),
                              builder: (context, txnSnap) {
                                final goals = goalSnap.data ?? [];
                                final txns = txnSnap.data ?? [];
                                final saved = goals.fold<double>(
                                  0,
                                  (s, g) => s + g.currentAmount,
                                );
                                return _ProgressPanel(
                                  totalSaved: saved,
                                  goalCount: goals.length,
                                  transactionCount: txns.length,
                                );
                              },
                            );
                          },
                        ),
                ),
              ),

              // ── Recent Transactions ────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _SectionTitle(
                    title: 'Recent Transactions',
                    action: 'See all',
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AllTransactionsPage(),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                sliver: firestoreService == null
                    ? const SliverToBoxAdapter(
                        child: TransactionListShimmer(count: 4),
                      )
                    : StreamBuilder<List<FinancialTransaction>>(
                        stream: firestoreService.getTransactions(),
                        builder: (context, snap) {
                          if (snap.connectionState == ConnectionState.waiting) {
                            return const SliverToBoxAdapter(
                              child: TransactionListShimmer(count: 4),
                            );
                          }
                          final txns = (snap.data ?? []).take(5).toList();
                          if (txns.isEmpty) {
                            return const SliverToBoxAdapter(
                              child: _EmptyTransactions(),
                            );
                          }
                          return SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => _DismissibleTile(
                                txn: txns[i],
                                fs: firestoreService,
                              ),
                              childCount: txns.length,
                            ),
                          );
                        },
                      ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 130)),
            ],
          ),
        ),
      ),
    );
  }

  void _openFeature({
    required bool enabled,
    required String title,
    required String message,
    required Widget page,
  }) {
    if (!enabled) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('$title. $message'),
            backgroundColor: AppTheme.charcoal,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.appConfig,
    required this.onProfileTap,
    required this.onRefreshTap,
  });

  final AppConfig appConfig;
  final VoidCallback onProfileTap;
  final VoidCallback onRefreshTap;

  @override
  Widget build(BuildContext context) {
    final fs = context.watch<AuthService>().firestoreService;
    final user = context.watch<AuthService>().user;
    final photoUrl = user?.photoURL;

    return StreamBuilder<Map<String, dynamic>>(
      stream: fs?.getUserProfile(),
      builder: (context, snap) {
        final profile = snap.data ?? {};
        final name = (profile['fullName'] as String?)?.split(' ').first ??
            user?.displayName?.split(' ').first ??
            user?.email?.split('@').first ??
            'there';
        final hour = DateTime.now().hour;
        final greeting = hour < 12
            ? 'Good morning'
            : hour < 17
                ? 'Good afternoon'
                : 'Good evening';

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              GestureDetector(
                onTap: onProfileTap,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppTheme.secondary.withValues(alpha: 0.4),
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: photoUrl != null
                        ? Image.network(
                            photoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => _AvatarFallback(
                              name: name,
                            ),
                          )
                        : _AvatarFallback(name: name),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$greeting,',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      name,
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              _SyncBadge(),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: onRefreshTap,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.border),
                    boxShadow: AppTheme.softShadow,
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: AppTheme.textPrimary,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.primary,
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : 'U',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.secondary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppTheme.secondary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'Live',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Balance Hero Card ────────────────────────────────────────────────────────

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.income,
    required this.expense,
    required this.savings,
    required this.isLive,
  });

  final double balance;
  final double income;
  final double expense;
  final double savings;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppTheme.cardGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Stack(
        children: [
          // Decorative mint circles
          Positioned(
            right: -20,
            top: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.secondary.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            right: 30,
            bottom: -20,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.primary.withValues(alpha: 0.2),
              ),
            ),
          ),
          // Content
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Total Balance',
                    style: GoogleFonts.inter(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'PKR',
                      style: GoogleFonts.inter(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  CurrencyUtils.format(balance),
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                  ),
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 24),
              // Divider
              Container(
                height: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _BalancePill(
                      icon: Icons.arrow_downward_rounded,
                      label: 'Income',
                      value: CurrencyUtils.format(income),
                      iconColor: AppTheme.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BalancePill(
                      icon: Icons.arrow_upward_rounded,
                      label: 'Expenses',
                      value: CurrencyUtils.format(expense),
                      iconColor: const Color(0xFFFF8080),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BalancePill(
                      icon: Icons.savings_rounded,
                      label: 'Savings',
                      value: CurrencyUtils.format(savings),
                      iconColor: const Color(0xFFFFD080),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalancePill extends StatelessWidget {
  const _BalancePill({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Icon(icon, color: iconColor, size: 11),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.inter(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value.replaceFirst('PKR ', ''),
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 13,
            letterSpacing: -0.3,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _BalanceSkeleton extends StatelessWidget {
  const _BalanceSkeleton();

  @override
  Widget build(BuildContext context) => const BalanceCardShimmer();
}

// ─── Quick Actions ────────────────────────────────────────────────────────────

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.appConfig,
    required this.onAddTap,
    required this.onBudgetTap,
    required this.onSavingsTap,
    required this.onAnalyticsTap,
    required this.onLoansTap,
    required this.onChatbotTap,
  });

  final AppConfig appConfig;
  final VoidCallback onAddTap;
  final VoidCallback onBudgetTap;
  final VoidCallback onSavingsTap;
  final VoidCallback onAnalyticsTap;
  final VoidCallback onLoansTap;
  final VoidCallback onChatbotTap;

  @override
  Widget build(BuildContext context) {
    final actions = [
      _Action(
        label: 'Add',
        icon: Icons.add_rounded,
        bg: AppTheme.primary,
        fg: Colors.white,
        onTap: onAddTap,
        isProminent: true,
      ),
      _Action(
        label: 'Budget',
        icon: Icons.wallet_rounded,
        bg: AppTheme.secondary.withValues(alpha: 0.12),
        fg: AppTheme.primary,
        onTap: onBudgetTap,
      ),
      _Action(
        label: 'Savings',
        icon: Icons.savings_rounded,
        bg: const Color(0xFFFFF3D4),
        fg: const Color(0xFFB8740A),
        onTap: onSavingsTap,
      ),
      _Action(
        label: 'Analytics',
        icon: Icons.bar_chart_rounded,
        bg: const Color(0xFFEEF2FF),
        fg: const Color(0xFF4F46E5),
        onTap: onAnalyticsTap,
      ),
      _Action(
        label: 'Loans',
        icon: Icons.calculate_rounded,
        bg: const Color(0xFFFFF0F0),
        fg: const Color(0xFFE5534B),
        onTap: onLoansTap,
      ),
      _Action(
        label: 'AI Chat',
        icon: Icons.smart_toy_rounded,
        bg: AppTheme.charcoal.withValues(alpha: 0.06),
        fg: AppTheme.charcoal,
        onTap: onChatbotTap,
        enabled: appConfig.chatbotEnabled,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
          child: _SectionTitle(title: 'Quick Actions'),
        ),
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: actions.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _ActionChip(action: actions[i]),
          ),
        ),
      ],
    );
  }
}

class _Action {
  const _Action({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
    this.isProminent = false,
    this.enabled = true,
  });
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  final bool isProminent;
  final bool enabled;
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.action});
  final _Action action;

  @override
  Widget build(BuildContext context) {
    final effectiveBg =
        action.enabled ? action.bg : AppTheme.border;
    final effectiveFg =
        action.enabled ? action.fg : AppTheme.textHint;

    return GestureDetector(
      onTap: action.onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: effectiveBg,
              borderRadius: BorderRadius.circular(16),
              boxShadow: action.isProminent ? AppTheme.tealShadow : [],
            ),
            child: Icon(action.icon, color: effectiveFg, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            action.label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: action.enabled
                  ? AppTheme.textSecondary
                  : AppTheme.textHint,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Budget Snapshot ──────────────────────────────────────────────────────────

class _BudgetSnapshot extends StatelessWidget {
  const _BudgetSnapshot({required this.summary, required this.onTap});

  final Map<String, dynamic> summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final budgeted = (summary['totalBudgeted'] as num?)?.toDouble() ?? 0;
    final spent = (summary['totalExpenses'] as num?)?.toDouble() ?? 0;
    final progress = budgeted > 0 ? (spent / budgeted).clamp(0.0, 1.0) : 0.0;
    final remaining = (budgeted - spent).clamp(0.0, double.infinity);
    final isOverBudget = spent > budgeted && budgeted > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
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
                    color: AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.donut_small_rounded,
                    color: AppTheme.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly Budget',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      budgeted > 0
                          ? 'Allocated: ${CurrencyUtils.format(budgeted)}'
                          : 'No budget set',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: AppTheme.textHint,
                ),
              ],
            ),
            if (budgeted > 0) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: AppTheme.border,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isOverBudget ? AppTheme.error : AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _BudgetStat(
                    label: 'Spent',
                    value: CurrencyUtils.format(spent),
                    color: isOverBudget ? AppTheme.error : AppTheme.textPrimary,
                  ),
                  if (isOverBudget)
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
                        'Over budget',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.error,
                        ),
                      ),
                    )
                  else
                    _BudgetStat(
                      label: 'Remaining',
                      value: CurrencyUtils.format(remaining),
                      color: AppTheme.success,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BudgetStat extends StatelessWidget {
  const _BudgetStat({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ─── Explore Grid ──────────────────────────────────────────────────────────────

class _ExploreGrid extends StatelessWidget {
  const _ExploreGrid({required this.appConfig, required this.onTap});

  final AppConfig appConfig;
  final void Function({
    required bool enabled,
    required String title,
    required String message,
    required Widget page,
  }) onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        'Marketplace',
        Icons.storefront_rounded,
        const Color(0xFF2E3192),
        const Color(0xFFEEF2FF),
        appConfig.marketplaceEnabled,
        const MarketplaceScreen(),
        appConfig.supportMessage,
      ),
      (
        'Literacy Hub',
        Icons.school_rounded,
        const Color(0xFF0B6B68),
        const Color(0xFFE6F5F4),
        true,
        const LiteracyHubPage(),
        '',
      ),
      (
        'Welfare',
        Icons.volunteer_activism_rounded,
        const Color(0xFFD97706),
        const Color(0xFFFFF7ED),
        appConfig.welfareEnabled,
        const WelfareProgramsPage(),
        appConfig.supportMessage,
      ),
      (
        'Forum',
        Icons.forum_rounded,
        const Color(0xFF475569),
        const Color(0xFFF1F5F9),
        appConfig.forumEnabled,
        const CommunityForumPage(),
        appConfig.supportMessage,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.25,
      ),
      itemBuilder: (context, index) {
        final (label, icon, color, bg, enabled, page, msg) = items[index];
        final effectiveColor = enabled ? color : AppTheme.textHint;
        final effectiveBg = enabled ? bg : AppTheme.border.withValues(alpha: 0.5);

        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onTap(
            enabled: enabled,
            title: '$label is paused',
            message: msg,
            page: page,
          ),
          child: Container(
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
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: effectiveBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: effectiveColor, size: 20),
                ),
                const Spacer(),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: enabled
                        ? AppTheme.textPrimary
                        : AppTheme.textHint,
                  ),
                ),
                if (!enabled)
                  Text(
                    'Paused',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: AppTheme.textHint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─── Progress Panel ───────────────────────────────────────────────────────────

class _ProgressPanel extends StatelessWidget {
  const _ProgressPanel({
    required this.totalSaved,
    required this.goalCount,
    required this.transactionCount,
  });

  final double totalSaved;
  final int goalCount;
  final int transactionCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.tealGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppTheme.tealShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Your Progress',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Live Sync',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ProgressTile(
                  icon: Icons.savings_rounded,
                  label: 'Total Saved',
                  value: CurrencyUtils.format(totalSaved),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ProgressTile(
                  icon: Icons.flag_rounded,
                  label: 'Active Goals',
                  value: '$goalCount goals',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ProgressTile(
                  icon: Icons.receipt_long_rounded,
                  label: 'Transactions',
                  value: '$transactionCount',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressTile extends StatelessWidget {
  const _ProgressTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white.withValues(alpha: 0.8), size: 18),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
              letterSpacing: -0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 10,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─── Section Title ─────────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
            letterSpacing: -0.4,
          ),
        ),
        if (action != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ),
      ],
    );
  }
}

// ─── Transaction Tiles ────────────────────────────────────────────────────────

const _kCategoryColors = {
  'Groceries': Color(0xFF0B6B68),
  'Education': Color(0xFF4F46E5),
  'Electricity': Color(0xFFD97706),
  'Transport': Color(0xFF0EA5E9),
  'Entertainment': Color(0xFF8B5CF6),
  'Healthcare': Color(0xFF059669),
  'Salary': Color(0xFF00A878),
  'Others': Color(0xFF6B7A8D),
};

const _kCategoryIcons = {
  'Groceries': Icons.local_grocery_store_rounded,
  'Education': Icons.school_rounded,
  'Electricity': Icons.bolt_rounded,
  'Transport': Icons.directions_car_rounded,
  'Entertainment': Icons.movie_rounded,
  'Healthcare': Icons.health_and_safety_rounded,
  'Salary': Icons.work_rounded,
  'Others': Icons.category_rounded,
};

class _DismissibleTile extends StatelessWidget {
  const _DismissibleTile({required this.txn, required this.fs});
  final FinancialTransaction txn;
  final dynamic fs;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(txn.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppTheme.error,
          borderRadius: BorderRadius.circular(18),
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
            const Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        await AppFeedback.warning();
        return true;
      },
      onDismissed: (_) {
        AppFeedback.medium();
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
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'UNDO',
                textColor: AppTheme.secondary,
                onPressed: () {
                  AppFeedback.light();
                  fs.addTransaction(txn);
                },
              ),
            ),
          );
      },
      child: _TransactionTile(txn: txn),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.txn});
  final FinancialTransaction txn;

  @override
  Widget build(BuildContext context) {
    final isIncome = txn.type == 'income';
    final amountColor =
        isIncome ? AppTheme.success : const Color(0xFFE5534B);
    final catColor =
        _kCategoryColors[txn.category] ?? AppTheme.textSecondary;
    final catIcon =
        _kCategoryIcons[txn.category] ?? Icons.category_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(catIcon, color: catColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  txn.title,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  txn.category,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isIncome ? '+' : '-'}${CurrencyUtils.format(txn.amount)}',
                  style: GoogleFonts.inter(
                    color: amountColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _formatDate(txn.date),
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    color: AppTheme.textHint,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) {
      return 'Today';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (d.year == yesterday.year &&
        d.month == yesterday.month &&
        d.day == yesterday.day) {
      return 'Yesterday';
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 30,
              color: AppTheme.textHint,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No transactions yet',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add your first income or expense',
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
