import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/supabase_config.dart';

/// Name of the saved-session key the Supabase client uses for [url].
String sessionKeyFor(String url) => 'sb-${Uri.parse(url).host.split(".").first}-auth-token';

/// Is [request] Supabase's "swap a refresh token for a new session" call?
bool isRefreshRequest(http.BaseRequest request) =>
    request is http.Request &&
    request.method == 'POST' &&
    request.url.path.endsWith('/auth/v1/token') &&
    request.url.queryParameters['grant_type'] == 'refresh_token';

/// Lets the app and the push background isolates all refresh the one saved session.
///
/// Supabase rotates the refresh token on every refresh and treats a second use of an
/// old one as theft, ending the session for good. The app and each background isolate
/// keep their own copy of the session in memory, so after one refreshes, the others
/// hold an old token and would sign the user out the next time they refresh.
///
/// This client fixes that at the one place it matters: before a refresh goes out it
/// re-reads the saved session and sends the newest refresh token instead of the copy
/// in memory. Whoever refreshes first saves the result, everyone else follows it.
class SessionRefreshGuard extends http.BaseClient {
  SessionRefreshGuard({required this.sessionKey, http.Client? inner}) : _inner = inner ?? http.Client();

  final String sessionKey;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (isRefreshRequest(request)) {
      try {
        request = await _withNewestToken(request as http.Request);
      } catch (_) {
        // Could not read the saved session: refresh with what we have, as before.
      }
    }
    return _inner.send(request);
  }

  Future<http.Request> _withNewestToken(http.Request request) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // another isolate may have saved a newer session since this one loaded
    final saved = prefs.getString(sessionKey);
    final newest = savedRefreshToken(saved);
    final body = jsonDecode(request.body);
    if (newest == null || body is! Map || body['refresh_token'] == newest) return request;
    return http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..encoding = request.encoding
      ..body = jsonEncode({...body, 'refresh_token': newest});
  }
}

/// The refresh token inside a saved session string, or null if there is none.
String? savedRefreshToken(String? savedSession) {
  if (savedSession == null) return null;
  try {
    final json = jsonDecode(savedSession);
    final token = json is Map ? json['refresh_token'] : null;
    return token is String && token.isNotEmpty ? token : null;
  } catch (_) {
    return null;
  }
}

/// Makes sure this isolate has a Supabase client. It refreshes the session like the app
/// does, through [SessionRefreshGuard], so a push that arrives while the app is closed
/// keeps working after the access token (1 hour) has expired.
Future<SupabaseClient> backgroundSupabase() async {
  try {
    return Supabase.instance.client;
  } catch (_) {
    // `instance` alone never throws; its late `client` does when this isolate has not initialized it.
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
      httpClient: SessionRefreshGuard(sessionKey: sessionKeyFor(SupabaseConfig.url)),
    );
    return Supabase.instance.client;
  }
}
