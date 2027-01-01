import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../crypto/content_cipher.dart';
import '../crypto/crypto_service.dart';
import '../../data/datasources/remote/encryption_backend.dart';
import '../../data/repositories/encryption_context.dart';
import '../../data/repositories/encryption_repository.dart';
import '../../domain/repositories/i_encryption_repository.dart';
import '../../presentation/features/security/bloc/security_bloc.dart';
import '../crypto/key_service.dart';
import '../crypto/device_key.dart';
import '../../data/datasources/local/protected_boxes.dart';
import '../../data/datasources/local/local_memory_images.dart';
import '../crypto/secure_key_store.dart';
import '../../data/datasources/local/hive_source.dart';
import '../../data/datasources/local/prefs_source.dart';
import '../../data/datasources/remote/couple_channel_source.dart';
import '../../data/datasources/remote/storage_source.dart';
import '../../data/datasources/remote/supabase_auth_source.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/canvas_repository.dart';
import '../../data/repositories/couple_repository.dart';
import '../../data/repositories/memory_repository.dart';
import '../../data/repositories/cycle_repository.dart';
import '../../data/repositories/mood_repository.dart';
import '../services/cycle_sync.dart';
import '../../data/datasources/local/flutter_secure_key_store.dart';
import '../../data/repositories/access_repository.dart';
import '../../data/repositories/bucket_repository.dart';
import '../../data/datasources/local/chat_local_source.dart';
import '../../data/datasources/local/notification_local_source.dart';
import '../../data/datasources/remote/chat_media_source.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/datasources/remote/drive_backup_source.dart';
import '../../data/repositories/backup_repository.dart';
import '../../domain/repositories/i_backup_repository.dart';
import '../../presentation/features/backup/bloc/backup_bloc.dart';
import '../../data/repositories/game_repository.dart';
import '../../data/repositories/pen_fight_repository.dart';
import '../../data/repositories/race_repository.dart';
import '../../data/repositories/slap_repository.dart';
import '../../data/repositories/question_repository.dart';
import '../../data/repositories/notification_repository.dart';
import '../../data/datasources/local/identity_cache.dart';
import '../../data/datasources/local/session_cache.dart';
import '../../data/repositories/legacy_content_sealer.dart';
import '../../data/repositories/location_repository.dart';
import '../../data/repositories/milestone_repository.dart';
import '../../domain/repositories/i_milestone_repository.dart';
import '../services/outbox_service.dart';
import '../services/reminder_service.dart';
import '../services/app_lock_service.dart';
import '../services/share_intake_service.dart';
import '../../data/repositories/touch_repository.dart';
import '../../domain/repositories/i_auth_repository.dart';
import '../../domain/repositories/i_canvas_repository.dart';
import '../../domain/repositories/i_couple_repository.dart';
import '../../domain/repositories/i_memory_repository.dart';
import '../../domain/repositories/i_cycle_repository.dart';
import '../../domain/repositories/i_mood_repository.dart';
import '../../domain/repositories/i_access_repository.dart';
import '../../domain/repositories/i_bucket_repository.dart';
import '../../domain/repositories/i_chat_repository.dart';
import '../../domain/repositories/i_game_repository.dart';
import '../../domain/repositories/i_pen_fight_repository.dart';
import '../../domain/repositories/i_race_repository.dart';
import '../../domain/repositories/i_slap_repository.dart';
import '../../domain/repositories/i_question_repository.dart';
import '../../domain/repositories/i_notification_repository.dart';
import '../../domain/repositories/i_location_repository.dart';
import '../../domain/repositories/i_touch_repository.dart';
import '../../presentation/features/auth/bloc/auth_bloc.dart';
import '../../presentation/features/canvas/bloc/canvas_bloc.dart';
import '../../presentation/features/home/bloc/home_bloc.dart';
import '../../presentation/features/memory/bloc/memory_bloc.dart';
import '../../presentation/features/cycle/bloc/cycle_bloc.dart';
import '../../presentation/features/mood/bloc/mood_bloc.dart';
import '../../presentation/features/mood_insights/bloc/mood_insights_bloc.dart';
import '../../presentation/features/long_distance/bloc/long_distance_bloc.dart';
import '../../presentation/features/bucket/bloc/bucket_bloc.dart';
import '../../presentation/features/chat/bloc/chat_bloc.dart';
import '../../presentation/features/chat/bloc/chat_media_bloc.dart';
import '../../presentation/features/games/bloc/cards_bloc.dart';
import '../../presentation/features/games/bloc/games_bloc.dart';
import '../../presentation/features/games/bloc/quiz_bloc.dart';
import '../../presentation/features/games/bloc/pen_fight_bloc.dart';
import '../../presentation/features/games/bloc/race_bloc.dart';
import '../../presentation/features/games/bloc/slap_bloc.dart';
import '../../presentation/features/games/bloc/tic_tac_toe_bloc.dart';
import '../../presentation/features/games/bloc/would_you_rather_bloc.dart';
import '../../presentation/features/question/bloc/question_bloc.dart';
import '../../presentation/features/notifications/bloc/notification_bloc.dart';
import '../../presentation/features/pairing/bloc/pairing_bloc.dart';
import '../../presentation/features/profile/bloc/profile_bloc.dart';
import '../../presentation/features/settings/bloc/settings_bloc.dart';
import '../../presentation/features/settings/bloc/theme_bloc.dart';
import '../../presentation/features/timeline/bloc/timeline_bloc.dart';
import '../../presentation/features/location/bloc/location_bloc.dart';
import '../../presentation/features/touch_sync/bloc/touch_sync_bloc.dart';
import '../../presentation/features/widgets_showcase/bloc/widgets_bloc.dart';

