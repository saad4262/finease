import 'package:flutter/services.dart';

/// Centralised haptic feedback utility.
///
/// Usage:
///   AppFeedback.light();   // subtle selection click
///   AppFeedback.success(); // single medium pulse — confirms save/action
///   AppFeedback.error();   // double heavy pulse — signals failure
///   AppFeedback.warning(); // single heavy pulse — budget alert, etc.
abstract final class AppFeedback {
  /// Subtle click — category select, toggle, chip tap.
  static Future<void> light() => HapticFeedback.selectionClick();

  /// Single medium pulse — primary button press.
  static Future<void> medium() => HapticFeedback.mediumImpact();

  /// Confirms a successful operation (saved, synced, etc.).
  static Future<void> success() => HapticFeedback.lightImpact();

  /// Double heavy pulse — error, validation failure.
  static Future<void> error() async {
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await HapticFeedback.heavyImpact();
  }

  /// Single heavy pulse — warning, budget exceeded alert.
  static Future<void> warning() => HapticFeedback.heavyImpact();

  /// Rapid triple light — countdown / refresh.
  static Future<void> pulse() async {
    for (var i = 0; i < 3; i++) {
      await HapticFeedback.lightImpact();
      if (i < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
    }
  }
}
