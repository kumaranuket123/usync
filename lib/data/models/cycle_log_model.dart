import '../../domain/entities/cycle.dart';

/// Serialization for [CycleLog]. The server row holds only id, couple, author, time and a sealed blob;
/// everything else (type, day, flow, symptoms, note) lives inside the sealed JSON built here.
class CycleLogModel {
  const CycleLogModel._();

  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The content to seal.
  static Map<String, dynamic> content({
    required CycleLogType type,
    required DateTime date,
    int? flow,
    List<String> symptoms = const [],
    String? note,
  }) => {
    'type':     type.name,
    'date':     ymd(date),
    if (flow != null) 'flow': flow,
    if (symptoms.isNotEmpty) 'symptoms': symptoms,
    if (note != null && note.isNotEmpty) 'note': note,
  };

  /// A log from the opened content of row [id] written by [userId].
  static CycleLog fromContent(String id, String userId, Map<String, dynamic> c) {
    final d = DateTime.parse(c['date'] as String);
    return CycleLog(
      id:       id,
      userId:   userId,
      type:     CycleLogType.fromString(c['type'] as String),
      date:     DateTime(d.year, d.month, d.day),
      flow:     (c['flow'] as num?)?.toInt(),
      symptoms: [for (final s in (c['symptoms'] as List?) ?? const []) s as String],
      note:     c['note'] as String?,
    );
  }
}
