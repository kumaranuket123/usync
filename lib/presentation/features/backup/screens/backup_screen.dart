import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../domain/repositories/i_backup_repository.dart';
import '../../../shared/widgets/neon_back_button.dart';
import '../../../shared/widgets/toggle_switch.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/backup_bloc.dart';

class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthBloc>().state;
    final userId = auth is Authenticated ? auth.user.id : '';
    final coupleId = auth is Authenticated ? (auth.user.coupleId ?? '') : '';
    return BlocProvider(
      create: (_) => GetIt.I<BackupBloc>(),
      child: _BackupView(userId: userId, coupleId: coupleId),
    );
  }
}

class _BackupView extends StatelessWidget {
  const _BackupView({required this.userId, required this.coupleId});
  final String userId, coupleId;

  static String _when(DateTime t) => DateFormat('d MMM yyyy, HH:mm').format(t.toLocal());

  static String _size(int bytes) =>
      bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  static Future<bool> _confirm(BuildContext context, String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: AppColors.bg2,
          title: Text(title, style: const TextStyle(color: Colors.white)),
          content: Text(body, style: AppTextStyles.bodyMuted),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted))),
            TextButton(onPressed: () => Navigator.pop(dialog, true), child: Text(action, style: const TextStyle(color: AppColors.error))),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final ready = userId.isNotEmpty && coupleId.isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg1,
      body: SafeArea(
        child: MultiBlocListener(
          listeners: [
            BlocListener<BackupBloc, BackupState>(
              listenWhen: (a, b) => a.notices != b.notices,
              listener: (context, state) => ScaffoldMessenger.of(context).showSnackBar(appSnackBar(content: Text(state.notice!))),
            ),
            BlocListener<BackupBloc, BackupState>(
              listenWhen: (a, b) => b.replace != null && a.replace != b.replace,
              listener: (context, state) async {
                final bloc = context.read<BackupBloc>();
                final old = state.replace!;
                final ok = await _confirm(
                    context,
                    'Replace your backup?',
                    state.shrinks
                        ? 'The backup from ${_when(old.createdAt)} has ${old.messages} messages, more than twice what is on this phone. '
                            'Backing up now replaces it and the rest are lost. To keep them, cancel and tap Restore first.'
                        : 'Google Drive has a backup from ${_when(old.createdAt)} with ${old.messages} messages that has not been restored on this phone. '
                            'Backing up now replaces it. To keep those messages, cancel and tap Restore first. '
                            'A backup from an earlier connection can no longer be opened.',
                    'Replace');
                if (ok) bloc.add(BackupRequested(userId: userId, coupleId: coupleId, replace: true));
              },
            ),
          ],
          child: BlocBuilder<BackupBloc, BackupState>(
            builder: (context, state) {
              final bloc = context.read<BackupBloc>();
              final settings = state.settings;
              final idle = ready && state.busy == null;
              final found = state.found;
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                children: [
                  Row(children: [
                    const NeonBackButton(),
                    const SizedBox(width: 14),
                    Text('Chat backup', style: AppTextStyles.h2.copyWith(fontSize: 24)),
                  ]),
                  const SizedBox(height: 16),
                  Text(
                    'Your chat is kept on this phone only. Back it up to your own Google Drive to get it back on a new phone. '
                    'The backup is encrypted so only you and your partner could read it. Messages with a vanish timer are never included. '
                    'To restore on a new phone, first restore your keys in Profile → Security.',
                    style: AppTextStyles.bodyMuted,
                  ),
                  const SizedBox(height: 16),
                  Text(settings.lastBackupAt == null ? 'This phone has no backup yet' : 'Last backup: ${_when(settings.lastBackupAt!)}',
                      style: AppTextStyles.body),
                  if (settings.paused)
                    Text('Automatic backup is paused so it does not replace your backup. Tap Back up now or Restore to decide.',
                        style: AppTextStyles.labelSmall.copyWith(color: AppColors.error)),
                  if (state.looked)
                    Text(
                      found == null
                          ? 'No backup in Google Drive'
                          : 'In Google Drive: ${_when(found.createdAt)} · ${found.messages} messages · ${_size(found.bytes)}'
                              '${found.includesMedia ? '' : ' · without photos and voice notes'}',
                      style: AppTextStyles.labelSmall,
                    ),
                  if (state.busy != null) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(color: AppColors.pink),
                    const SizedBox(height: 6),
                    Text(state.busy!, style: AppTextStyles.labelSmall),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: idle ? () => bloc.add(BackupRequested(userId: userId, coupleId: coupleId)) : null,
                    child: const Text('Back up now'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: idle ? () => bloc.add(BackupRestoreRequested(userId: userId, coupleId: coupleId)) : null,
                    child: const Text('Restore from Google Drive'),
                  ),
                  TextButton(
                    onPressed: idle ? () => bloc.add(BackupLooked(userId)) : null,
                    child: const Text('Check Google Drive'),
                  ),
                  const SizedBox(height: 16),
                  Text('BACK UP AUTOMATICALLY', style: AppTextStyles.labelCaps),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final f in BackupFrequency.values)
                      ChoiceChip(
                        label: Text(f.label),
                        selected: settings.frequency == f,
                        onSelected: idle ? (_) => bloc.add(BackupFrequencyChanged(f)) : null,
                      ),
                  ]),
                  Text('Runs when you open Usync and a backup is due.', style: AppTextStyles.labelSmall),
                  const SizedBox(height: 14),
                  _Toggle('Include photos and voice notes', settings.includeMedia, (v) => bloc.add(BackupMediaToggled(v))),
                  _Toggle('Use mobile data for automatic backups', settings.mobileData, (v) => bloc.add(BackupMobileDataToggled(v))),
                  const SizedBox(height: 20),
                  TextButton(
                    onPressed: idle
                        ? () async {
                            if (await _confirm(context, 'Delete the backup?',
                                'This removes your chat backup from Google Drive and turns automatic backup off. The chat on this phone stays.', 'Delete')) {
                              bloc.add(BackupDeleteRequested(userId));
                            }
                          }
                        : null,
                    child: const Text('Delete backup from Google Drive', style: TextStyle(color: AppColors.error)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.title, this.value, this.onChanged);
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(title, style: AppTextStyles.body.copyWith(fontSize: 15))),
          ToggleSwitch(value: value, onChanged: onChanged),
        ]),
      );
}
