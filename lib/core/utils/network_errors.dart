import 'dart:async';
import 'dart:io';

/// True when [error] means the request never got a proper answer from the
/// server (no connection, timeout, a gateway error), so retrying later can
/// succeed. Anything else (a rejected row, a permissions error) will fail
/// the same way again and must not be retried forever.
bool isNetworkError(Object error) {
  if (error is SocketException || error is TimeoutException || error is HandshakeException) {
    return true;
  }
  // The http package's ClientException and Supabase's retryable auth error are
  // matched by name so this file needs no extra dependency.
  final type = error.runtimeType.toString();
  if (type == 'ClientException' || type == 'AuthRetryableFetchException' || type == 'WebSocketException') {
    return true;
  }
  final text = error.toString();
  if (text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('Network is unreachable') ||
      text.contains('Connection closed') ||
      text.contains('Connection refused') ||
      text.contains('Connection reset') ||
      text.contains('Software caused connection abort')) {
    return true;
  }
  // The server or a gateway being down or overloaded, or a token that is being refreshed, is worth
  // retrying. Postgrest reports its own codes (PGRST002 schema cache, PGRST003 pool timeout, PGRST301/303
  // expired JWT) or the HTTP status as `code`; storage errors carry it as `statusCode`.
  for (final value in [_field(() => (error as dynamic).statusCode), _field(() => (error as dynamic).code)]) {
    if (value == null) continue;
    if (const {'PGRST002', 'PGRST003', 'PGRST301', 'PGRST303'}.contains(value)) return true;
    final status = int.tryParse(value);
    if (status != null && ((status >= 500 && status < 600) || status == 408)) return true;
  }
  return false;
}

String? _field(Object? Function() read) {
  try {
    final value = read();
    return value == null ? null : '$value';
  } catch (_) {
    return null; // this error type has no such field
  }
}
