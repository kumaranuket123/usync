/// Delivery race: the rules, in pure Dart.
///
/// Two riders, one parcel. Pick it up at the kitchen and take it to the house; the other rider can
/// steal it by riding into you. The first delivery wins. The phone that started the round (the
/// host) is the only one that changes the parcel; the other one asks it to.
library;

import 'dart:math';

const raceStepSeconds = 1 / 60;

/// The town: a grid of roads with a block of buildings inside every square. Units are "tiles".
abstract final class Town {
  static const roadHalf = 0.7;
  static const spacing = 3.6;
  static const columns = 4, rowsCount = 6;
  static const width = roadHalf * 2 + spacing * (columns - 1);
  static const height = roadHalf * 2 + spacing * (rowsCount - 1);

  static double roadX(int column) => roadHalf + spacing * column;
  static double roadY(int row) => roadHalf + spacing * row;

  /// The buildings, as (left, top, side) squares.
  static final List<(double, double, double)> blocks = [
    for (var c = 0; c < columns - 1; c++)
      for (var r = 0; r < rowsCount - 1; r++) (roadX(c) + roadHalf, roadY(r) + roadHalf, spacing - 2 * roadHalf),
  ];

  /// A door on the street in front of block ([column], [row]).
  static Point<double> door(int column, int row) => Point(roadX(column) + spacing / 2, roadY(row));

  static final kitchens = [door(0, 1), door(2, 2), door(1, 4)];
  static final houses = [door(0, 0), door(2, 0), door(1, 2), door(0, 3), door(2, 4), door(0, 5), door(2, 5)];

  /// Whether a rider of [radius] centred here is on the road (and inside the town).
  static bool isFree(double x, double y, double radius) {
    if (x < radius || y < radius || x > width - radius || y > height - radius) return false;
    for (final (left, top, side) in blocks) {
      if (x > left - radius && x < left + side + radius && y > top - radius && y < top + side + radius) return false;
    }
    return true;
  }
}

/// Where the parcel starts, where it goes and where the riders set off, all from one [seed].
class DeliveryRound {
  DeliveryRound._(this.seed, this.kitchen, this.house, this.start);

  factory DeliveryRound(int seed) {
    // Our own generator: both phones must get the same round whatever their Dart version.
    var x = seed % 2147483646 + 1;
    int next(int n) {
      x = (x * 48271) % 2147483647;
      return x % n;
    }

    final kitchen = Town.kitchens[next(Town.kitchens.length)];
    final houses = Town.houses.where((h) => h.distanceTo(kitchen) >= 7).toList();
    final starts = [
      for (var c = 0; c < Town.columns; c++)
        for (var r = 0; r < Town.rowsCount; r++)
          if (Point(Town.roadX(c), Town.roadY(r)).distanceTo(kitchen) >= 6) Point(Town.roadX(c), Town.roadY(r)),
    ];
    return DeliveryRound._(seed, kitchen, houses[next(houses.length)], starts[next(starts.length)]);
  }

  final int seed;
  final Point<double> kitchen, house, start;

  /// The traffic after [step] steps: cars driving up and down fixed roads.
  List<Point<double>> cars(int step) {
    final seconds = step * raceStepSeconds;
    return [
      for (var i = 0; i < 5; i++) () {
        final vertical = i.isEven;
        final road = (i + seed % 3) % (vertical ? Town.columns : Town.rowsCount);
        final length = vertical ? Town.height : Town.width;
        final travelled = (seconds * (1.6 + 0.25 * i) + (seed % 17) + i * 5.3) % (length * 2);
        final along = travelled <= length ? travelled : length * 2 - travelled;
        // Each direction keeps to its own side, leaving room to get past.
        final side = travelled <= length ? 0.32 : -0.32;
        return vertical ? Point(Town.roadX(road) + side, along) : Point(along, Town.roadY(road) + side);
      }(),
    ];
  }
}

/// A scooter. Immutable; [advance] gives the next step.
class Rider {
  const Rider({required this.x, required this.y, this.heading = -pi / 2, this.stun = 0, this.safe = 0});

  static const radius = 0.24;
  static const speed = 4.2;
  /// The parcel slows you a little, so you can be caught.
  static const loadedSpeed = 3.8;

  final double x, y, heading;
  /// Steps left unable to move, and steps left in which traffic cannot hit again.
  final int stun, safe;

  double distanceTo(double px, double py) => sqrt((x - px) * (x - px) + (y - py) * (y - py));

  /// [inputX], [inputY] is the stick: a vector no longer than 1.
  Rider advance(double inputX, double inputY, {required bool loaded}) {
    final safeLeft = max(0, safe - 1);
    if (stun > 0) return Rider(x: x, y: y, heading: heading, stun: stun - 1, safe: safeLeft);
    final reach = (loaded ? loadedSpeed : speed) * raceStepSeconds;
    var nx = x, ny = y;
    final dx = inputX * reach, dy = inputY * reach;
    final freeX = dx != 0 && Town.isFree(x + dx, y, radius);
    if (freeX) nx += dx;
    final freeY = dy != 0 && Town.isFree(nx, y + dy, radius);
    if (freeY) ny += dy;
    // Pushing into a corner: slide towards the middle of the street to make the turn easy.
    if (!freeX && inputX.abs() > 0.5 && inputY.abs() < 0.5) ny = _towardsRoad(nx, ny, reach, vertical: false);
    if (!freeY && inputY.abs() > 0.5 && inputX.abs() < 0.5) nx = _towardsRoad(nx, ny, reach, vertical: true);
    final moving = inputX != 0 || inputY != 0;
    return Rider(x: nx, y: ny, heading: moving ? atan2(inputY, inputX) : heading, safe: safeLeft);
  }

