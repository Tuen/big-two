import "package:big_two/rules/cards.dart";
import "package:big_two/rules/game.dart";

/// One row from the saved play log.
class LoggedPlay {
  final int seq;
  final String kind;
  final int seat;
  final List<String> cards;
  const LoggedPlay({required this.seq, required this.kind, required this.seat, required this.cards});
}

/// Cards still held, rebuilt from the revealed deal and the saved plays.
/// The database can hand those plays back newest first. They are put back in
/// the order they were made before the hand is replayed.
List<List<PlayingCard>>? leftoversFromSaved({
  required String deckReveal,
  required List<int> runningAtStart,
  required bool firstHand,
  required int? previousWinner,
  required List<LoggedPlay> events,
  required Settings settings,
}) {
  if (deckReveal.isEmpty) return null;
  final ordered = [...events]..sort((a, b) => a.seq.compareTo(b.seq));
  final Step step;
  try {
    step = replay(
      parseCards(deckReveal.split(",")),
      runningAtStart,
      firstHand,
      previousWinner,
      [for (final event in ordered) ReplayEvent(kind: event.kind, seat: event.seat, cards: event.cards)],
      settings,
    );
  } on FormatException {
    return null;
  }
  if (step is! StepOk || step.state.status != "complete") return null;
  return step.state.hands;
}
