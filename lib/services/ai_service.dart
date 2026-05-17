import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import '../app_constants.dart';
import '../models/budget_plan.dart';
import '../models/saving_goal.dart';
import '../models/transaction.dart';
import '../utils/currency_utils.dart';

class AIConfigurationException implements Exception {
  AIConfigurationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AIService {
  AIService({String? apiKey})
    // API key priority: explicit arg → GEMINI_API_KEY in .env → AppConstants.
    // AppConstants.geminiApiKey is the hardcoded fallback so the app always
    // works — even on hot-reload (when dotenv hasn't re-read the asset) or
    // when assets/env is absent.
    : _apiKey = apiKey?.trim().isNotEmpty == true
          ? apiKey!.trim()
          : dotenv.env['GEMINI_API_KEY']?.trim().isNotEmpty == true
              ? dotenv.env['GEMINI_API_KEY']!.trim()
              : AppConstants.geminiApiKey,
      // Model name is ALWAYS taken from AppConstants — never from .env.
      // This prevents a stale GEMINI_MODEL entry (e.g. "gemini-1.5-flash-latest")
      // from overriding the correct value and breaking the connection.
      _modelName = AppConstants.geminiModel {
    _model = GenerativeModel(model: _modelName, apiKey: _apiKey);
  }

  final String _apiKey;
  final String _modelName;
  GenerativeModel? _model;

  bool get isConfigured => _apiKey.isNotEmpty;

  /// Sends a lightweight probe request to confirm the key and model are valid.
  Future<void> validateConfiguration() async {
    try {
      final response = await _model!.generateContent([
        Content.text('Reply with exactly one word: OK'),
      ]);
      final text = response.text?.trim();
      if (text == null || text.isEmpty) {
        throw AIConfigurationException(
          'Gemini returned an empty response. Check the model name and API quota.',
        );
      }
    } on AIConfigurationException {
      rethrow;
    } catch (error) {
      throw AIConfigurationException(
        'Gemini connection failed. Check your internet connection and API key. Details: $error',
      );
    }
  }

  void _ensureConfigured() {
    if (_model == null) {
      throw AIConfigurationException('AI model is not initialised.');
    }
  }

  Future<String> getBudgetAdvice(
    List<FinancialTransaction> transactions,
  ) async {
    if (transactions.isEmpty) {
      return 'Add this month\'s income and expenses first so the AI Budget Advisor can analyze real financial activity.';
    }

    final prompt =
        '''
You are FinEase AI Budget Advisor for users in Pakistan.
Return exactly 3 concise bullet points using PKR amounts.
Analyze only the real current-month transactions below.
Focus on savings, unusual spending, and one specific action for this month.
Transactions:
${transactions.take(60).map((t) => '${t.title} | ${t.type} | ${t.category} | ${CurrencyUtils.format(t.amount)} | ${t.date.toIso8601String()}').join('\n')}
''';

    return _generate(prompt);
  }

  Future<List<Map<String, dynamic>>> detectUnusualSpending(
    List<FinancialTransaction> transactions,
  ) async {
    final categorySpending = <String, List<double>>{};
    for (final transaction in transactions.where((t) => t.type == 'expense')) {
      categorySpending
          .putIfAbsent(transaction.category, () => [])
          .add(transaction.amount);
    }

    final anomalies = <Map<String, dynamic>>[];
    for (final entry in categorySpending.entries) {
      if (entry.value.length < 2) continue;
      final average = entry.value.reduce((a, b) => a + b) / entry.value.length;
      final highest = entry.value.reduce((a, b) => a > b ? a : b);
      if (highest >= average * 1.45) {
        anomalies.add({
          'category': entry.key,
          'amount': highest,
          'average': average,
          'overspent': highest - average,
        });
      }
    }

    anomalies.sort(
      (a, b) => (b['overspent'] as double).compareTo(a['overspent'] as double),
    );
    return anomalies.take(4).toList();
  }

  Future<String> getSavingsInsight(List<SavingGoal> goals) async {
    if (goals.isEmpty) {
      return 'Create at least one savings goal first so the AI Finance Coach can generate personalized guidance.';
    }

    final prompt =
        '''
You are FinEase AI Finance Coach.
Return exactly 2 concrete bullet points using PKR amounts.
Base advice only on these real savings goals:
${goals.map((goal) => '${goal.title}: ${CurrencyUtils.format(goal.currentAmount)} / ${CurrencyUtils.format(goal.targetAmount)} due ${goal.targetDate.toIso8601String()}').join('\n')}
''';

    return _generate(prompt);
  }

  Future<String> getInvestmentSuggestions(
    List<SavingGoal> goals,
    double totalSaved,
  ) async {
    final prompt =
        '''
Act as a conservative personal finance coach in Pakistan.
Return exactly 3 beginner-friendly investment or savings suggestions.
Mention risk briefly. Do not recommend individual stocks.
Total saved: ${CurrencyUtils.format(totalSaved)}
Goals: ${goals.map((goal) => goal.title).join(', ')}
''';

    return _generate(prompt);
  }

  Future<String> getGoalImprovementTips(SavingGoal goal) async {
    final remaining = goal.remaining;
    final daysLeft = goal.daysLeft <= 0 ? 1 : goal.daysLeft;
    final prompt =
        '''
Give one practical sentence under 28 words to improve this savings goal.
Use PKR and this exact data:
Goal: ${goal.title}
Progress: ${(goal.progress * 100).round()}%
Remaining: ${CurrencyUtils.format(remaining)}
Days left: $daysLeft
''';

    return _generate(prompt);
  }

  Future<String> getBudgetPlanRecommendations(
    List<BudgetPlan> budgets,
    List<FinancialTransaction> transactions,
  ) async {
    if (budgets.isEmpty) {
      return 'Create category budgets first, then FinEase AI can compare planned amounts against your real spending.';
    }

    final budgetLines = budgets
        .map(
          (budget) =>
              '${budget.title} | ${budget.category} | allocated ${CurrencyUtils.format(budget.allocatedAmount)}',
        )
        .join('\n');
    final transactionLines = transactions
        .take(50)
        .map(
          (tx) =>
              '${tx.category} | ${tx.type} | ${CurrencyUtils.format(tx.amount)}',
        )
        .join('\n');

    final prompt =
        '''
You are the FinEase AI Budget Advisor.
Return exactly 3 bullet points.
Each bullet must mention one practical action tied to the user's current-month budget plans.
Use PKR and do not invent missing data.
Budgets:
$budgetLines

Transactions:
$transactionLines
''';

    return _generate(prompt);
  }

  Future<String> generalFinancialAnswer(String question) {
    final prompt = '''
You are FinEase AI Chatbot, a friendly financial Q&A assistant for users in Pakistan.
Answer clearly and concisely in English using PKR examples where relevant.
If the question is about the user's personal finances (balance, budget, savings), say:
"I don't have your account data loaded yet. Please open a fresh chat and I'll pull your real numbers."
Question: $question
''';
    return _generate(prompt);
  }

  Future<String> personalizedCoachAnswer({
    required String question,
    required List<FinancialTransaction> transactions,
    required List<BudgetPlan> budgets,
    required List<SavingGoal> goals,
    Map<String, dynamic>? monthlySummary,
  }) {
    // Pull key figures from the monthly summary so the AI can quote them.
    final income =
        ((monthlySummary?['monthlyIncome']) as num? ?? 0).toDouble();
    final expenses =
        ((monthlySummary?['totalExpenses']) as num? ?? 0).toDouble();
    final mainBalance =
        ((monthlySummary?['mainBalance']) as num? ?? 0).toDouble();
    final savingsBalance =
        ((monthlySummary?['savingsBalance']) as num? ?? 0).toDouble();
    final totalBudgeted =
        ((monthlySummary?['totalBudgeted']) as num? ?? 0).toDouble();

    final prompt = '''
You are FinEase AI Finance Coach, a friendly personal finance assistant for users in Pakistan.
Answer in clear English using PKR amounts.
Use ONLY the real data provided below. If something is missing, say what data is needed.
Never invent numbers.

── Monthly Snapshot ──────────────────────────────────────────────
Monthly Income    : ${CurrencyUtils.format(income)}
Total Expenses    : ${CurrencyUtils.format(expenses)}
Total Budgeted    : ${CurrencyUtils.format(totalBudgeted)}
Remaining Balance : ${CurrencyUtils.format(mainBalance)}
Savings Balance   : ${CurrencyUtils.format(savingsBalance)}

── Budget Plans ──────────────────────────────────────────────────
${budgets.isEmpty ? 'No budget plans set.' : budgets.map((b) => '${b.category}: ${CurrencyUtils.format(b.allocatedAmount)}').join('\n')}

── Savings Goals ─────────────────────────────────────────────────
${goals.isEmpty ? 'No savings goals set.' : goals.map((g) => '${g.title}: ${CurrencyUtils.format(g.currentAmount)} of ${CurrencyUtils.format(g.targetAmount)} (due ${g.targetDate.toLocal().toString().split(' ').first})').join('\n')}

── Recent Transactions (last 80) ─────────────────────────────────
${transactions.isEmpty ? 'No transactions recorded.' : transactions.take(80).map((t) => '${t.type.toUpperCase()} | ${t.category} | ${CurrencyUtils.format(t.amount)} | ${t.title}').join('\n')}

── User Question ─────────────────────────────────────────────────
$question
''';
    return _generate(prompt);
  }

  Future<String> _generate(String prompt) async {
    _ensureConfigured();
    try {
      final response = await _model!.generateContent([Content.text(prompt)]);
      final text = response.text?.trim();
      if (text == null || text.isEmpty) {
        throw AIConfigurationException(
          'AI returned an empty response. Verify the $_modelName model and API key.',
        );
      }
      return text.replaceAll('â€¢', '-');
    } on AIConfigurationException {
      rethrow;
    } catch (error) {
      throw AIConfigurationException(
        'AI request failed. Check GEMINI_API_KEY, GEMINI_MODEL, billing/API access, and network. Details: $error',
      );
    }
  }
}
