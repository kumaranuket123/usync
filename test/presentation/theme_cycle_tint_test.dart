import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/theme/cycle_phase_colors.dart';
import 'package:usync/core/theme/themes/ocean_blue.dart';
import 'package:usync/domain/entities/cycle.dart';

void main() {
  group('cycleTintActive', () {
    test('no phase: never tinted, whatever was chosen', () {
      expect(cycleTintActive(phase: null, isSupporter: true, chosen: true), isFalse);
    });

    test('until they choose: the supporting partner is tinted, the tracker is not', () {
      expect(cycleTintActive(phase: CyclePhase.luteal, isSupporter: true, chosen: null), isTrue);
      expect(cycleTintActive(phase: CyclePhase.luteal, isSupporter: false, chosen: null), isFalse);
    });

    test('their own choice wins over the default, in both directions', () {
      expect(cycleTintActive(phase: CyclePhase.luteal, isSupporter: false, chosen: true), isTrue);
      expect(cycleTintActive(phase: CyclePhase.luteal, isSupporter: true, chosen: false), isFalse);
    });
  });

  group('tintForPhase', () {
    final base = OceanBlueTheme.tokens;

    test('swaps the accent but keeps the chosen theme\'s backgrounds, text and secondary', () {
      for (final phase in CyclePhase.values) {
        final tinted = tintForPhase(base, phase);
        expect(tinted.primary, phase.color);
        expect(tinted.bg1, base.bg1);
        expect(tinted.bg2, base.bg2);
        expect(tinted.secondary, base.secondary);
        expect(tinted.textPrimary, base.textPrimary);
      }
    });

    test('every phase has its own colour', () {
      expect({for (final p in CyclePhase.values) p.color}.length, CyclePhase.values.length);
    });

    test('the glow follows the accent', () {
      final tinted = tintForPhase(base, CyclePhase.ovulation);
      expect(tinted.primaryGlow.single.color.toARGB32() & 0xFFFFFF, CyclePhase.ovulation.color.toARGB32() & 0xFFFFFF);
    });
  });
}
