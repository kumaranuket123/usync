import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/repositories/i_backup_repository.dart';

part 'backup_event.dart';
part 'backup_state.dart';

class BackupBloc extends Bloc<BackupEvent, BackupState> {
  BackupBloc({required this.backupRepository}) : super(BackupState(settings: backupRepository.settings)) {
    on<BackupLooked>(_onLook);
    on<BackupRequested>(_onBackUp);
    on<BackupRestoreRequested>(_onRestore);
    on<BackupDeleteRequested>(_onDelete);
    on<BackupFrequencyChanged>((e, emit) => _setting(emit, () => backupRepository.setFrequency(e.frequency)));
    on<BackupMediaToggled>((e, emit) => _setting(emit, () => backupRepository.setIncludeMedia(e.include)));
    on<BackupMobileDataToggled>((e, emit) => _setting(emit, () => backupRepository.setMobileData(e.allowed)));
  }

  final IBackupRepository backupRepository;

  /// One long operation at a time: a second tap while one runs does nothing.
  Future<void> _run(Emitter<BackupState> emit, String busy, Future<void> Function() body) async {
    if (state.busy != null) return;
    emit(state.copyWith(busy: busy, clearReplace: true));
    try {
      await body();
    } on BackupWouldReplace catch (e) {
      emit(state.copyWith(replace: e.existing, shrinks: e.shrinks, found: e.existing, looked: true));
    } on BackupException catch (e) {
      emit(state.copyWith(notice: e.message));
    } finally {
      emit(state.copyWith(clearBusy: true, settings: backupRepository.settings));
    }
  }

  Future<void> _setting(Emitter<BackupState> emit, Future<void> Function() change) async {
    try {
      await change();
    } on BackupException catch (e) {
      emit(state.copyWith(notice: e.message));
    }
    emit(state.copyWith(settings: backupRepository.settings));
  }

  BackupProgress _progress(Emitter<BackupState> emit, String what) => (done, total) {
        if (!emit.isDone) emit(state.copyWith(busy: '$what ${done + 1} of $total…'));
      };

  Future<void> _onLook(BackupLooked e, Emitter<BackupState> emit) => _run(emit, 'Looking in Google Drive…', () async {
        final found = await backupRepository.find(userId: e.userId);
        emit(state.copyWith(found: found, clearFound: found == null, looked: true));
      });

  Future<void> _onBackUp(BackupRequested e, Emitter<BackupState> emit) => _run(emit, 'Backing up…', () async {
        final info = await backupRepository.backUp(
            userId: e.userId, coupleId: e.coupleId, replace: e.replace, onProgress: _progress(emit, 'Uploading'));
        emit(state.copyWith(found: info, looked: true, notice: 'Chat backed up to your Google Drive'));
      });

  Future<void> _onRestore(BackupRestoreRequested e, Emitter<BackupState> emit) => _run(emit, 'Restoring…', () async {
        final result = await backupRepository.restore(userId: e.userId, coupleId: e.coupleId, onProgress: _progress(emit, 'Restoring'));
        final added = result.added, failed = result.mediaFailed;
        final done = added == 0 ? 'Everything in the backup is already on this phone' : 'Restored $added ${added == 1 ? 'message' : 'messages'}';
        emit(state.copyWith(
            notice: failed == 0
                ? done
                : '${added == 0 ? '' : '$done. '}$failed ${failed == 1 ? 'file' : 'files'} could not be fetched: tap Restore to try again'));
      });

  Future<void> _onDelete(BackupDeleteRequested e, Emitter<BackupState> emit) => _run(emit, 'Deleting…', () async {
        await backupRepository.delete(userId: e.userId);
        emit(state.copyWith(clearFound: true, looked: true, notice: 'Backup deleted from Google Drive'));
      });
}
