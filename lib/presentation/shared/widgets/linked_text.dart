import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_snack_bar.dart';
import '../../../core/utils/chat_content.dart';

/// Message text whose web links are underlined and open in the browser when tapped. Nothing is fetched or
/// sent anywhere: the link is simply handed to the phone's browser.
class LinkedText extends StatefulWidget {
  const LinkedText(this.text, {super.key, required this.style});
  final String    text;
  final TextStyle style;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _open(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened) messenger.showSnackBar(appSnackBar(content: const Text('Could not open this link')));
  }

  @override
  Widget build(BuildContext context) {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final links = findLinks(widget.text);
    if (links.isEmpty) return Text(widget.text, style: widget.style);

    final linkStyle = widget.style.copyWith(color: AppColors.cyan, decoration: TextDecoration.underline, decorationColor: AppColors.cyan);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final link in links) {
      if (link.start > at) spans.add(TextSpan(text: widget.text.substring(at, link.start)));
      final tap = TapGestureRecognizer()..onTap = () => _open(link.uri);
      _taps.add(tap);
      spans.add(TextSpan(text: widget.text.substring(link.start, link.end), style: linkStyle, recognizer: tap));
      at = link.end;
    }
    if (at < widget.text.length) spans.add(TextSpan(text: widget.text.substring(at)));
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}
