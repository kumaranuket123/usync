part of 'theme_bloc.dart';
sealed class ThemeEvent { const ThemeEvent(); }
final class ThemeLoaded  extends ThemeEvent { const ThemeLoaded(); }
final class ThemeChanged extends ThemeEvent { ThemeChanged(this.id); final String id; }
/// The phase to tint by (null: none, e.g. nobody tracks), and whether this user is the supporting partner.
final class ThemeCycleChanged extends ThemeEvent { ThemeCycleChanged({required this.phase, required this.isSupporter}); final CyclePhase? phase; final bool isSupporter; }
final class ThemeCycleTintSet extends ThemeEvent { ThemeCycleTintSet(this.on); final bool on; }
