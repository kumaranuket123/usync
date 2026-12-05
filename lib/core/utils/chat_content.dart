import 'dart:typed_data';

/// A web link found in a message: the characters [start]..[end] of the text, opened as [uri].
class LinkMatch {
  const LinkMatch(this.start, this.end, this.uri);
  final int start, end;
  final Uri uri;
}

final _linkPattern = RegExp(r'(?:https?://|www\.)[^\s<>]+', caseSensitive: false);

/// The web links in [text] (http, https and "www." ones), in order. Punctuation that ends a sentence is not
/// part of the link ("see https://a.com/x." links to /x), and anything that is not a normal web address is
/// left as plain text. Only http and https are ever returned, so a message can never open another app.
List<LinkMatch> findLinks(String text) {
  final found = <LinkMatch>[];
  for (final m in _linkPattern.allMatches(text)) {
    var raw = m.group(0)!;
    // A closing bracket belongs to the link only when it has an opening one inside it.
    while (raw.isNotEmpty) {
      final last = raw[raw.length - 1];
      final trailing = '.,;:!?\'"'.contains(last);
      final unmatched = (last == ')' && !raw.contains('(')) ||
          (last == ']' && !raw.contains('[')) ||
          (last == '}' && !raw.contains('{'));
      if (!trailing && !unmatched) break;
      raw = raw.substring(0, raw.length - 1);
    }
    final withScheme = raw.toLowerCase().startsWith('www.') ? 'https://$raw' : raw;
    final uri = Uri.tryParse(withScheme);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) continue;
    if (!uri.host.contains('.') || uri.host.startsWith('.') || uri.host.endsWith('.')) continue;
    found.add(LinkMatch(m.start, m.start + raw.length, uri));
  }
  return found;
}

/// Is [bytes] a GIF (animated or not)? Checked by the file's own first bytes, not by its name.
bool isGif(Uint8List bytes) =>
    bytes.length > 6 &&
    bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && // "GIF"
    bytes[3] == 0x38 && (bytes[4] == 0x37 || bytes[4] == 0x39) && bytes[5] == 0x61; // "87a" or "89a"

/// The biggest GIF the chat takes. A GIF is sent as it is (shrinking would stop it moving), and photos kept
/// in memory for a moment would otherwise get very large.
const maxGifBytes = 5 * 1024 * 1024;
