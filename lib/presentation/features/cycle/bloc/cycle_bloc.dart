import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/cycle_snapshot.dart';
import '../../../../domain/entities/cycle.dart';
import '../../../../domain/repositories/i_couple_repository.dart';
import '../../../../domain/repositories/i_cycle_repository.dart';
import '../../../../domain/watch_cycle_snapshot.dart';

part 'cycle_event.dart';
part 'cycle_state.dart';

class CycleBloc extends Bloc<CycleEvent, CycleState> {
  CycleBloc({
    required this.cycleRepository,
    required this.coupleRepository,
    DateTime Function()? now,
  })  : _now = now ?? DateTime.now,
        super(const CycleLoading()) {
    on<CycleOpened>(_onOpened);
    on<CycleSnapshotChanged>(_onSnapshot);
    on<CycleTrackingSet>(_onTracking);
    on<CyclePartnerLoggingSet>(_onPartnerLogging);
    on<CycleLogAdded>(_onLogAdded);
    on<CycleLogDeleted>(_onLogDeleted);
    on<CycleNoticeShown>((_, emit) {
      final s = state;
      if (s is CycleReady) emit(s.copyWith(clearNotice: true));
    });
  }

  final ICycleRepository  cycleRepository;
  final ICoupleRepository coupleRepository;
  final DateTime Function() _now;

  StreamSubscription<CycleSnapshot>? _sub;
  String _coupleId = '';
  String _userId   = '';

  Future<void> _onOpened(CycleOpened e, Emitter<CycleState> emit) async {
    _coupleId = e.coupleId;
    _userId   = e.userId;
    await _sub?.cancel();
    _sub = watchCycleSnapshot(
      couples:  coupleRepository,
      cycle:    cycleRepository,
      coupleId: e.coupleId,
      userId:   e.userId,
      now:      _now,
    ).listen((s) => add(CycleSnapshotChanged(s)), onError: (Object _) {});
  }

  void _onSnapshot(CycleSnapshotChanged e, Emitter<CycleState> emit) {
    final s = state;
    emit(s is CycleReady ? s.copyWith(snapshot: e.snapshot) : CycleReady(snapshot: e.snapshot));
  }

  CycleReady? get _ready => state is CycleReady ? state as CycleReady : null;

  Future<void> _onTracking(CycleTrackingSet e, Emitter<CycleState> emit) async {
    final s = _ready;
    if (s == null || s.busy) return;
    emit(s.copyWith(busy: true));
    try {
      await coupleRepository.setCycleTracker(_coupleId, e.on ? _userId : null);
      emit((_ready ?? s).copyWith(busy: false));
    } catch (_) {
      emit((_ready ?? s).copyWith(busy: false, notice: 'Could not change that. Check your connection and try again.'));
    }
  }

  Future<void> _onPartnerLogging(CyclePartnerLoggingSet e, Emitter<CycleState> emit) async {
    final s = _ready;
    if (s == null || s.busy || s.snapshot.role != CycleRole.tracker) return;
    emit(s.copyWith(busy: true));
    try {
      await coupleRepository.setCyclePartnerLogging(_coupleId, e.on);
      emit((_ready ?? s).copyWith(busy: false));
    } catch (_) {
      emit((_ready ?? s).copyWith(busy: false, notice: 'Could not change that. Check your connection and try again.'));
    }
  }

  Future<void> _onLogAdded(CycleLogAdded e, Emitter<CycleState> emit) async {
    final s = _ready;
    if (s == null || s.busy || !s.snapshot.canLog) return;
    final today = DateTime(_now().year, _now().month, _now().day);
    final day   = DateTime(e.date.year, e.date.month, e.date.day);
    if (day.isAfter(today)) {
      emit(s.copyWith(notice: 'Pick today or an earlier day.'));
      return;
    }
    final duplicate = s.snapshot.logs.any((l) => l.type == e.type && l.date == day && e.type != CycleLogType.note && e.type != CycleLogType.symptom);
    if (duplicate) {
      emit(s.copyWith(notice: 'That is already logged for this day.'));
      return;
    }
    emit(s.copyWith(busy: true));
    try {
      final sent = await cycleRepository.addLog(
        _coupleId, _userId, e.type, day,
        trackerId: s.snapshot.trackerId,
        flow: e.flow, symptoms: e.symptoms, note: e.note,
      );
      emit((_ready ?? s).copyWith(
        busy: false,
        notice: sent ? null : 'You are offline. This will be saved when you are back online.',
      ));
    } catch (_) {
      emit((_ready ?? s).copyWith(busy: false, notice: 'Could not save that. Try again in a moment.'));
    }
  }

  Future<void> _onLogDeleted(CycleLogDeleted e, Emitter<CycleState> emit) async {
    final s = _ready;
    if (s == null || !s.snapshot.canLog) return;
    // The tracker can remove any entry; the partner only the ones they added themselves.
    final mine = s.snapshot.logs.any((l) => l.id == e.id && l.userId == _userId);
    if (s.snapshot.role != CycleRole.tracker && !mine) return;
    try {
      await cycleRepository.deleteLog(e.id);
    } catch (_) {
      emit(s.copyWith(notice: 'Could not remove that. Check your connection and try again.'));
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
