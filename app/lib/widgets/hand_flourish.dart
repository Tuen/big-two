import "dart:math" as math;

import "package:big_two/rules/cards.dart";
import "package:big_two/theme.dart";
import "package:big_two/widgets/playing_card_view.dart";
import "package:flutter/material.dart";

const flourishLength = Duration(milliseconds: 3000);

class _Bit {
  final double x;
  final double delay;
  final double drift;
  final double spin;
  final double size;
  final Color color;
  const _Bit(this.x, this.delay, this.drift, this.spin, this.size, this.color);
}

List<_Bit> _bits() {
  final random = math.Random(4);
  const colors = [
    gold,
    Colors.white,
    cardRed,
    Color(0xFF7DDBA0),
    Color(0xFF7EC8F0),
  ];
  return [
    for (var i = 0; i < 36; i++)
      _Bit(
        random.nextDouble(),
        random.nextDouble() * 0.35,
        (random.nextDouble() - 0.5) * 36,
        (random.nextDouble() - 0.5) * 8,
        6 + random.nextDouble() * 7,
        colors[i % colors.length],
      ),
  ];
}

final List<_Bit> _confetti = _bits();

/// A short celebration. Tap anywhere on it to skip. It does not cover the
/// round actions underneath its parent.
class HandFlourish extends StatefulWidget {
  final String banner;
  final String skipLabel;
  final List<PlayingCard> cards;
  final VoidCallback onFinished;
  const HandFlourish({
    super.key,
    required this.banner,
    required this.skipLabel,
    required this.cards,
    required this.onFinished,
  });

  @override
  State<HandFlourish> createState() => _HandFlourishState();
}

class _HandFlourishState extends State<HandFlourish>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: flourishLength)
      ..addStatusListener(_onStatus)
      ..forward();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _finish();
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key("hand-flourish"),
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: felt),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final fan =
                Curves.easeOutBack.transform((t / 0.16).clamp(0.0, 1.0));
            final bannerIn = ((t - 0.03) / 0.08).clamp(0.0, 1.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _ConfettiPainter(t)),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _fan(fan),
                    const SizedBox(height: 18),
                    Opacity(
                      opacity: bannerIn,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          widget.banner,
                          key: const Key("flourish-banner"),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            color: gold,
                            height: 1.05,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Opacity(
                    opacity: bannerIn,
                    child: Text(
                      widget.skipLabel,
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _fan(double fan) {
    final cards = widget.cards;
    if (cards.isEmpty) return const SizedBox(height: 120);
    final width = math.min(86.0, MediaQuery.sizeOf(context).width / 4.4);
    final count = cards.length;
    return SizedBox(
      height: width * 1.42 + 28,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Transform.translate(
              offset: Offset(_spread(count, i) * 32 * fan,
                  _spread(count, i).abs() * 8 * fan),
              child: Transform.rotate(
                angle: _spread(count, i) * 0.2 * fan,
                child:
                    PlayingCardView(card: cards[i], width: width, glow: true),
              ),
            ),
        ],
      ),
    );
  }

  double _spread(int count, int index) {
    if (count <= 1) return 0;
    return (index / (count - 1)) * 2 - 1;
  }
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  const _ConfettiPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final bit in _confetti) {
      final travel = ((t - bit.delay) / (1 - bit.delay)).clamp(0.0, 1.0);
      if (travel <= 0) continue;
      final x = bit.x * size.width + math.sin(travel * 7) * bit.drift;
      final y = -16 + travel * (size.height + 28);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(travel * bit.spin);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset.zero, width: bit.size, height: bit.size * 0.6),
          const Radius.circular(1.5),
        ),
        Paint()..color = bit.color.withValues(alpha: 0.95),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => oldDelegate.t != t;
}
