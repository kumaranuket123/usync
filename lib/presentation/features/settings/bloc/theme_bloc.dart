import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/cycle_phase_colors.dart';
import '../../../../core/theme/themes/midnight_purple.dart';
import '../../../../data/datasources/local/prefs_source.dart';
import '../../../../domain/entities/cycle.dart';

part 'theme_event.dart';
part 'theme_state.dart';

class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  ThemeBloc({required this.prefsSource})
      : super(ThemeState(
          activeThemeId: MidnightPurpleTheme.id,
          themeData: AppTheme.build(MidnightPurpleTheme.tokens),
        )) {
    on<ThemeLoaded>(_onLoaded);
    on<ThemeChanged>(_onChanged);
    on<ThemeCycleChanged>(_onCycleChanged);
    on<ThemeCycleTintSet>(_onTintSet);
  }

  final PrefsSource prefsSource;
  String       _id = MidnightPurpleTheme.id;
  CyclePhase?  _phase;
  bool         _isSupporter = false;

  /// The user's choice, else the default by role (see [cycleTintActive]).
  bool get _tintOn => cycleTintActive(phase: _phase, isSupporter: _isSupporter, chosen: prefsSource.cycleTint);

  ThemeState _build() {
    final base = AppTheme.tokensFor(_id);
    final tint = _tintOn;
    return ThemeState(
      activeThemeId: _id,
      themeData:     AppTheme.build(tint ? tintForPhase(base, _phase!) : base),
      cyclePhase:    _phase,
      cycleTintOn:   tint,
    );
  }

  void _onLoaded(ThemeLoaded _, Emitter<ThemeState> emit) {
    _id = prefsSource.themeId;
    emit(_build());
  }

  Future<void> _onChanged(ThemeChanged e, Emitter<ThemeState> emit) async {
    await prefsSource.setThemeId(e.id);
    _id = e.id;
    emit(_build());
  }

  void _onCycleChanged(ThemeCycleChanged e, Emitter<ThemeState> emit) {
    if (e.phase == _phase && e.isSupporter == _isSupporter) return;
    _phase = e.phase;
    _isSupporter = e.isSupporter;
    emit(_build());
  }

  Future<void> _onTintSet(ThemeCycleTintSet e, Emitter<ThemeState> emit) async {
    await prefsSource.setCycleTint(e.on);
    emit(_build());
  }
}
