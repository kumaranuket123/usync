part of 'cycle_bloc.dart';

sealed class CycleState { const CycleState(); }

final class CycleLoading extends CycleState { const CycleLoading(); }

final class CycleReady extends CycleState {
  const CycleReady({required this.snapshot, this.notice, this.busy = false});
  final CycleSnapshot snapshot;
  /// A one-off message for a snackbar (an error, or "saved on this phone").
  final String? notice;
  final bool busy;

  CycleReady copyWith({CycleSnapshot? snapshot, String? notice, bool clearNotice = false, bool? busy}) => CycleReady(
        snapshot: snapshot ?? this.snapshot,
        notice:   clearNotice ? null : (notice ?? this.notice),
        busy:     busy ?? this.busy,
      );
}
