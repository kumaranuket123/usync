import 'entities/cycle.dart';

/// Supportive, non-medical copy for the partner who is not tracking. Everyone's cycle feels different,
/// so every line is phrased as "may", never as a fact about how they feel.
class CycleTips {
  const CycleTips._();

  static String headline(CyclePhase p) => switch (p) {
    CyclePhase.menstrual  => 'Their period may be on. Energy can be low.',
    CyclePhase.follicular => 'Energy often comes back around now.',
    CyclePhase.ovulation  => 'They may feel social and full of energy.',
    CyclePhase.luteal     => 'Moods can be a little up and down at this point.',
  };

  static List<String> ideas(CyclePhase p) => switch (p) {
    CyclePhase.menstrual => const [
      'Bring their favourite snack or a warm drink',
      'Offer to take care of dinner or chores',
      'A heat pack, a cosy film and no plans can be perfect',
      'Ask what would help instead of guessing',
    ],
    CyclePhase.follicular => const [
      'Plan something new together',
      'A walk, a trip or a date out suits the mood',
      'Cheer on whatever they are starting',
    ],
    CyclePhase.ovulation => const [
      'A great time for a date night or seeing friends',
      'Tell them what you love about them',
      'Say yes to their ideas',
    ],
    CyclePhase.luteal => const [
      'Be extra patient and gentle',
      'Take small things off their plate',
      'Listen first; skip the quick fixes',
      'A little surprise goes a long way',
    ],
  };
}
