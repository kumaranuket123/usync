import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/crypto/content_cipher.dart';
import '../../core/services/outbox_service.dart';
import '../../domain/entities/cycle.dart';
import '../../domain/entities/notification_item.dart';
import '../../domain/repositories/i_cycle_repository.dart';
import '../../domain/repositories/i_notification_repository.dart';
import '../datasources/local/session_cache.dart';
import '../models/cycle_log_model.dart';

class CycleRepository implements ICycleRepository {
  CycleRepository({
    required this.client,
    required this.notifications,
    required this.outbox,
    required this.sessionCache,
    required this.cipher,
  }) {
    outbox.register(_outboxType, _deliver);
  }

  static const _outboxType = 'cycle_log';
  /// Far more than a couple logs in years; keeps one query small.
  static const _limit = 1000;

  final SupabaseClient          client;
  final INotificationRepository notifications;
  final OutboxService           outbox;
  final SessionCache            sessionCache;
  final ContentCipher           cipher;
  final _uuid = const Uuid();

  @override
  Future<bool> addLog(
    String coupleId,
    String userId,
    CycleLogType type,
    DateTime date, {
    String? trackerId,
    int? flow,
    List<String> symptoms = const [],
    String? note,
  }) =>
      outbox.submit(_outboxType, {
        'id':       _uuid.v4(), // chosen here so a retry can never create a second entry
        'coupleId': coupleId,
        'userId':   userId,
        'trackerId': trackerId,
        'content':  CycleLogModel.content(type: type, date: date, flow: flow, symptoms: symptoms, note: note),
        'loggedAt': DateTime.now().toUtc().toIso8601String(),
      });

  Future<void> _deliver(Map<String, dynamic> p) async {
    final id       = p['id'] as String;
    final coupleId = p['coupleId'] as String;
    final content  = Map<String, dynamic>.from(p['content'] as Map);
    // Sealed before it leaves the phone (throws EncryptionNotReady without the couple key, nothing is sent).
    final sealed = await cipher.sealJson(content, coupleId: coupleId, table: 'cycle_logs', rowId: id);
    try {
      await client.from('cycle_logs').insert({
        'id':        id,
        'couple_id': coupleId,
        'user_id':   p['userId'] as String,
        'logged_at': p['loggedAt'] as String,
        'enc':       sealed,
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') return; // an earlier attempt already got through
      rethrow;
    }
    await _notify(p, content['type'] as String);
  }

  /// The words are sealed and the push itself says nothing private. The tracker's own period start tells
  /// their partner; when the partner logged for them, the tracker is told about a start or an end, so
  /// nothing is ever written in their name without them knowing. Symptoms notify nobody.
  Future<void> _notify(Map<String, dynamic> p, String type) async {
    final author   = p['userId'] as String;
    final tracker  = p['trackerId'] as String?;
    final onBehalf = tracker != null && tracker != author;
    final isStart  = type == CycleLogType.periodStart.name;
    final isEnd    = type == CycleLogType.periodEnd.name;
    if (!(isStart || (onBehalf && isEnd))) return;
    await notifications.notifyPartner(
      coupleId:   p['coupleId'] as String,
      fromUserId: author,
      type:       NotifType.cycle,
      body:       (name) => '$name shared an update 🌸',
      detail:     (name) => onBehalf
          ? '$name logged a period ${isStart ? 'start' : 'end'} for you 💗'
          : '$name\'s period started today. A little extra care goes a long way 💗',
    );
  }

  @override
  Future<void> deleteLog(String logId) async {
    await client.from('cycle_logs').delete().eq('id', logId);
  }

  Future<CycleLog?> _toLog(Map<String, dynamic> row) async {
    try {
      final c = await cipher.openJson(
        row['enc'] as String,
        coupleId: row['couple_id'] as String,
        table:    'cycle_logs',
        rowId:    row['id'] as String,
      );
      return CycleLogModel.fromContent(row['id'] as String, row['user_id'] as String, c);
    } catch (e) {
      debugPrint('Could not read a cycle entry: ${e.runtimeType}');
      return null; // left out rather than shown wrong
    }
  }

  Future<List<CycleLog>> _toLogs(List<Map<String, dynamic>> rows) async => [
        for (final row in rows) ...[if (await _toLog(row) case final log?) log],
      ];

  @override
  Stream<List<CycleLog>> watchLogs(String coupleId) async* {
    final key = SessionCache.cycle(coupleId);
    final cached = sessionCache.getList(key);
    if (cached != null) yield await _toLogs(cached);

    yield* client
        .from('cycle_logs')
        .stream(primaryKey: ['id'])
        .eq('couple_id', coupleId)
        .order('logged_at', ascending: false)
        .limit(_limit)
        .asyncMap((rows) {
          sessionCache.put(key, rows).ignore(); // the saved copy stays sealed
          return _toLogs(rows);
        })
        .handleError((Object _) {}); // dropped Realtime connection: keep the screen alive
  }
}
