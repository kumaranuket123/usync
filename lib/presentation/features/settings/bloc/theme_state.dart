part of 'theme_bloc.dart';
class ThemeState {
  const ThemeState({
    required this.activeThemeId,
    required this.themeData,
    this.cyclePhase,
    this.cycleTintOn = false,
  });
  final String    activeThemeId;
  final ThemeData themeData;
  /// Today's phase when there is one to show (a cycle is being tracked); null otherwise.
  final CyclePhase? cyclePhase;
  /// Whether [themeData] carries the phase tint.
  final bool        cycleTintOn;
}
