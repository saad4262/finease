import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/app_config.dart';
import '../services/app_config_service.dart';
import '../widgets/app_config_gate.dart';
import '../theme/app_theme.dart';
import 'budget/ai_budget_advisor_page.dart';
import 'chatbot/chatbot_page.dart';
import 'home/home_page.dart';
import 'loans/loan_simulator_page.dart';
import 'profile/profile_page.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold>
    with TickerProviderStateMixin {
  int _selectedIndex = 0;
  late final List<AnimationController> _rippleControllers;

  @override
  void initState() {
    super.initState();
    _rippleControllers = List.generate(
      5,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 250),
      ),
    );
    _rippleControllers[0].forward();
  }

  @override
  void dispose() {
    for (final c in _rippleControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _onItemTapped(int index) {
    if (index == _selectedIndex) return;
    _rippleControllers[_selectedIndex].reverse();
    setState(() => _selectedIndex = index);
    _rippleControllers[index].forward();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppConfig>(
      stream: AppConfigService().watchConfig(),
      initialData: AppConfig.defaults(),
      builder: (context, snapshot) {
        final config = snapshot.data ?? AppConfig.defaults();
        final primaryColor = appConfigColor(
          config.primaryColorHex,
          AppTheme.primary,
        );
        if (config.maintenanceMode) {
          return Scaffold(
            backgroundColor: AppTheme.background,
            body: AppBlockedView(
              title: '${config.brandName} is under maintenance',
              message: config.supportMessage,
              icon: Icons.construction_rounded,
              color: primaryColor,
            ),
          );
        }

        final pages = [
          HomePage(appConfig: config),
          const AIBudgetAdvisorPage(),
          const LoanSimulatorPage(embedded: true),
          config.chatbotEnabled
              ? const ChatbotPage(embedded: true)
              : AppBlockedView(
                  title: 'AI chatbot is paused',
                  message: config.supportMessage,
                  icon: Icons.smart_toy_outlined,
                  color: primaryColor,
                ),
          const ProfilePage(),
        ];

        return Scaffold(
          extendBody: true,
          backgroundColor: AppTheme.background,
          body: Column(
            children: [
              AppAnnouncementBanner(config: config),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: pages,
                ),
              ),
            ],
          ),
          bottomNavigationBar: _PremiumNavBar(
            selectedIndex: _selectedIndex,
            onTap: _onItemTapped,
            rippleControllers: _rippleControllers,
            config: config,
          ),
        );
      },
    );
  }
}

// ─── Premium Bottom Navigation Bar ──────────────────────────────────────────

class _PremiumNavBar extends StatelessWidget {
  const _PremiumNavBar({
    required this.selectedIndex,
    required this.onTap,
    required this.rippleControllers,
    required this.config,
  });

  final int selectedIndex;
  final ValueChanged<int> onTap;
  final List<AnimationController> rippleControllers;
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final items = [
      _NavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
      _NavItem(icon: Icons.wallet_outlined, activeIcon: Icons.wallet_rounded, label: 'Budget'),
      _NavItem(icon: Icons.calculate_outlined, activeIcon: Icons.calculate_rounded, label: 'Loans'),
      _NavItem(
        icon: Icons.smart_toy_outlined,
        activeIcon: Icons.smart_toy_rounded,
        label: 'AI',
        enabled: config.chatbotEnabled,
      ),
      _NavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: 72,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: AppTheme.border,
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.charcoal.withValues(alpha: 0.10),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                  spreadRadius: 0,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(items.length, (i) {
                return _NavTile(
                  item: items[i],
                  isSelected: selectedIndex == i,
                  controller: rippleControllers[i],
                  onTap: () => onTap(i),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.enabled = true,
  });
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool enabled;
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.item,
    required this.isSelected,
    required this.controller,
    required this.onTap,
  });

  final _NavItem item;
  final bool isSelected;
  final AnimationController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppTheme.primary;
    final inactiveColor = item.enabled
        ? AppTheme.textSecondary
        : AppTheme.textHint;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              width: 42,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected
                    ? activeColor.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isSelected ? item.activeIcon : item.icon,
                color: isSelected ? activeColor : inactiveColor,
                size: 22,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? activeColor : inactiveColor,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              width: isSelected ? 16 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: activeColor,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
