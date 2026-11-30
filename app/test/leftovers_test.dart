import "dart:convert";
import "dart:io";

import "package:big_two/online/leftovers.dart";
import "package:big_two/rules/cards.dart";
import "package:big_two/rules/game.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  test("a saved bot hand still rebuilds when the plays come back newest first", () {
    final saved = jsonDecode(File("test/fixtures/bot_hand.json").readAsStringSync()) as Map<String, dynamic>;
    final deck = (saved["deck"] as String).split(",");
    final running = [for (final n in saved["runningAtStart"] as List) n as int];
    final logged = [
      for (final row in saved["events"] as List)
        LoggedPlay(
          seq: (row as Map)["seq"] as int,
          kind: row["kind"].toString(),
          seat: row["seat"] as int,
          cards: [for (final card in row["cards"] as List) card.toString()],
        ),
    ];
    final newestFirst = [...logged]..sort((a, b) => b.seq.compareTo(a.seq));
    expect(newestFirst.first.seq, 67);

    final reversed = replay(
      parseCards(deck),
      running,
      saved["firstHand"] as bool,
      saved["previousWinner"] as int?,
      [for (final event in newestFirst) ReplayEvent(kind: event.kind, seat: event.seat, cards: event.cards)],
      defaultSettings,
    );
    expect(reversed, isA<StepBad>());

    final hands = leftoversFromSaved(
      deckReveal: saved["deck"] as String,
      runningAtStart: running,
      firstHand: saved["firstHand"] as bool,
      previousWinner: saved["previousWinner"] as int?,
      events: newestFirst,
      settings: defaultSettings,
    );
    expect(hands, isNotNull);
    final shown = [
      for (final hand in hands!) [for (final card in hand) formatCard(card)],
    ];
    expect(shown, [
      for (final hand in saved["left"] as List) [for (final card in hand as List) card.toString()],
    ]);
  });
}