  /// One step of [y] (or of [x] when [vertical]) towards the nearest road, if it is close.
  static double _towardsRoad(double x, double y, double reach, {required bool vertical}) {
    final value = vertical ? x : y;
    final index = ((value - Town.roadHalf) / Town.spacing).round();
    final centre = vertical
        ? Town.roadX(index.clamp(0, Town.columns - 1))
        : Town.roadY(index.clamp(0, Town.rowsCount - 1));
    final gap = centre - value;
    if (gap.abs() > 1.0) return value;
    return value + gap.clamp(-reach, reach);
  }

  Rider stunned(int steps) => Rider(x: x, y: y, heading: heading, stun: steps, safe: steps + 90);
}

/// What can be asked of the host.
enum ParcelClaim { pickUp, steal, deliver }

/// Who has the parcel. [rev] counts the changes, so a claim made on old news is refused.
class Parcel {
  const Parcel({this.carrier, this.winner, this.rev = 0});

  final String? carrier, winner;
  final int rev;

  /// The parcel after [by] claims [claim], or this one unchanged if the claim does not stand.
  /// [shielded] is the short time after the parcel changes hands when it cannot be stolen.
  Parcel apply(ParcelClaim claim, String by, int claimRev, {required bool shielded}) {
    if (claimRev != rev || winner != null) return this;
    return switch (claim) {
      ParcelClaim.pickUp when carrier == null => Parcel(carrier: by, rev: rev + 1),
      ParcelClaim.steal when carrier != null && carrier != by && !shielded => Parcel(carrier: by, rev: rev + 1),
      ParcelClaim.deliver when carrier == by => Parcel(carrier: by, winner: by, rev: rev + 1),
      _ => this,
    };
  }
}

enum RaceMessageType { hello, here, bye, go, ride }

/// What the two phones tell each other.
class RaceMessage {
  const RaceMessage({
    required this.type,
    required this.from,
    this.raceId = '',
    this.seed = 0,
    this.x = 0,
    this.y = 0,
    this.heading = 0,
    this.parcel,
    this.claim,
    this.claimRev = 0,
    this.seq = 0,
    this.vx = 0,
    this.vy = 0,
  });

  final RaceMessageType type;
  final String from;
  /// Names one round, so a late message from the previous one is ignored.
  final String raceId;
  final int seed;
  final double x, y, heading;
  /// Sent by the host only: the truth about the parcel.
  final Parcel? parcel;
  /// Sent by the other rider only.
  final ParcelClaim? claim;
  final int claimRev;
  /// Counts the sender's position reports, so one that arrives late is not used.
  final int seq;
  /// How far the sender moved in its last step, so the other phone can keep them moving between reports.
  final double vx, vy;

  Map<String, dynamic> toJson() => {
        'kind': type.name,
        'user_id': from,
        'race': raceId,
        'seed': seed,
        'x': x,
        'y': y,
        'heading': heading,
        if (parcel != null) 'parcel': {'carrier': parcel!.carrier, 'winner': parcel!.winner, 'rev': parcel!.rev},
        if (claim != null) 'claim': claim!.name,
        'claim_rev': claimRev,
        'seq': seq,
        'vx': vx,
        'vy': vy,
      };

  static RaceMessage? fromJson(Map<String, dynamic> json) {
    final type = RaceMessageType.values.where((t) => t.name == json['kind']).firstOrNull;
    final from = json['user_id'];
    if (type == null || from is! String) return null;
    double number(Object? v, double limit) => v is num && v.isFinite ? v.toDouble().clamp(-limit, limit) : 0;
    final p = json['parcel'];
    return RaceMessage(
      type: type,
      from: from,
      raceId: json['race'] is String ? json['race'] as String : '',
      seed: json['seed'] is int ? json['seed'] as int : 0,
      x: number(json['x'], Town.width),
      y: number(json['y'], Town.height),
      heading: number(json['heading'], 4),
      parcel: p is Map && p['rev'] is int
          ? Parcel(
              carrier: p['carrier'] is String ? p['carrier'] as String : null,
              winner: p['winner'] is String ? p['winner'] as String : null,
              rev: p['rev'] as int,
            )
          : null,
      claim: ParcelClaim.values.where((c) => c.name == json['claim']).firstOrNull,
      claimRev: json['claim_rev'] is int ? json['claim_rev'] as int : 0,
      seq: json['seq'] is int ? json['seq'] as int : 0,
      vx: number(json['vx'], Rider.speed * raceStepSeconds),
      vy: number(json['vy'], Rider.speed * raceStepSeconds),
    );
  }
}
