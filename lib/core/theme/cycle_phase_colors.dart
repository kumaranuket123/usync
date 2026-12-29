import 'package:flutter/material.dart';

import '../../domain/entities/cycle.dart';
import 'usync_theme_data.dart';

extension CyclePhaseColors on CyclePhase {
  /// The accent the app takes on in this phase.
  Color get color => switch (this) {
    CyclePhase.menstrual  => const Color(0xFFE5486B),
    CyclePhase.follicular => const Color(0xFF2DD4A4),
    CyclePhase.ovulation  => const Color(0xFFFFB02E),
    CyclePhase.luteal     => const Color(0xFF8B7CF6),
  };
}

/// [tokens] with the primary accent swapped for the phase colour. Backgrounds, text and the secondary
/// colour stay as the user chose them, so the app is still their theme, just warmed by the phase.
UsyncThemeData tintForPhase(UsyncThemeData tokens, CyclePhase phase) {
  final c    = phase.color;
  final soft = Color.lerp(c, Colors.white, 0.35)!;
  return tokens.copyWith(
    primary:         c,
    primarySoft:     soft,
    primaryGradient: LinearGradient(colors: [c, tokens.secondary]),
    primaryGlow:     [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 30)],
    orbGlow:         [BoxShadow(color: c.withValues(alpha: 0.4), blurRadius: 50)],
  );
}

/// Whether the app is tinted by the cycle phase: only when there is a phase to show, and then by the
/// user's own choice ([chosen]) or, until they choose, by role: the supporting partner gets the tint,
/// the one tracking does not.
bool cycleTintActive({required CyclePhase? phase, required bool isSupporter, required bool? chosen}) =>
    phase != null && (chosen ?? isSupporter);
