import "dart:io";

import "package:big_two/rules/cards.dart";
import "package:big_two/rules/flourish.dart";
import "package:big_two/rules/game.dart";
import "package:big_two/version.dart";
import "package:big_two/widgets/hand_end_panel.dart";
import "package:big_two/widgets/leftover_cards.dart";
import "package:flutter/material.dart" hide Step;
import "package:flutter_test/flutter_test.dart";

void main() {
  testWidgets("a tap skips the win flourish and the deal button stays usable",
      (tester) async {
    var dealt = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HandEndPanel(
          title: "Hand over",
          flourish: FlourishCue(
              seat: 0, name: "Ada", cards: [parseCard("7H"), parseCard("7D")]),
          soundOn: false,
          afterFlourish: LeftoverCards(names: const [
            "Ada",
            "Bo"
          ], hands: [
            const [],
            [parseCard("KS")]
          ]),
          footer: FilledButton(
              onPressed: () => dealt++, child: const Text("Deal next hand")),
          children: const [Text("Ada: 0 cards")],
        ),
      ),
    );
    expect(find.text("Ada wins!"), findsOneWidget);
    expect(find.text("Tap to skip"), findsOneWidget);
    expect(find.text("Cards still held"), findsNothing);
    expect(find.text("Deal next hand"), findsOneWidget);
    await tester.tap(find.text("Deal next hand"));
    expect(dealt, 1);
    await tester.tap(find.byKey(const Key("hand-flourish")));
    await tester.pump();
    expect(find.text("Ada wins!"), findsNothing);
    expect(find.text("Cards still held"), findsOneWidget);
    expect(find.text("out"), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text("Cards still held"), findsOneWidget);
  });

  testWidgets(
      "the flourish stays up for three seconds, then the leftovers appear",
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HandEndPanel(
          title: "Hand over",
          flourish: FlourishCue(seat: 0, name: "Ada", cards: [parseCard("AS")]),
          soundOn: false,
          afterFlourish: const Text("leftovers"),
          footer: const Text("New round"),
          children: const [Text("scores")],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text("Ada wins!"), findsOneWidget);
    expect(find.text("leftovers"), findsNothing);
    expect(find.text("New round"), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text("Ada wins!"), findsNothing);
    expect(find.text("leftovers"), findsOneWidget);
  });

  test("a stuck hand has no flourish, and a winning play keeps its cards", () {
    expect(
      flourishCue(
          closedReason: "stuck",
          winner: null,
          names: const ["Ada"],
          trickCards: const ["3D"]),
      isNull,
    );
    final won = flourishCue(
      closedReason: "winner",
      winner: 0,
      names: const ["Ada", "Bo"],
      trickCards: const ["7H", "7D"],
      trickSeat: 0,
    );
    expect(won!.name, "Ada");
    expect(won.cards.map(formatCard).toList(), ["7H", "7D"]);
    final other = flourishCue(
      closedReason: "winner",
      winner: 1,
      names: const ["Ada", "Bo"],
      trickCards: const ["7H"],
      trickSeat: 0,
    );
    expect(other!.cards, isEmpty);
  });

  test("pubspec, the bundled version, and version.json name the same release",
      () {
    final pubspec = File("pubspec.yaml").readAsStringSync();
    final named = RegExp(r"^version:\s*(\S+)", multiLine: true)
        .firstMatch(pubspec)!
        .group(1)!;
    final version = named.split("+").first;
    final build = named.split("+").last;
    expect(bundledAppVersion, version);
    final json = File("web/version.json").readAsStringSync();
    expect(json, contains('"version": "$version"'));
    expect(json, contains('"build_number": "$build"'));
  });

  test("replaying the saved plays, including a timeout, rebuilds the leftovers",
      () {
    final deck = fullDeck();
    final settings = defaultSettings;
    final start =
        replay(deck, const [0, 0, 0, 0], true, null, const [], settings)
            as StepOk;
    final seat = start.state.turn;
    final played = replay(
        deck,
        const [0, 0, 0, 0],
        true,
        null,
        [
          ReplayEvent(kind: "play", seat: seat, cards: const ["3D"]),
        ],
        settings) as StepOk;
    expect(played.state.hands[seat].map(formatCard), isNot(contains("3D")));
    expect(played.state.hands[seat], hasLength(12));

    final next = played.state.turn;
    final held = played.state.hands[next].map(formatCard).toList();
    final timed = replay(
        deck,
        const [0, 0, 0, 0],
        true,
        null,
        [
          ReplayEvent(kind: "play", seat: seat, cards: const ["3D"]),
          ReplayEvent(kind: "timeout", seat: next, cards: const ["AS"]),
        ],
        settings) as StepOk;
    expect(timed.state.hands[next].map(formatCard).toList(), held);
    expect(timed.state.consecutivePasses, greaterThan(0));
  });

  test("a whole hand replayed from the deal matches the cards left", () {
    final seat0 = [
      for (var rank = 3; rank <= 14; rank++) PlayingCard(rank, Suit.diamonds),
      const PlayingCard(4, Suit.clubs)
    ];
    final used = seat0.map(formatCard).toSet();
    final deck = [
      ...seat0,
      ...fullDeck().where((card) => !used.contains(formatCard(card)))
    ];
    final settings = defaultSettings;
    var step = replay(deck, const [0, 0, 0, 0], true, null, const [], settings)
        as StepOk;
    final events = <ReplayEvent>[];
    for (var guard = 0;
        step.state.status != "complete" && guard < 200;
        guard++) {
      final seat = step.state.turn;
      final cards = lowestLegalPlay(step.state, seat, settings);
      final Step next;
      if (cards == null) {
        events.add(ReplayEvent(kind: "pass", seat: seat));
        next = applyPass(step.state, seat, settings);
      } else {
        events.add(ReplayEvent(kind: "play", seat: seat, cards: cards));
        next = applyPlay(step.state, seat, cards, settings);
      }
      expect(next, isA<StepOk>(),
          reason: next is StepBad ? next.message : null);
      step = next as StepOk;
    }
    expect(step.state.status, "complete");
    final again = replay(deck, const [0, 0, 0, 0], true, null, events, settings)
        as StepOk;
    expect(again.state.winner, step.state.winner);
    expect(step.result, isNotNull);
    expect(step.result!.cardsLeft[step.state.winner!], 0);
    for (var seat = 0; seat < 4; seat++) {
      expect(again.state.hands[seat].map(formatCard).toList(),
          step.state.hands[seat].map(formatCard).toList());
      if (seat == step.state.winner) expect(again.state.hands[seat], isEmpty);
    }
  });
}
