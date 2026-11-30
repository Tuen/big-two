import "package:big_two/rules/cards.dart";
import "package:big_two/theme.dart";
import "package:big_two/widgets/playing_card_view.dart";
import "package:flutter/material.dart";

/// Face-up cards still in each hand after the flourish, or straight away
/// when the hand did not end on a winning play.
class LeftoverCards extends StatelessWidget {
  final List<String> names;
  final List<List<PlayingCard>> hands;
  const LeftoverCards({super.key, required this.names, required this.hands});

  @override
  Widget build(BuildContext context) {
    final seats = names.length < hands.length ? names.length : hands.length;
    return Column(
      key: const Key("leftover-cards"),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Cards still held",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (var seat = 0; seat < seats; seat++) ...[
          Text(names[seat],
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          if (hands[seat].isEmpty)
            const Text("out", style: TextStyle(color: gold, fontSize: 16))
          else
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final card in hands[seat])
                  PlayingCardView(card: card, width: 36)
              ],
            ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