final GetIt getIt = GetIt.instance;

Future<void> setupLocator() async {
  // ── External ──────────────────────────────────────────────────
  final prefs = await SharedPreferences.getInstance();
  getIt.registerSingleton<SharedPreferences>(prefs);
  getIt.registerSingleton<SupabaseClient>(Supabase.instance.client);

  // ── Data sources ──────────────────────────────────────────────
  getIt.registerLazySingleton<SupabaseAuthSource>(
    () => SupabaseAuthSource(client: getIt()),
  );
  getIt.registerLazySingleton<StorageSource>(() => StorageSource(client: getIt()));
  getIt.registerLazySingleton<CoupleChannelSource>(
    () => CoupleChannelSource(client: getIt()),
  );
  getIt.registerLazySingleton<HiveSource>(() => HiveSource());
  getIt.registerLazySingleton<PrefsSource>(
    () => PrefsSource(prefs: getIt()),
  );

  // ── Encryption (not used by any feature yet) ──────────────────
  getIt.registerLazySingleton<SecureKeyStore>(() => const FlutterSecureKeyStore());
  getIt.registerLazySingleton<CryptoService>(() => CryptoService());
  getIt.registerLazySingleton<KeyServiceFor>(
    () => (userId) => KeyService(store: getIt(), crypto: getIt(), namespace: userId),
  );
  getIt.registerLazySingleton<DeviceKey>(() => DeviceKey(store: getIt()));
  getIt.registerLazySingleton<ContentCipher>(
    () => ContentCipher(
      keysFor: getIt(),
      currentUserId: () => getIt<SupabaseClient>().auth.currentUser?.id,
      crypto: getIt(),
    ),
  );
  getIt.registerLazySingleton<EncryptionBackend>(() => SupabaseEncryptionBackend(client: getIt()));

  getIt.registerLazySingleton<AppLockService>(() => AppLockService(prefs: getIt()));
  getIt.registerLazySingleton<ShareIntakeService>(ShareIntakeService.new);
  getIt.registerLazySingleton<ReminderService>(() => ReminderService(scheduler: PluginReminderScheduler()));

  // ── Offline support ───────────────────────────────────────────
  // Changes made without a connection wait in the outbox; the session cache
  // keeps who you are, your couple and recent data so the app can start offline.
  // Both boxes (and the pictures kept on the phone) are encrypted with a key that only lives in the
  // Keystore / Keychain. The old unencrypted boxes are copied over once and deleted.
  final (sessionBox, outboxBox, chatLocal) = await _openLocalBoxes();
  getIt.registerSingleton<ChatLocalSource>(chatLocal);
  getIt.registerSingleton<NotificationLocalSource>(await _openNotificationSource());
  getIt.registerSingleton<SessionCache>(SessionCache(box: sessionBox));
  getIt.registerSingleton<IdentityCache>(IdentityCache());
  getIt.registerSingleton<OutboxService>(OutboxService(box: outboxBox));

  // ── Repositories ──────────────────────────────────────────────
  getIt.registerLazySingleton<IAuthRepository>(
    () => AuthRepository(
      authSource: getIt(),
      client: getIt(),
      prefsSource: getIt(),
      sessionCache: getIt(),
      outbox: getIt(),
      identity: getIt(),
      channels: getIt(),
      storage: getIt(),
      wipeKeys: (userId) => getIt<KeyServiceFor>()(userId).clearAll(),
      deleteBackup: (userId) => getIt<BackupRepository>().deleteSilently(userId),
      cancelReminders: () => getIt<ReminderService>().cancelAll(),
      clearChat: () async {
        await getIt<IChatRepository>().reset();
        await getIt<INotificationRepository>().reset();
      },
    ),
  );
  getIt.registerLazySingleton<ICoupleRepository>(
    () => CoupleRepository(
      client: getIt(),
      channelSource: getIt(),
      notifications: getIt(),
      storage: getIt(),
      sessionCache: getIt(),
      identity: getIt(),
      cipher: getIt(),
      cancelReminders: () => getIt<ReminderService>().cancelAll(),
      clearChat: () async {
        await getIt<IChatRepository>().reset();
        await getIt<INotificationRepository>().reset();
      },
    ),
  );
  getIt.registerLazySingleton<IMoodRepository>(
    () => MoodRepository(
      client: getIt(),
      notifications: getIt(),
      outbox: getIt(),
      sessionCache: getIt(),
      cipher: getIt(),
    ),
  );
  getIt.registerLazySingleton<ICycleRepository>(
    () => CycleRepository(
      client: getIt(),
      notifications: getIt(),
      outbox: getIt(),
      sessionCache: getIt(),
      cipher: getIt(),
    ),
  );
  getIt.registerLazySingleton<CycleSync>(
    () => CycleSync(
      auth: getIt(),
      couples: getIt(),
      cycle: getIt(),
      reminders: getIt(),
    ),
  );
  getIt.registerLazySingleton<IAccessRepository>(
    () => AccessRepository(client: getIt(), prefs: getIt()),
  );
  getIt.registerLazySingleton<IEncryptionRepository>(
    () => EncryptionRepository(
      backend: getIt(),
      context: AppEncryptionContext(authRepository: getIt(), coupleRepository: getIt()),
      keysFor: getIt(),
    ),
  );
  getIt.registerLazySingleton<IBucketRepository>(
    () => BucketRepository(
      client: getIt(),
      notifications: getIt(),
      outbox: getIt(),
      sessionCache: getIt(),
      cipher: getIt(),
    ),
  );
  getIt.registerLazySingleton<ChatMediaSource>(
    () => ChatMediaSource(client: getIt()),
  );
  getIt.registerLazySingleton<IChatRepository>(
    () => ChatRepository(
      client: getIt(), media: getIt(), notifications: getIt(), outbox: getIt(), cipher: getIt(), channelSource: getIt(), prefs: getIt(),
      local: getIt(),
    ),
  );
  getIt.registerLazySingleton<BackupStore>(
    () => DriveBackupSource(ensureInit: getIt<SupabaseAuthSource>().ensureGoogleInit),
  );
  getIt.registerLazySingleton<BackupRepository>(
    () => BackupRepository(
      store: getIt(), local: getIt(), cipher: getIt(), prefs: getIt(),
      onMobileData: () async {
        final links = await Connectivity().checkConnectivity();
        return !links.contains(ConnectivityResult.wifi) && !links.contains(ConnectivityResult.ethernet);
      },
    ),
  );
  getIt.registerLazySingleton<IBackupRepository>(() => getIt<BackupRepository>());
  getIt.registerLazySingleton<IPenFightRepository>(
    () => PenFightRepository(channelSource: getIt()),
  );
  getIt.registerLazySingleton<IRaceRepository>(
    () => RaceRepository(channelSource: getIt()),
  );
  getIt.registerLazySingleton<ISlapRepository>(
    () => SlapRepository(channelSource: getIt()),
  );
  getIt.registerLazySingleton<IGameRepository>(
    () => GameRepository(client: getIt(), notifications: getIt(), cipher: getIt(), channelSource: getIt()),
  );
  getIt.registerLazySingleton<IQuestionRepository>(
    () => QuestionRepository(client: getIt(), notifications: getIt(), cipher: getIt()),
  );
  getIt.registerLazySingleton<IMilestoneRepository>(
    () => MilestoneRepository(
      client: getIt(),
      notifications: getIt(),
      outbox: getIt(),
      sessionCache: getIt(),
      cipher: getIt(),
    ),
  );
  getIt.registerLazySingleton<IMemoryRepository>(
    () => MemoryRepository(client: getIt(), storage: getIt(), notifications: getIt(), outbox: getIt(), prefs: getIt(), cipher: getIt()),
  );
  getIt.registerLazySingleton<ICanvasRepository>(
    () => CanvasRepository(client: getIt(), channelSource: getIt(), outbox: getIt(), cipher: getIt()),
  );
  getIt.registerLazySingleton<ITouchRepository>(
    () => TouchRepository(channelSource: getIt(), notifications: getIt()),
  );
  getIt.registerLazySingleton<ILocationRepository>(
    () => LocationRepository(client: getIt(), prefs: getIt(), notifications: getIt(), cipher: getIt()),
  );
  getIt.registerLazySingleton<LegacyContentSealer>(
    () => LegacyContentSealer(
      client: getIt(),
      cipher: getIt(),
      storage: getIt(),
      prefs: getIt(),
      whoAmI: () async {
        final user = await getIt<IAuthRepository>().getCurrentUser();
        final coupleId = user?.coupleId;
        return user == null || coupleId == null ? null : (userId: user.id, coupleId: coupleId);
      },
    ),
  );
  getIt.registerLazySingleton<INotificationRepository>(
    () => NotificationRepository(client: getIt(), cipher: getIt(), localSource: getIt()),
  );

  // ── BLoCs (factory — new instance per registration request) ───
  getIt.registerFactory<AuthBloc>(
    () => AuthBloc(authRepository: getIt()),
  );
  getIt.registerFactory<SettingsBloc>(
    () => SettingsBloc(prefsSource: getIt(), notifications: getIt()),
  );
  getIt.registerFactory<ThemeBloc>(
    () => ThemeBloc(prefsSource: getIt()),
  );
  getIt.registerFactory<PairingBloc>(
    () => PairingBloc(coupleRepository: getIt()),
  );
  getIt.registerFactory<HomeBloc>(
    () => HomeBloc(
      authRepository:   getIt(),
      coupleRepository: getIt(),
      moodRepository:   getIt(),
      chatRepository:   getIt(),
    ),
  );
  getIt.registerFactory<CanvasBloc>(
    () => CanvasBloc(canvasRepository: getIt(), memoryRepository: getIt()),
  );
  getIt.registerFactory<TouchSyncBloc>(
    () => TouchSyncBloc(touchRepository: getIt()),
  );
  getIt.registerFactory<LocationBloc>(
    () => LocationBloc(locationRepository: getIt()),
  );
  getIt.registerFactory<LongDistanceBloc>(
    () => LongDistanceBloc(coupleRepository: getIt(), locationRepository: getIt()),
  );
  getIt.registerFactory<GamesBloc>(
    () => GamesBloc(gameRepository: getIt()),
  );
  getIt.registerFactory<TicTacToeBloc>(
    () => TicTacToeBloc(gameRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<WouldYouRatherBloc>(
    () => WouldYouRatherBloc(gameRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<QuizBloc>(
    () => QuizBloc(gameRepository: getIt()),
  );
  getIt.registerFactory<ChatBloc>(
    () => ChatBloc(chatRepository: getIt()),
  );
  getIt.registerFactory<ChatMediaBloc>(
    () => ChatMediaBloc(chatRepository: getIt()),
  );
  getIt.registerFactory<BackupBloc>(
    () => BackupBloc(backupRepository: getIt()),
  );
  getIt.registerFactory<PenFightBloc>(
    () => PenFightBloc(gameRepository: getIt(), penRepository: getIt(), authRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<RaceBloc>(
    () => RaceBloc(gameRepository: getIt(), raceRepository: getIt(), authRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<SlapBloc>(
    () => SlapBloc(gameRepository: getIt(), slapRepository: getIt(), authRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<CardsBloc>(
    () => CardsBloc(gameRepository: getIt()),
  );
  getIt.registerFactory<BucketBloc>(
    () => BucketBloc(bucketRepository: getIt()),
  );
  getIt.registerFactory<QuestionBloc>(
    () => QuestionBloc(questionRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<MoodInsightsBloc>(
    () => MoodInsightsBloc(moodRepository: getIt(), coupleRepository: getIt(), authRepository: getIt()),
  );
  getIt.registerFactory<SecurityBloc>(
    () => SecurityBloc(encryptionRepository: getIt()),
  );
  getIt.registerFactory<CycleBloc>(
    () => CycleBloc(cycleRepository: getIt(), coupleRepository: getIt()),
  );
  getIt.registerFactory<MoodBloc>(
    () => MoodBloc(moodRepository: getIt()),
  );
  getIt.registerFactory<MemoryBloc>(
    () => MemoryBloc(memoryRepository: getIt()),
  );
  getIt.registerFactory<NotificationBloc>(
    () => NotificationBloc(notificationRepository: getIt()),
  );
  getIt.registerFactory<ProfileBloc>(
    () => ProfileBloc(
      authRepository: getIt(),
      coupleRepository: getIt(),
    ),
  );
  getIt.registerFactory<TimelineBloc>(
    () => TimelineBloc(coupleRepository: getIt(), milestoneRepository: getIt(), reminders: getIt()),
  );
  getIt.registerFactory<WidgetsBloc>(
    () => WidgetsBloc(
      moodRepository: getIt(),
      coupleRepository: getIt(),
    ),
  );
}

/// The notification list lives on the phone, encrypted with the same local key.
Future<NotificationLocalSource> _openNotificationSource() async {
  try {
    final cipher = HiveAesCipher(await getIt<DeviceKey>().bytes());
    return NotificationLocalSource(box: await openProtectedBox('notifications_enc', cipher));
  } catch (e) {
    debugPrint('Local key unavailable (${e.runtimeType}); notifications kept in volatile storage');
    await Hive.deleteBoxFromDisk('notifications_tmp');
    final cipher = HiveAesCipher(CryptoService().randomBytes(CryptoService.keyLength));
    return NotificationLocalSource(box: await Hive.openBox<dynamic>('notifications_tmp', encryptionCipher: cipher));
  }
}

Future<(Box<dynamic>, Box<dynamic>, ChatLocalSource)> _openLocalBoxes() async {
  try {
    final cipher = HiveAesCipher(await getIt<DeviceKey>().bytes());
    LocalMemoryImages.configure(getIt<DeviceKey>());
    return (
      await openProtectedBox('session_cache_enc', cipher, legacyName: SessionCache.boxName),
      await openProtectedBox('outbox_enc', cipher, legacyName: 'outbox'),
      // The chat history lives on the phone, encrypted with the same local key.
      ChatLocalSource(
        messages: await openProtectedLazyBox('chat_messages_enc', cipher),
        index:    await openProtectedBox('chat_index_enc', cipher),
        media:    await openProtectedLazyBox('chat_media_enc', cipher),
      ),
    );
  } catch (e) {
    // The Keystore / Keychain is not usable: nothing readable is ever kept instead. For this run the
    // boxes are encrypted with a key that exists only in memory, so the app still starts (offline caching
    // and queued changes just do not survive a restart).
    debugPrint('Local key unavailable (${e.runtimeType}); using volatile local storage');
    for (final name in ['session_cache_tmp', 'outbox_tmp', 'chat_messages_tmp', 'chat_index_tmp', 'chat_media_tmp']) {
      await Hive.deleteBoxFromDisk(name);
    }
    final cipher = HiveAesCipher(CryptoService().randomBytes(CryptoService.keyLength));
    return (
      await Hive.openBox<dynamic>('session_cache_tmp', encryptionCipher: cipher),
      await Hive.openBox<dynamic>('outbox_tmp', encryptionCipher: cipher),
      ChatLocalSource(
        messages: await Hive.openLazyBox<dynamic>('chat_messages_tmp', encryptionCipher: cipher),
        index:    await Hive.openBox<dynamic>('chat_index_tmp', encryptionCipher: cipher),
        media:    await Hive.openLazyBox<dynamic>('chat_media_tmp', encryptionCipher: cipher),
      ),
    );
  }
}
