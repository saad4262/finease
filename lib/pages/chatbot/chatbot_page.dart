import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/budget_plan.dart';
import '../../models/saving_goal.dart';
import '../../models/transaction.dart';
import '../../services/ai_service.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_config_gate.dart';

class ChatMessage {
  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });

  final String text;
  final bool isUser;
  final DateTime timestamp;
}

class ChatbotPage extends StatefulWidget {
  const ChatbotPage({super.key, this.embedded = false});

  /// When true the back-button is hidden (used in the main tab scaffold).
  final bool embedded;

  @override
  State<ChatbotPage> createState() => _ChatbotPageState();
}

class _ChatbotPageState extends State<ChatbotPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  final AIService _aiService = AIService();

  bool _isTyping = false;
  bool _validatingConfig = true;
  bool _aiReady = false;
  String? _configError;

  // User financial context — loaded once at startup.
  List<FinancialTransaction> _transactions = [];
  List<BudgetPlan> _budgets = [];
  List<SavingGoal> _goals = [];
  Map<String, dynamic> _monthlySummary = {};
  bool _hasFinancialContext = false;

  // Finance-specific quick prompts shown after the welcome message.
  final _prompts = const [
    'Am I over budget this month?',
    'How can I improve my savings?',
    'Where am I spending the most?',
    'How to build an emergency fund in PKR?',
    'Give me a budget plan for next month.',
  ];

  @override
  void initState() {
    super.initState();
    _initializeChatbot();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Step 1: validate Gemini key ────────────────────────────────────────────

  Future<void> _initializeChatbot() async {
    try {
      await _aiService.validateConfiguration();
      if (!mounted) return;

      // Key is valid — now load the user's financial snapshot in the background.
      await _loadFinancialContext();
      if (!mounted) return;

      setState(() {
        _validatingConfig = false;
        _aiReady = true;
        _configError = null;
        _messages.add(ChatMessage(
          text: _hasFinancialContext
              ? "Hi! I'm your FinEase AI Finance Coach 👋\n\n"
                  "I've loaded your financial data for this month. "
                  "Ask me anything — budget status, savings tips, spending analysis, or general finance advice."
              : "Hi! I'm the FinEase AI Chatbot 👋\n\n"
                  "Ask me anything about budgeting, savings, loans, or money basics in PKR.",
          isUser: false,
          timestamp: DateTime.now(),
        ));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _validatingConfig = false;
        _aiReady = false;
        _configError = error.toString();
      });
    }
  }

  // ── Step 2: pull the user's real financial data ────────────────────────────

  Future<void> _loadFinancialContext() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final fs = authService.firestoreService;
    if (fs == null) return;

    try {
      final results = await Future.wait([
        fs.getTransactions().first,
        fs.getBudgetPlans().first,
        fs.getSavingGoals().first,
        fs.getMonthlySummary().first,
      ]);

      _transactions = results[0] as List<FinancialTransaction>;
      _budgets = results[1] as List<BudgetPlan>;
      _goals = results[2] as List<SavingGoal>;
      _monthlySummary = results[3] as Map<String, dynamic>;
      _hasFinancialContext = true;
    } catch (_) {
      // Non-critical — fall back to general answers.
    }
  }

  // ── Send a message ─────────────────────────────────────────────────────────

  Future<void> _send(String text) async {
    if (!_aiReady || text.trim().isEmpty) return;
    _controller.clear();

    setState(() {
      _messages.add(ChatMessage(
        text: text.trim(),
        isUser: true,
        timestamp: DateTime.now(),
      ));
      _isTyping = true;
    });
    _scrollToBottom();

    try {
      final String response;
      if (_hasFinancialContext) {
        // Personalized answer using the user's real data.
        response = await _aiService.personalizedCoachAnswer(
          question: text.trim(),
          transactions: _transactions,
          budgets: _budgets,
          goals: _goals,
          monthlySummary: _monthlySummary,
        );
      } else {
        // General finance answer when no data is loaded.
        response = await _aiService.generalFinancialAnswer(text.trim());
      }

      if (!mounted) return;
      setState(() {
        _isTyping = false;
        _messages.add(ChatMessage(
          text: response,
          isUser: false,
          timestamp: DateTime.now(),
        ));
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isTyping = false;
        _messages.add(ChatMessage(
          text: 'Something went wrong. Please try again.\n\n$error',
          isUser: false,
          timestamp: DateTime.now(),
        ));
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AppFeatureGate(
      enabled: (config) => config.chatbotEnabled,
      blockedTitle: 'AI chatbot is paused',
      blockedMessage: 'FinEase admin has temporarily paused the AI chatbot.',
      blockedIcon: Icons.smart_toy_outlined,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: _buildAppBar(),
        body: _buildBody(),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.surface,
      elevation: 0,
      automaticallyImplyLeading: !widget.embedded,
      leading: widget.embedded
          ? null
          : IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
              ),
              onPressed: () => Navigator.pop(context),
            ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FinEase AI',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                _isTyping
                    ? 'Thinking...'
                    : _hasFinancialContext
                        ? 'Personalized • Online'
                        : 'Online',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: _isTyping
                      ? AppTheme.warning
                      : _hasFinancialContext
                          ? AppTheme.success
                          : AppTheme.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Clear chat',
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
          onPressed: () => setState(() {
            _messages
              ..clear()
              ..add(ChatMessage(
                text: 'Chat cleared. What would you like help with?',
                isUser: false,
                timestamp: DateTime.now(),
              ));
          }),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_validatingConfig) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading FinEase AI...'),
          ],
        ),
      );
    }

    if (_configError != null) {
      return _ConfigBlocker(
        message: _configError!,
        onRetry: () {
          setState(() {
            _validatingConfig = true;
            _configError = null;
          });
          _initializeChatbot();
        },
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            itemCount: _messages.length + (_isTyping ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == _messages.length) return const _TypingIndicator();
              return _Bubble(message: _messages[index]);
            },
          ),
        ),
        // Quick-prompt chips — shown once after the welcome message.
        if (_messages.length == 1)
          _QuickPrompts(prompts: _prompts, onTap: _send),
        _InputBar(controller: _controller, onSend: _send),
      ],
    );
  }
}

