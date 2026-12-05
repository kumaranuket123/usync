import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usync/core/services/background_supabase.dart';

const _key = 'sb-abcd-auth-token';
final _refreshUrl = Uri.parse('https://abcd.supabase.co/auth/v1/token?grant_type=refresh_token');

String _session(String refreshToken) => jsonEncode({'access_token': 'a', 'refresh_token': refreshToken});

void main() {
  test('the saved session key matches the one the Supabase client uses', () {
    expect(sessionKeyFor('https://abcd.supabase.co'), 'sb-abcd-auth-token');
  });

  test('reads the refresh token out of a saved session', () {
    expect(savedRefreshToken(_session('r2')), 'r2');
    expect(savedRefreshToken(null), isNull);
    expect(savedRefreshToken('not json'), isNull);
    expect(savedRefreshToken(jsonEncode({'access_token': 'a'})), isNull);
  });

  group('SessionRefreshGuard', () {
    late String? sentToken;
    late int calls;

    SessionRefreshGuard guard() => SessionRefreshGuard(
          sessionKey: _key,
          inner: MockClient((req) async {
            calls++;
            sentToken = (jsonDecode(req.body) as Map)['refresh_token'] as String?;
            return http.Response('{}', 200);
          }),
        );

    Future<void> refresh(SessionRefreshGuard g, String token) =>
        g.post(_refreshUrl, headers: {'content-type': 'application/json'}, body: jsonEncode({'refresh_token': token}));

    setUp(() {
      sentToken = null;
      calls = 0;
    });

    test('swaps an old refresh token for the newest saved one', () async {
      SharedPreferences.setMockInitialValues({_key: _session('newest')});
      await refresh(guard(), 'stale');
      expect(sentToken, 'newest');
      expect(calls, 1);
    });

    test('leaves the token alone when it already is the newest', () async {
      SharedPreferences.setMockInitialValues({_key: _session('same')});
      await refresh(guard(), 'same');
      expect(sentToken, 'same');
    });

    test('leaves the token alone when nothing is saved', () async {
      SharedPreferences.setMockInitialValues({});
      await refresh(guard(), 'mine');
      expect(sentToken, 'mine');
    });

    test('does not touch other requests', () async {
      SharedPreferences.setMockInitialValues({_key: _session('newest')});
      String? body;
      final g = SessionRefreshGuard(
        sessionKey: _key,
        inner: MockClient((req) async {
          body = req.body;
          return http.Response('{}', 200);
        }),
      );
      await g.post(Uri.parse('https://abcd.supabase.co/auth/v1/token?grant_type=password'), body: '{"refresh_token":"x"}');
      expect(body, '{"refresh_token":"x"}');
    });
  });
}
