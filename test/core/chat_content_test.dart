import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/utils/chat_content.dart';

List<String> linked(String text) => [for (final l in findLinks(text)) text.substring(l.start, l.end)];

void main() {
  group('findLinks', () {
    test('finds http, https and www links', () {
      expect(linked('see https://a.com/x and http://b.org then www.c.net/y'), ['https://a.com/x', 'http://b.org', 'www.c.net/y']);
    });

    test('www links open over https', () {
      expect(findLinks('www.example.com').single.uri.toString(), 'https://www.example.com');
    });

    test('leaves out the punctuation that ends a sentence', () {
      expect(linked('Look: https://a.com/x.'), ['https://a.com/x']);
      expect(linked('really? (https://a.com/x), yes!'), ['https://a.com/x']);
      expect(linked('https://en.wikipedia.org/wiki/Foo_(bar)'), ['https://en.wikipedia.org/wiki/Foo_(bar)']);
    });

    test('keeps the query string', () {
      expect(linked('https://a.com/s?q=1&r=2#top'), ['https://a.com/s?q=1&r=2#top']);
    });

    test('ignores things that are not web addresses', () {
      expect(findLinks('no links here, just 3.5 and a.b'), isEmpty);
      expect(findLinks('http://localhost'), isEmpty);
      expect(findLinks('javascript:alert(1)'), isEmpty);
      expect(findLinks('tel:12345 mailto:a@b.com ftp://x.com'), isEmpty);
    });

    test('reports where each link is', () {
      final l = findLinks('hi https://a.com bye').single;
      expect((l.start, l.end), (3, 16));
    });
  });

  group('isGif', () {
    Uint8List bytes(String head) => Uint8List.fromList([...head.codeUnits, 0, 0, 0]);

    test('recognises GIF87a and GIF89a by their first bytes', () {
      expect(isGif(bytes('GIF89a')), isTrue);
      expect(isGif(bytes('GIF87a')), isTrue);
    });

    test('rejects other files, whatever their name', () {
      expect(isGif(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0])), isFalse);
      expect(isGif(bytes('GIF90a')), isFalse);
      expect(isGif(Uint8List(0)), isFalse);
    });
  });
}
