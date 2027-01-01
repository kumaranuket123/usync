import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/games/delivery_race.dart';

void main() {
  test('every round starts on the road, away from the kitchen, with a house to go to', () {
    for (var seed = 0; seed < 200; seed++) {
      final r = DeliveryRound(seed);
      for (final p in [r.start, r.kitchen, r.house]) {
        expect(Town.isFree(p.x, p.y, Rider.radius), isTrue);
      }
      expect(Town.isFree(r.start.x - 0.3, r.start.y, Rider.radius), isTrue);
      expect(Town.isFree(r.start.x + 0.3, r.start.y, Rider.radius), isTrue);
      expect(r.start.distanceTo(r.kitchen), greaterThanOrEqualTo(6));
      expect(r.house.distanceTo(r.kitchen), greaterThanOrEqualTo(7));
    }
  });

  test('a scooter cannot ride into buildings or out of town', () {
    for (var a = 0.0; a < 2 * pi; a += pi / 8) {
      var rider = Rider(x: Town.roadX(1), y: Town.roadY(2));
      for (var i = 0; i < 600; i++) {
        rider = rider.advance(cos(a), sin(a), loaded: false);
        expect(Town.isFree(rider.x, rider.y, Rider.radius - 0.001), isTrue);
      }
    }
  });

  test('pushing sideways near a junction turns into the street', () {
    var rider = Rider(x: Town.roadX(1), y: Town.roadY(1) + 0.7);
    for (var i = 0; i < 60; i++) {
      rider = rider.advance(1, 0, loaded: false);
    }
    expect(rider.x, greaterThan(Town.roadX(1) + 1));
  });

  test('the parcel: pick up, steal, deliver, and no claims on old news', () {
    var p = const Parcel().apply(ParcelClaim.pickUp, 'a', 0, shielded: false);
    expect(p.carrier, 'a');
    expect(p.apply(ParcelClaim.pickUp, 'b', 0, shielded: false), same(p));
    expect(p.apply(ParcelClaim.steal, 'b', 1, shielded: true), same(p));
    p = p.apply(ParcelClaim.steal, 'b', 1, shielded: false);
    expect(p.apply(ParcelClaim.deliver, 'a', 2, shielded: false), same(p));
    p = p.apply(ParcelClaim.deliver, 'b', 2, shielded: false);
    expect(p.winner, 'b');
  });

  test('messages survive the channel and bad ones are dropped', () {
    const m = RaceMessage(
      type: RaceMessageType.ride, from: 'a', raceId: 'r', x: 1, y: 2,
      parcel: Parcel(carrier: 'a', rev: 3), claim: ParcelClaim.steal, claimRev: 3,
    );
    final back = RaceMessage.fromJson(m.toJson())!;
    expect((back.parcel!.carrier, back.parcel!.rev, back.claim, back.x), ('a', 3, ParcelClaim.steal, 1.0));
    expect(RaceMessage.fromJson({'kind': 'nope', 'user_id': 'a'}), isNull);
  });
}
