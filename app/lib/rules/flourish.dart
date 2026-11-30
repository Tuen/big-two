import "package:big_two/rules/cards.dart";

/// Shown when someone plays their last card. Built only from fields the
/// table already shares: who won, why the hand closed, and the last trick.
class FlourishCue {
  final int seat;
  final String name;
  final List<PlayingCard> cards;
  const FlourishCue(
      {required this.seat, required this.name, required this.cards});
}

/// A winning play. A stuck hand does not flourish.
FlourishCue? flourishCue({
  required String? closedReason,
  required int? winner,
  required List<String> names,
  required List<String> trickCards,
  int? trickSeat,
}) {
  if (closedReason != "winner") return null;
  if (winner == null || winner < 0 || winner >= names.length) return null;
  final cards = <PlayingCard>[];
  if (trickSeat == null || trickSeat == winner) {
    for (final id in trickCards) {
      try {
        cards.add(parseCard(id));
      } on FormatException {
        return FlourishCue(seat: winner, name: names[winner], cards: const []);
      }
    }
  }
  return FlourishCue(seat: winner, name: names[winner], cards: cards);
}
