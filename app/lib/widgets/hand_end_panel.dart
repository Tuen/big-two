import "package:big_two/rules/flourish.dart";
import "package:big_two/sound/table_sounds.dart";
import "package:big_two/widgets/hand_flourish.dart";
import "package:flutter/material.dart";

/// Hand summary. A winning flourish covers the list for about three seconds and
/// can be tapped away. The footer (New round, Deal next) stays tappable the
/// whole time, so the flourish does not hold up the next round.
class HandEndPanel extends StatefulWidget {
  final String title;
  final List<Widget> appBarActions;
  final FlourishCue? flourish;
  final bool soundOn;
  final List<Widget> children;
  final Widget? afterFlourish;
  final Widget footer;
  const HandEndPanel({
    super.key,
    required this.title,
    this.appBarActions = const [],
    required this.flourish,
    required this.soundOn,
    required this.children,
    this.afterFlourish,
    required this.footer,
  });

  @override
  State<HandEndPanel> createState() => _HandEndPanelState();
}

class _HandEndPanelState extends State<HandEndPanel> {
  late bool _showFlourish;

  @override
  void initState() {
    super.initState();
    _showFlourish = widget.flourish != null;
    if (_showFlourish && widget.soundOn) TableSounds.instance.flourish();
  }

  @override
  Widget build(BuildContext context) {
    final cue = widget.flourish;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: widget.appBarActions),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    ...widget.children,
                    if (!_showFlourish && widget.afterFlourish != null)
                      widget.afterFlourish!,
                  ],
                ),
                if (_showFlourish && cue != null)
                  Positioned.fill(
                    child: HandFlourish(
                      banner: "${cue.name} wins!",
                      skipLabel: "Tap to skip",
                      cards: cue.cards,
                      onFinished: () {
                        if (mounted) setState(() => _showFlourish = false);
                      },
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              key: const Key("end-actions"),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: widget.footer,
            ),
          ),
        ],
      ),
    );
  }
}
