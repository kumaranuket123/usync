import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../domain/games/delivery_race.dart';
import '../bloc/race_bloc.dart';

/// Draws the delivery race: the town, traffic, both scooters, the mini map and the joystick.
/// The colours are the game's own artwork, not app theme colours.
class TownPainter extends CustomPainter {
  TownPainter(this.s, {this.stickOrigin, this.finger});

  final RaceState s;
  final Offset? stickOrigin, finger;

  /// Tiles visible across the screen.
  static const _view = 6.4;

  static const _asphalt = Color(0xFF3A3F4B);
  static const _pavement = Color(0xFFB9B4A8);
  static const _grass = Color(0xFF4E9A55);
  static const _roofs = [
    Color(0xFFC8553D), Color(0xFF4F7CAC), Color(0xFFD9A441), Color(0xFF7D6B91), Color(0xFF5E8C7F), Color(0xFFA9677B),
  ];
  static const _cars = [Color(0xFFE8E8E8), Color(0xFFF2C14E), Color(0xFF4DA1D9), Color(0xFF6BBF59), Color(0xFFD1495B)];
  static const me = Color(0xFFFF4F81), other = Color(0xFF29D3E8);

  @override
  void paint(Canvas canvas, Size size) {
    final round = s.round!, mine = s.me!, partner = s.partner!;
    final tile = size.width / _view;
    // The camera follows your scooter and stops at the edge of town.
    double follow(double at, double shown, double whole) =>
        whole <= shown ? (whole - shown) / 2 : (at - shown / 2).clamp(0.0, whole - shown);
    final camera = Offset(follow(mine.x, _view, Town.width), follow(mine.y, size.height / tile, Town.height));

    final goal = s.parcel.carrier == null
        ? round.kitchen
        : s.carrying ? round.house : Point(partner.x, partner.y);

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2F6B3A));
    // From here on everything is drawn in tiles.
    canvas.scale(tile);
    canvas.translate(-camera.dx, -camera.dy);

    canvas.drawPicture(_ground);
    _place(canvas, round.kitchen, kitchen: true, target: s.parcel.carrier == null);
    _place(canvas, round.house, kitchen: false, target: s.carrying);
    if (s.parcel.carrier == null) {
      final bob = sin(s.step / 10) * 0.05;
      _parcel(canvas, Offset(round.kitchen.x, round.kitchen.y + 0.1 + bob), 0.42);
    }

    final now = round.cars(s.step), next = round.cars(s.step + 1);
    for (var i = 0; i < now.length; i++) {
      _car(canvas, now[i], atan2(next[i].y - now[i].y, next[i].x - now[i].x), _cars[i % _cars.length]);
    }

    if (s.live) _scooter(canvas, partner, other, loaded: s.parcel.carrier != null && !s.carrying);
    _scooter(canvas, mine, me, loaded: s.carrying);

    // A burst where the parcel has just changed hands.
    if (s.shield > 90) {
      final holder = s.carrying ? mine : partner;
      _burst(canvas, Offset(holder.x, holder.y), (RaceBloc.shieldSteps - s.shield) / 30);
    }
    if (mine.stun > 0) _dizzy(canvas, Offset(mine.x, mine.y), mine.stun);

    if (mine.distanceTo(goal.x, goal.y) > 2) {
      _arrow(canvas, Offset(mine.x, mine.y), atan2(goal.y - mine.y, goal.x - mine.x));
    }
    canvas.restore();

    if (s.live) {
      final at = (Offset(partner.x, partner.y - 0.62) - camera) * tile;
      _label(canvas, s.partnerName, at);
    }
    _miniMap(canvas, size, round, goal);
    _joystick(canvas);
  }

  static Paint _fill(Color color) => Paint()..color = color;

  /// The roads and buildings never change, so they are recorded once (in tiles) and replayed.
  static final ui.Picture _ground = () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _roads(canvas);
    for (final (i, (x, y, side)) in Town.blocks.indexed) {
      _block(canvas, Rect.fromLTWH(x, y, side, side), i);
    }
    return recorder.endRecording();
  }();

  /// The partner's name, laid out once rather than every frame.
  static TextPainter? _name;

  static void _roads(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, Town.width, Town.height), _fill(_asphalt));
    final dash = _fill(const Color(0xFFF4D35E));
    final zebra = _fill(const Color(0x99FFFFFF));
    // Centre lines between junctions.
    for (var c = 0; c < Town.columns; c++) {
      for (var r = 0; r < Town.rowsCount - 1; r++) {
        for (var y = Town.roadY(r) + 1.2; y < Town.roadY(r + 1) - 1.1; y += 0.5) {
          canvas.drawRect(Rect.fromLTWH(Town.roadX(c) - 0.025, y, 0.05, 0.26), dash);
        }
      }
    }
    for (var r = 0; r < Town.rowsCount; r++) {
      for (var c = 0; c < Town.columns - 1; c++) {
        for (var x = Town.roadX(c) + 1.2; x < Town.roadX(c + 1) - 1.1; x += 0.5) {
          canvas.drawRect(Rect.fromLTWH(x, Town.roadY(r) - 0.025, 0.26, 0.05), dash);
        }
      }
    }
    // Zebra crossings below each junction.
    for (var c = 0; c < Town.columns; c++) {
      for (var r = 0; r < Town.rowsCount - 1; r++) {
        for (var i = 0; i < 5; i++) {
          canvas.drawRect(Rect.fromLTWH(Town.roadX(c) - 0.55 + i * 0.25, Town.roadY(r) + 0.75, 0.12, 0.3), zebra);
        }
      }
    }
  }

  static void _block(Canvas canvas, Rect rect, int index) {
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(0.18)), _fill(_pavement));
    final lot = rect.deflate(0.16);
    if (index % 5 == 3) {
      _park(canvas, lot);
      return;
    }
    // One big building, or two or four smaller ones.
    final parts = switch (index % 3) {
      0 => [lot],
      1 => [
          Rect.fromLTRB(lot.left, lot.top, lot.right, lot.center.dy - 0.06),
          Rect.fromLTRB(lot.left, lot.center.dy + 0.06, lot.right, lot.bottom),
        ],
      _ => [
          for (final dx in [0.0, lot.width / 2 + 0.05])
            for (final dy in [0.0, lot.height / 2 + 0.05])
              Rect.fromLTWH(lot.left + dx, lot.top + dy, lot.width / 2 - 0.05, lot.height / 2 - 0.05),
        ],
    };
    for (final (j, part) in parts.indexed) {
      _building(canvas, part, _roofs[(index * 2 + j) % _roofs.length]);
    }
  }

  static void _building(Canvas canvas, Rect base, Color roof) {
    const height = 0.2;
    canvas.drawRect(base.shift(const Offset(0.12, 0.12)), _fill(const Color(0x55000000)));
    // The front wall with lit windows, and the roof lifted above it.
    canvas.drawRect(base, _fill(Color.lerp(roof, Colors.black, 0.45)!));
    for (var x = base.left + 0.1; x < base.right - 0.14; x += 0.24) {
      canvas.drawRect(Rect.fromLTWH(x, base.bottom - height + 0.04, 0.12, height - 0.08), _fill(const Color(0xFFFFE9A8)));
    }
    final top = Rect.fromLTRB(base.left, base.top, base.right, base.bottom - height);
    canvas.drawRect(top, _fill(roof));
    canvas.drawRect(top.deflate(0.08), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.035
      ..color = Color.lerp(roof, Colors.white, 0.35)!);
    // Something on the roof.
    final unit = Rect.fromLTWH(top.left + top.width * 0.55, top.top + top.height * 0.2, 0.24, 0.18);
    canvas.drawRect(unit.shift(const Offset(0.04, 0.04)), _fill(const Color(0x55000000)));
    canvas.drawRect(unit, _fill(const Color(0xFFCFD3DA)));
  }

  static void _park(Canvas canvas, Rect lot) {
    canvas.drawRRect(RRect.fromRectAndRadius(lot, const Radius.circular(0.12)), _fill(_grass));
    canvas.drawOval(
      Rect.fromCenter(center: lot.center, width: lot.width * 0.45, height: lot.height * 0.3),
      _fill(const Color(0xFF5FB3D9)),
    );
    for (final (fx, fy) in [(0.18, 0.2), (0.8, 0.18), (0.2, 0.8), (0.75, 0.75), (0.5, 0.13)]) {
      final c = Offset(lot.left + lot.width * fx, lot.top + lot.height * fy);
      canvas.drawCircle(c + const Offset(0.08, 0.08), 0.18, _fill(const Color(0x55000000)));
      canvas.drawCircle(c, 0.18, _fill(const Color(0xFF2E7D32)));
      canvas.drawCircle(c - const Offset(0.05, 0.05), 0.1, _fill(const Color(0xFF66BB6A)));
    }
  }

  /// The kitchen or the house: a ring on the street (pulsing when it is where you are going) and a sign.
  void _place(Canvas canvas, Point<double> at, {required bool kitchen, required bool target}) {
    final c = Offset(at.x, at.y);
    final color = kitchen ? const Color(0xFFFF9F1C) : const Color(0xFF7AE582);
    final pulse = target ? (s.step % 45) / 45 : 0.0;
    canvas.drawCircle(c, 0.65, _fill(color.withValues(alpha: target ? 0.3 : 0.15)));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.05
      ..color = color;
    canvas.drawCircle(c, 0.65, ring);
    if (target) canvas.drawCircle(c, 0.65 + pulse * 0.45, ring..color = color.withValues(alpha: 1 - pulse));

    final sign = c - const Offset(0, 0.95);
    canvas.drawPath(
      Path()
        ..moveTo(sign.dx - 0.16, sign.dy + 0.25)
        ..lineTo(sign.dx + 0.16, sign.dy + 0.25)
        ..lineTo(sign.dx, sign.dy + 0.55)
        ..close(),
      _fill(color),
    );
    canvas.drawCircle(sign, 0.36, _fill(color));
    canvas.drawCircle(sign, 0.28, _fill(Colors.white));
    if (kitchen) {
      // A cooking pot with steam.
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(sign.dx - 0.16, sign.dy - 0.02, 0.32, 0.18), const Radius.circular(0.05)),
        _fill(const Color(0xFF37474F)),
      );
      canvas.drawRect(Rect.fromLTWH(sign.dx - 0.19, sign.dy - 0.06, 0.38, 0.04), _fill(const Color(0xFF37474F)));
      for (var i = -1; i <= 1; i++) {
        final rise = ((s.step + i * 7) % 30) / 30;
        canvas.drawCircle(Offset(sign.dx + i * 0.09, sign.dy - 0.09 - rise * 0.12), 0.025, _fill(const Color(0xFF90A4AE)));
      }
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(sign.dx - 0.21, sign.dy - 0.01)
          ..lineTo(sign.dx, sign.dy - 0.2)
          ..lineTo(sign.dx + 0.21, sign.dy - 0.01)
          ..close(),
        _fill(const Color(0xFFC8553D)),
      );
      canvas.drawRect(Rect.fromLTWH(sign.dx - 0.14, sign.dy - 0.02, 0.28, 0.2), _fill(const Color(0xFF8D6E63)));
      canvas.drawRect(Rect.fromLTWH(sign.dx - 0.04, sign.dy + 0.06, 0.08, 0.12), _fill(const Color(0xFFFFE9A8)));
    }
  }

  void _parcel(Canvas canvas, Offset c, double size) {
    final box = Rect.fromCenter(center: c, width: size, height: size);
    canvas.drawRect(box.shift(const Offset(0.06, 0.06)), _fill(const Color(0x66000000)));
    canvas.drawRect(box, _fill(const Color(0xFFD99A4E)));
    canvas.drawRect(Rect.fromCenter(center: c, width: size * 0.18, height: size), _fill(const Color(0xFFF7E1B5)));
    canvas.drawRect(Rect.fromCenter(center: c, width: size, height: size * 0.18), _fill(const Color(0xFFF7E1B5)));
  }

  RRect _box(double x, double y, double w, double h, double radius) =>
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: w, height: h), Radius.circular(radius));

  /// Seen from above, facing +x.
  void _car(Canvas canvas, Point<double> at, double angle, Color color) {
    canvas.save();
    canvas.translate(at.x, at.y);
    canvas.drawRRect(_box(0.07, 0.09, cos(angle).abs() * 0.4 + 0.42, sin(angle).abs() * 0.4 + 0.42, 0.14),
        _fill(const Color(0x44000000)));
    canvas.rotate(angle);
    for (final x in [-0.24, 0.24]) {
      for (final y in [-0.21, 0.21]) {
        canvas.drawRRect(_box(x, y, 0.18, 0.09, 0.03), _fill(const Color(0xFF16181D)));
      }
    }
    canvas.drawRRect(_box(0, 0, 0.84, 0.44, 0.14), _fill(color));
    canvas.drawRRect(_box(0.13, 0, 0.14, 0.34, 0.05), _fill(const Color(0xFF263859)));
    canvas.drawRRect(_box(-0.22, 0, 0.1, 0.32, 0.04), _fill(const Color(0xFF263859)));
    canvas.drawRRect(_box(-0.05, 0, 0.22, 0.34, 0.06), _fill(Color.lerp(color, Colors.white, 0.25)!));
    for (final y in [-0.14, 0.14]) {
      canvas.drawCircle(Offset(0.4, y), 0.04, _fill(const Color(0xFFFFF3B0)));
      canvas.drawRect(Rect.fromCenter(center: Offset(-0.4, y), width: 0.04, height: 0.09), _fill(const Color(0xFFE53935)));
    }
    canvas.restore();
  }

  /// A scooter with its rider, seen from above, facing +x.
  void _scooter(Canvas canvas, Rider r, Color color, {required bool loaded}) {
    final dim = r.stun > 0 && (r.stun ~/ 6).isOdd ? 0.4 : 1.0;
    Paint paint(Color c) => _fill(c.withValues(alpha: c.a * dim));
    canvas.save();
    canvas.translate(r.x, r.y);
    canvas.drawCircle(Offset.zero, 0.42, _fill(color.withValues(alpha: 0.28)));
    canvas.drawOval(Rect.fromCenter(center: const Offset(0.06, 0.09), width: 0.62, height: 0.42), paint(const Color(0x55000000)));
    canvas.rotate(r.heading);
    // Headlight beam and exhaust puffs.
    canvas.drawPath(
      Path()
        ..moveTo(0.35, -0.05)
        ..lineTo(1.05, -0.3)
        ..lineTo(1.05, 0.3)
        ..lineTo(0.35, 0.05)
        ..close(),
      paint(const Color(0x22FFF3B0)),
    );
    for (var i = 0; i < 3; i++) {
      final t = ((s.step + i * 8) % 24) / 24;
      canvas.drawCircle(Offset(-0.42 - t * 0.3, 0.1), 0.03 + t * 0.06, paint(Color.fromRGBO(220, 220, 220, 0.5 * (1 - t))));
    }
    canvas.drawRRect(_box(0.3, 0, 0.18, 0.09, 0.04), paint(const Color(0xFF16181D)));
    canvas.drawRRect(_box(-0.28, 0, 0.18, 0.11, 0.04), paint(const Color(0xFF16181D)));
    canvas.drawRRect(_box(-0.02, 0, 0.52, 0.22, 0.11), paint(color));
    canvas.drawRRect(_box(0.22, 0, 0.12, 0.2, 0.05), paint(Color.lerp(color, Colors.white, 0.3)!));
    // Handlebars and mirrors.
    canvas.drawRRect(_box(0.16, 0, 0.05, 0.42, 0.02), paint(const Color(0xFF16181D)));
    for (final y in [-0.23, 0.23]) {
      canvas.drawCircle(Offset(0.16, y), 0.04, paint(const Color(0xFFCFD3DA)));
    }
    // The rider: arms, shoulders, helmet and visor.
    final arm = paint(const Color(0xFF2B2D42))
      ..strokeWidth = 0.07
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-0.02, -0.11), const Offset(0.15, -0.18), arm);
    canvas.drawLine(const Offset(-0.02, 0.11), const Offset(0.15, 0.18), arm);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-0.04, 0), width: 0.18, height: 0.32), paint(const Color(0xFF2B2D42)));
    canvas.drawCircle(const Offset(0.01, 0), 0.125, paint(Color.lerp(color, Colors.white, 0.12)!));
    canvas.drawRRect(_box(0.09, 0, 0.05, 0.16, 0.025), paint(const Color(0xFF16181D)));
    // The delivery bag, with the parcel on top while carrying.
    canvas.drawRRect(_box(-0.27, 0, 0.26, 0.32, 0.05), paint(Color.lerp(color, Colors.black, 0.3)!));
    canvas.drawRRect(_box(-0.27, 0, 0.18, 0.04, 0.02), paint(Colors.white));
    if (loaded) _parcel(canvas, const Offset(-0.27, 0), 0.24);
    canvas.restore();
  }

  void _burst(Canvas canvas, Offset c, double t) {
    for (var i = 0; i < 10; i++) {
      final a = i * pi / 5;
      canvas.drawCircle(
        c + Offset(cos(a), sin(a)) * (0.35 + t * 0.6),
        0.07 * (1 - t).clamp(0.0, 1.0),
        _fill(i.isEven ? const Color(0xFFFFD166) : Colors.white),
      );
    }
  }

  /// Stars circling a stopped rider's head.
  void _dizzy(Canvas canvas, Offset c, int stun) {
    for (var i = 0; i < 3; i++) {
      final a = stun / 7 + i * 2 * pi / 3;
      final p = c + Offset(cos(a) * 0.3, sin(a) * 0.14 - 0.34);
      final star = Path();
      for (var k = 0; k < 10; k++) {
        final r = k.isEven ? 0.09 : 0.04;
        final b = k * pi / 5 - pi / 2;
        final point = p + Offset(cos(b), sin(b)) * r;
        k == 0 ? star.moveTo(point.dx, point.dy) : star.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(star..close(), _fill(const Color(0xFFFFD166)));
    }
  }

  void _arrow(Canvas canvas, Offset c, double angle) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(1.05, 0)
      ..lineTo(0.7, -0.2)
      ..lineTo(0.78, 0)
      ..lineTo(0.7, 0.2)
      ..close();
    canvas.drawPath(path, _fill(Colors.white));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.035
      ..color = const Color(0xFF16181D));
    canvas.restore();
  }

  void _label(Canvas canvas, String text, Offset at) {
    var painter = _name;
    if (painter == null || painter.text?.toPlainText() != text) {
      painter?.dispose();
      painter = _name = TextPainter(
        text: TextSpan(text: text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 120);
    }
    final box = Rect.fromCenter(center: at, width: painter.width + 12, height: painter.height + 4);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), _fill(const Color(0xCC16181D)));
    painter.paint(canvas, box.topLeft + const Offset(6, 2));
  }

  void _miniMap(Canvas canvas, Size size, DeliveryRound round, Point<double> goal) {
    const scale = 5.6;
    final origin = Offset(size.width - Town.width * scale - 10, 10);
    final frame = RRect.fromRectAndRadius((origin & const Size(Town.width * scale, Town.height * scale)).inflate(4),
        const Radius.circular(8));
    canvas.drawRRect(frame, _fill(const Color(0xFF16181D)));
    canvas.drawRRect(frame, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white54);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    for (final (x, y, side) in Town.blocks) {
      canvas.drawRect(Rect.fromLTWH(x, y, side, side), _fill(const Color(0xFF454B5A)));
    }
    void dot(double x, double y, Color color, double radius) => canvas.drawCircle(Offset(x, y), radius, _fill(color));
    dot(round.kitchen.x, round.kitchen.y, const Color(0xFFFF9F1C), 0.55);
    dot(round.house.x, round.house.y, const Color(0xFF7AE582), 0.55);
    if (s.step % 30 < 20) dot(goal.x, goal.y, Colors.white, 0.75);
    if (s.live) dot(s.partner!.x, s.partner!.y, other, 0.55);
    dot(s.me!.x, s.me!.y, me, 0.55);
    canvas.restore();
  }

  void _joystick(Canvas canvas) {
    final origin = stickOrigin, to = finger;
    if (origin == null || to == null) return;
    var pull = to - origin;
    if (pull.distance > 40) pull = pull / pull.distance * 40;
    canvas.drawCircle(origin, 44, _fill(const Color(0x33FFFFFF)));
    canvas.drawCircle(origin, 44, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white54);
    canvas.drawCircle(origin + pull, 20, _fill(const Color(0xDDFFFFFF)));
  }

  @override
  bool shouldRepaint(TownPainter old) => old.s != s || old.finger != finger || old.stickOrigin != stickOrigin;
}
