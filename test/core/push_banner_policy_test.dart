import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/constants/route_names.dart';
import 'package:usync/core/services/push_banner_policy.dart';

void main() {
  test('a chat push while the chat is open shows no banner', () {
    expect(pushShowsBanner(type: 'chat', currentPath: RouteNames.chat), isFalse);
  });

  test('a chat push anywhere else still shows one', () {
    expect(pushShowsBanner(type: 'chat', currentPath: RouteNames.home), isTrue);
    expect(pushShowsBanner(type: 'chat', currentPath: RouteNames.mood), isTrue);
  });

  test('other pushes show a banner even while the chat is open', () {
    expect(pushShowsBanner(type: 'moodChange', currentPath: RouteNames.chat), isTrue);
    expect(pushShowsBanner(type: null, currentPath: RouteNames.chat), isTrue);
  });
}