// ─── Config Blocker ───────────────────────────────────────────────────────────

class _ConfigBlocker extends StatelessWidget {
  const _ConfigBlocker({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.border),
            boxShadow: AppTheme.softShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.error.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.key_off_rounded,
                  color: AppTheme.error,
                  size: 40,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'AI Unavailable',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: AppTheme.textSecondary,
                  height: 1.5,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Quick Prompt Chips ───────────────────────────────────────────────────────

class _QuickPrompts extends StatelessWidget {
  const _QuickPrompts({required this.prompts, required this.onTap});

  final List<String> prompts;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: prompts.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (_, index) => GestureDetector(
          onTap: () => onTap(prompts[index]),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              prompts[index],
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Chat Bubble ──────────────────────────────────────────────────────────────

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: isUser ? AppTheme.primaryGradient : null,
          color: isUser ? null : AppTheme.surface,
          borderRadius: BorderRadius.circular(18).copyWith(
            bottomRight:
                isUser ? const Radius.circular(4) : const Radius.circular(18),
            bottomLeft:
                isUser ? const Radius.circular(18) : const Radius.circular(4),
          ),
          boxShadow: AppTheme.softShadow,
          border: isUser ? null : Border.all(color: AppTheme.border),
        ),
        // User messages: plain text.
        // Bot messages: rendered markdown so bullet lists, bold text, and
        //   headers from Gemini's response display correctly.
        child: isUser
            ? Text(
                message.text,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: Colors.white,
                  height: 1.55,
                ),
              )
            : MarkdownBody(
                data: message.text,
                selectable: true,
                styleSheet: MarkdownStyleSheet(
                  p: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                    height: 1.55,
                  ),
                  strong: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  em: GoogleFonts.inter(
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.textPrimary,
                  ),
                  h1: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                  h2: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  h3: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                  listBullet: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                    height: 1.55,
                  ),
                  code: GoogleFonts.sourceCodePro(
                    fontSize: 13,
                    color: AppTheme.primary,
                    backgroundColor: AppTheme.primary.withValues(alpha: 0.08),
                  ),
                  codeblockDecoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.15),
                    ),
                  ),
                  blockquoteDecoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: AppTheme.secondary,
                        width: 3,
                      ),
                    ),
                  ),
                  blockquote: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppTheme.textSecondary,
                    fontStyle: FontStyle.italic,
                    height: 1.55,
                  ),
                  horizontalRuleDecoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppTheme.border, width: 1),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

// ─── Typing Indicator ─────────────────────────────────────────────────────────

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Thinking...',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Input Bar ────────────────────────────────────────────────────────────────

class _InputBar extends StatelessWidget {
  const _InputBar({required this.controller, required this.onSend});

  final TextEditingController controller;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: onSend,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(
                hintText: 'Ask about your budget, savings, or finances...',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                fillColor: AppTheme.background,
                filled: true,
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => onSend(controller.text),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: AppTheme.cardShadow,
              ),
              child: const Icon(
                Icons.send_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
