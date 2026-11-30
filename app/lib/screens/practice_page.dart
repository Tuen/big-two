import "dart:async";
import "dart:math";

import "package:big_two/online/action_reel.dart";
import "package:big_two/online/snapshot.dart";
import "package:big_two/rules/cards.dart";
import "package:big_two/rules/combo.dart";
import "package:big_two/rules/commit.dart";
import "package:big_two/rules/game.dart";
import "package:big_two/rules/score.dart";
import "package:big_two/sound/table_sounds.dart";
import "package:big_two/theme.dart";
import "package:big_two/widgets/leave_guard.dart";
import "package:big_two/widgets/score_sheet.dart";
import "package:big_two/widgets/table_view.dart";
import "package:big_two/widgets/win_flourish.dart";
import "package:flutter/material.dart" hide Step;
import "package:flutter/services.dart";
import "package:shared_preferences/shared_preferences.dart";

class PracticePage extends StatefulWidget {
  final List<String> names;
  final Settings settings;
  final bool sound;
  final bool testPreview;
  const PracticePage({
    super.key,
    required this.names,
    required this.settings,
    required this.sound,
    this.testPreview = false,
  });

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  late Settings _settings;
  late List<String> _names;
  HandState? _state;
  HandResult? _result;
  final List<ScoreHand> _hands = [];
  List<int> _totals = [0, 0, 0, 0];
  int _round = 1;
  bool _cover = false;
  bool _startingRound = false;
  final Set<String> _selected = {};
  List<String> _order = [];
  String _banner = "";
  String? _reason;
  String? _commitment;
  String? _deck;
  Timer? _ticker;
  int? _secondsLeft;
  late final List<TextEditingController> _nameControllers;
  late bool _sound;
  final List<RecentAction> _acts = [];
  final Map<int, DateTime> _passUntil = {};
  int _seq = 0;
  int _playToken = 0;
  int _dealToken = 0;
  String _trickOrigin = "";
  bool _fanned = false;
  _UndoSnap? _undo;
  bool _sweeping = false;
  Timer? _sweep;
  int _sweepGen = 0;
  Timer? _lastCard;
  int _lastCardGen = 0;
  Timer? _autoplay;
  int _autoplayGen = 0;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
    _names = [...widget.names];
    _round = _settings.firstRoundNumber;
    _nameControllers = [for (final name in _names) TextEditingController(text: name)];
    _sound = widget.sound;
    TableSounds.instance.enabled = _sound;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sweep?.cancel();
    _lastCard?.cancel();
    _autoplay?.cancel();
    for (final controller in _nameControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _deal() {
    if (_startingRound) {
      _totals = [0, 0, 0, 0];
      _round += 1;
      _hands.clear();
      _startingRound = false;
    }
    final deck = shuffleDeck();
    final committed = commitDeck(deck);
    final first = _hands.isEmpty;
    final previous = _result?.winner;
    final state = startHand(deck, [..._totals], first, previous);
    setState(() {
      _state = state;
      _result = null;
      _deck = committed.canonical;
      _commitment = committed.commitment;
      _selected.clear();
      _order = sortCards(state.hands[state.turn], "rank").map(formatCard).toList();
      _banner = "Hand started. The deal commitment is saved in Scores.";
      _reason = null;
      _cover = true;
      _secondsLeft = null;
      _acts.clear();
      _passUntil.clear();
      _fanned = false;
      _seq = 0;
      _undo = null;
      _sweeping = false;
    });
    _sweepGen += 1;
    _sweep?.cancel();
    _ticker?.cancel();
    _cancelAutoplay();
    TableSounds.instance.unlock();
    TableSounds.instance.deal();
  }

  void _openScene(HandState state, String banner) {
    setState(() {
      _state = state;
      _result = null;
      _deck = null;
      _commitment = null;
      _selected.clear();
      _order = sortCards(state.hands[0], "rank").map(formatCard).toList();
      _banner = banner;
      _reason = null;
      _cover = true;
      _secondsLeft = null;
      _acts.clear();
      _passUntil.clear();
      _fanned = false;
      _seq = 0;
      _undo = null;
      _sweeping = false;
    });
    _sweepGen += 1;
    _sweep?.cancel();
    _cancelAutoplay();
  }

  HandState _scene({
    required List<String> you,
    required List<String> next,
    String? trick,
    int trickSeat = 3,
  }) {
    final yours = parseCards(you);
    final nxt = parseCards(next);
    final used = {...yours.map(formatCard), ...nxt.map(formatCard)};
    if (trick != null) used.add(trick);
    final rest = [for (final card in fullDeck()) if (!used.contains(formatCard(card))) card];
    final half = rest.length ~/ 2;
    final trickCards = trick == null ? const <String>[] : [trick];
    return makeState(
      hands: [yours, nxt, rest.sublist(0, half), rest.sublist(half)],
      turn: 0,
      trick: trick == null ? null : identify(parseCards(trickCards)),
      trickSeat: trick == null ? null : trickSeat,
      trickCards: trickCards,
    );
  }

  void _dealExample() {
    _openScene(
      _scene(
        you: ["3D", "4C", "4H", "5D", "6D", "7D", "8D", "9D", "TC", "KS", "AH", "9S", "2C"],
        next: ["QS"],
      ),
      "${_names[1]} has one card. A single must be your 2♣. A pair or the diamond straight is fine.",
    );
  }

  void _dealMustPlay() {
    _openScene(
      _scene(you: ["3D", "9C", "KS", "2H"], next: ["QS"], trick: "8D"),
      "${_names[1]} has one card. The 8♦ is not a 2, and your 2♥ beats it, so you must play the 2♥. Pass is off.",
    );
  }

  void _dealTwoOnTable() {
    _openScene(
      _scene(you: ["9C", "2C", "2S"], next: ["QS"], trick: "2D"),
      "A 2♦ is on the table. You may pass, even with the 2♠. If you play a single, it must be the 2♠.",
    );
  }

  void _dealCannotBeat() {
    _openScene(
      _scene(you: ["3D", "KH", "AH"], next: ["QS"], trick: "AS"),
      "The A♠ is on the table. Your A♥ can't beat it, so you may pass.",
    );
  }

  void _dealNormalSingle() {
    _openScene(
      _scene(you: ["3D", "7C", "AS"], next: ["QS", "4C"], trick: "5D"),
      "${_names[1]} has two cards, so this is a normal single. You may pass, or play the 7♣ or the A♠.",
    );
  }

  void _runDeal(void Function() deal) {
    _names = [for (final controller in _nameControllers) controller.text.trim()];
    if (_names.any((name) => name.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter all four names.")));
      return;
    }
    deal();
  }

  void _cancelAutoplay() {
    _autoplay?.cancel();
    _autoplay = null;
    _autoplayGen += 1;
  }

  /// With Autoplay on, pass a player the public checks skip. The lone 2♠ sweep stays as it is.
  void _armAutoplay() {
    if (_autoplay != null) return;
    final state = _state;
    final gen = _autoplayGen;
    if (state == null || _sweeping || state.status != "playing" || !_settings.autoplay) return;
    if (state.trickCards.length == 1 && state.trickCards.first == "2S") return;
    if (!shouldAutoPass(state, state.turn, _settings)) return;
    _autoplay = Timer(const Duration(seconds: 1), () {
      _autoplay = null;
      if (!mounted || gen != _autoplayGen) return;
      final current = _state;
      if (current == null || _sweeping || current.status != "playing") return;
      if (!shouldAutoPass(current, current.turn, _settings)) return;
      final seat = current.turn;
      final step = applyPass(current, seat, _settings);
      if (step is! StepOk) return;
      _stash(current);
      _remember(seat, "pass", const [], noPlayMessage);
      TableSounds.instance.pass();
      _apply(StepOk(step.state, step.result, noPlayMessage));
    });
  }

  void _reveal() {
    _ticker?.cancel();
    final seconds = _settings.turnTimerSeconds;
    final state = _state;
    setState(() {
      _cover = false;
      _undo = null;
      _secondsLeft = seconds == 0 ? null : seconds;
      if (!_fanned) {
        _fanned = true;
        _dealToken += 1;
      }
      if (state != null && state.trickSeat != null && state.trickCards.isNotEmpty) {
        _playToken += 1;
        _trickOrigin = seatOrigin(state.trickSeat!, state.turn);
      }
      _armPasses();
    });
    TableSounds.instance.unlock();
    TableSounds.instance.yourTurn();
    _armTimer();
    _armLastCard();
  }

  void _armTimer() {
    _ticker?.cancel();
    final seconds = _settings.turnTimerSeconds;
    final state = _state;
    if (seconds == 0 || state == null || state.status != "playing" || _cover || _sweeping) return;
    final started = DateTime.now();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _state == null || _cover || _sweeping) return;
      final left = seconds - DateTime.now().difference(started).inSeconds;
      if (left <= 0) {
        _ticker?.cancel();
        _applyTimeout();
      } else {
        setState(() => _secondsLeft = left);
      }
    });
  }

  void _stash(HandState state) {
    _undo = _UndoSnap(
      state: state,
      order: [..._order],
      acts: [..._acts],
      seq: _seq,
    );
  }

  void _undoLast() {
    final snap = _undo;
    if (snap == null) return;
    _sweepGen += 1;
    _sweep?.cancel();
    _lastCard?.cancel();
    _ticker?.cancel();
    _cancelAutoplay();
    setState(() {
      _state = snap.state;
      _order = [...snap.order];
      _acts
        ..clear()
        ..addAll(snap.acts);
      _seq = snap.seq;
      _banner = "Move undone";
      _undo = null;
      _sweeping = false;
      _cover = false;
      _selected.clear();
      _reason = null;
      _result = null;
      _secondsLeft = null;
    });
    _armTimer();
    _armLastCard();
    _armAutoplay();
  }

  void _beginSweep(StepOk ok) {
    _cancelAutoplay();
    _ticker?.cancel();
    final gen = ++_sweepGen;
    setState(() {
      _state = ok.state;
      _banner = "2♠ – everyone passes";
      _reason = null;
      _selected.clear();
      _cover = false;
      _sweeping = true;
      _secondsLeft = null;
    });
    _sweep?.cancel();
    _lastCard?.cancel();
    _sweep = Timer(const Duration(seconds: 1), () {
      if (!mounted || gen != _sweepGen) return;
      _finishSweep();
    });
  }

  void _finishSweep() {
    var state = _state;
    if (state == null) return;
    StepOk? last;
    for (var i = 0; i < 3; i++) {
      if (state!.status != "playing" || state!.trick == null) break;
      final step = applyPass(state!, state!.turn, _settings);
      if (step is! StepOk) break;
      _remember(state!.turn, "pass", const [], "Pass");
      last = step;
      state = step.state;
    }
    _undo = null;
    if (last != null && last.state.status == "complete") {
      setState(() => _sweeping = false);
      _apply(last);
      return;
    }
    setState(() {
      _state = state;
      _sweeping = false;
      _cover = false;
      _banner = "2♠ – everyone passes";
      _selected.clear();
      _reason = null;
      _order = sortCards(state!.hands[state.turn], "rank").map(formatCard).toList();
      _secondsLeft = null;
    });
    _armPasses();
    _armTimer();
    _armLastCard();
    _armAutoplay();
  }

  void _armLastCard() {
    _lastCard?.cancel();
    final state = _state;
    final gen = ++_lastCardGen;
    if (state == null || state.status != "playing" || _cover || _sweeping) return;
    final card = automaticLastCard(state, state.turn, _settings);
    if (card == null) return;
    _lastCard = Timer(const Duration(seconds: 1), () {
      if (!mounted || gen != _lastCardGen) return;
      _playLastCard(card);
    });
  }

  void _playLastCard(String card) {
    final state = _state;
    if (state == null || _cover || _sweeping || state.status != "playing") return;
    if (automaticLastCard(state, state.turn, _settings) != card) return;
    final step = applyPlay(state, state.turn, [card], _settings);
    if (step is! StepOk || step.state.status != "complete") return;
    _undo = null;
    _remember(state.turn, "play", [card], _comboLabel([card]));
    TableSounds.instance.playCard();
    _apply(StepOk(step.state, step.result, lastCardMessage(_names[state.turn])));
  }

  void _apply(Step step) {
    if (step is StepBad) {
      setState(() => _reason = step.message);
      return;
    }
    final ok = step as StepOk;
    final before = _state?.bonuses.length ?? 0;
    var banner = ok.message;
    if (ok.state.bonuses.length > before) {
      final bonus = ok.state.bonuses.last;
      banner = "${_names[bonus.seat]} played a ${bonus.combo}. +${bonus.pointsEach} to everyone else.";
    }
    if (_sound) HapticFeedback.mediumImpact();
    _ticker?.cancel();
    if (ok.state.status == "complete" && ok.result != null) {
      TableSounds.instance.handOver(roundOver: ok.result!.roundOver);
      final result = ok.result!;
      final date = _today();
      final bonuses = result.bonuses.map((bonus) => "${_names[bonus.seat]} ${bonus.combo} +${bonus.pointsEach}").join("; ");
      setState(() {
        _state = ok.state;
        _result = result;
        _totals = [...result.runningTotals];
        _banner = banner;
        _reason = null;
        _cover = false;
        _selected.clear();
        _secondsLeft = null;
        _hands.add(ScoreHand(
          round: _round,
          hand: _hands.length + 1,
          date: date,
          players: [..._names],
          cardsLeft: result.cardsLeft,
          handPoints: result.handPoints,
          totals: result.runningTotals,
          bonuses: bonuses,
          roundOver: result.roundOver,
        ));
      });
      return;
    }
    setState(() {
      _state = ok.state;
      _banner = banner;
      _reason = null;
      _selected.clear();
      _cover = true;
      _order = sortCards(ok.state.hands[ok.state.turn], "rank").map(formatCard).toList();
      _secondsLeft = null;
    });
    if (ok.state.status == "playing") _armAutoplay();
  }

  void _applyTimeout() {
    _cancelAutoplay();
    final before = _state;
    if (before == null) return;
    final step = applyTimeout(before, _settings);
    if (step is StepOk) {
      if (step.state.status == "complete") {
        _undo = null;
      } else {
        _stash(before);
      }
      final seat = before.turn;
      final played = step.state.hands[seat].length < before.hands[seat].length;
      if (played) {
        final cards = [...step.state.trickCards];
        _remember(seat, "play", cards, _comboLabel(cards));
        TableSounds.instance.playCard();
        if (cards.length == 1 && cards.single == "2S" && step.state.status == "playing") {
          _beginSweep(step);
          return;
        }
      } else {
        _remember(seat, "pass", const [], "Pass");
        TableSounds.instance.pass();
      }
    }
    _apply(step);
  }

  void _playSelected() {
    final state = _state;
    if (state == null || _sweeping) return;
    _cancelAutoplay();
    _lastCard?.cancel();
    _lastCardGen += 1;
    final cards = _selected.toList();
    final step = applyPlay(state, state.turn, cards, _settings);
    if (step is StepOk) {
      if (step.state.status == "complete") {
        _undo = null;
      } else {
        _stash(state);
      }
      _remember(state.turn, "play", cards, _comboLabel(cards));
      TableSounds.instance.unlock();
      TableSounds.instance.playCard();
      if (step.state.status == "playing" && cards.length == 1 && cards.single == "2S") {
        _beginSweep(step);
        return;
      }
    }
    _apply(step);
  }

  void _passTurn() {
    final state = _state;
    if (state == null || _sweeping) return;
    _cancelAutoplay();
    _lastCard?.cancel();
    _lastCardGen += 1;
    final step = applyPass(state, state.turn, _settings);
    if (step is StepOk) {
      if (step.state.status == "complete") {
        _undo = null;
      } else {
        _stash(state);
      }
      _remember(state.turn, "pass", const [], "Pass");
      TableSounds.instance.unlock();
      TableSounds.instance.pass();
    }
    _apply(step);
  }

  void _remember(int seat, String kind, List<String> cards, String label) {
    _acts.add(RecentAction(seq: ++_seq, seat: seat, kind: kind, cards: cards, label: label));
  }

  String _comboLabel(List<String> cards) {
    final combo = identify(parseCards(cards), wrap: _settings.straightsWrap);
    return combo?.label ?? "Play";
  }

  void _armPasses() {
    final until = DateTime.now().add(const Duration(milliseconds: 1500));
    for (var i = _acts.length - 1; i >= 0; i--) {
      if (_acts[i].kind == "play") break;
      _passUntil[_acts[i].seat] = until;
    }
    if (_passUntil.isEmpty) return;
    Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() {});
    });
  }

  bool _passing(int seat) {
    final until = _passUntil[seat];
    return until != null && until.isAfter(DateTime.now());
  }

  String _passChip(int seat) {
    if (!_passing(seat)) return "Pass";
    for (var index = _acts.length - 1; index >= 0; index--) {
      final act = _acts[index];
      if (act.seat == seat && act.kind == "pass") {
        return act.label == noPlayMessage ? "auto-pass" : "Pass";
      }
    }
    return "Pass";
  }

  (ShownPlay?, ShownPlay?) _piles(HandState state) {
    final plays = _acts.where((act) => act.kind == "play").toList();
    if (plays.isEmpty) return (null, null);
    if (state.trick == null) {
      final last = plays.last;
      return (null, ShownPlay(seat: last.seat, cards: last.cards, label: last.label, lastTrick: true));
    }
    final last = plays.last;
    final current = ShownPlay(seat: last.seat, cards: last.cards, label: last.label, lastTrick: false);
    if (plays.length < 2) return (current, null);
    final earlier = plays[plays.length - 2];
    return (current, ShownPlay(seat: earlier.seat, cards: earlier.cards, label: earlier.label, lastTrick: false));
  }

  Future<void> _toggleSound() async {
    final next = !_sound;
    setState(() {
      _sound = next;
      TableSounds.instance.enabled = next;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool("sound", next);
  }

  String _today() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, "0");
    final day = now.day.toString().padLeft(2, "0");
    return "${now.year}-$month-$day";
  }

  void _sort(String mode) {
    final state = _state;
    if (state == null || state.status != "playing") return;
    setState(() {
      _order = sortCards(state.hands[state.turn], mode).map(formatCard).toList();
    });
  }

  void _reorder(int from, int to) {
    setState(() {
      final card = _order.removeAt(from);
      _order.insert(to, card);
    });
  }

  Future<void> _scores() async {
    final state = _state;
    await showScoreSheet(
      context: context,
      season: _settings.season,
      round: _round,
      names: _names,
      totals: state == null ? _totals : (state.status == "complete" ? _totals : state.running),
      handStillGoing: state?.status == "playing",
      hands: _hands,
      commitment: _commitment,
      deckReveal: state?.status == "complete" ? _deck : null,
      commitmentMatches: state?.status == "complete" ? commitDeck(parseCards(_deck!.split(","))).commitment == _commitment : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final playing = state?.status == "playing";
    final dealt = state != null || (_hands.isNotEmpty && !_startingRound);
    final roundOver = _result?.roundOver == true;
    final Widget page;
    if (state == null) {
      page = _setup();
    } else if (_sweeping && playing) {
      page = _sweepScreen();
    } else if (_cover && playing) {
      page = _coverScreen(state);
    } else if (state.status == "complete") {
      page = _summary(state);
    } else {
      page = _table(state);
    }
    return LeaveGate(
      warn: shouldWarnBeforeLeaving(dealt: dealt, handInProgress: playing, roundOver: roundOver),
      host: true,
      child: page,
    );
  }

  void _swapSeats(int from, int to) {
    setState(() {
      final moving = _nameControllers[from].text;
      _nameControllers[from].text = _nameControllers[to].text;
      _nameControllers[to].text = moving;
    });
  }

  void _shuffleSeats() {
    final random = Random.secure();
    setState(() {
      final names = [for (final controller in _nameControllers) controller.text];
      shuffleInPlace(names, () => random.nextInt(0x100000000));
      for (var seat = 0; seat < names.length; seat++) {
        _nameControllers[seat].text = names[seat];
      }
    });
  }

  Widget _setup() {
    return Scaffold(
      appBar: AppBar(title: Text(_startingRound ? "Next round" : "This device")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            _startingRound
                ? "Round ${_round + 1}. Change the seating, then deal. Seat 1 leads."
                : "Four players pass this phone around. Cards stay hidden between turns. Seat 1 leads.",
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 16),
          for (var seat = 0; seat < 4; seat++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameControllers[seat],
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: seat == 0 ? "Seat 1, leads" : "Seat ${seat + 1}",
                        filled: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: "Move up",
                    onPressed: seat == 0 ? null : () => _swapSeats(seat, seat - 1),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: "Move down",
                    onPressed: seat == 3 ? null : () => _swapSeats(seat, seat + 1),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(onPressed: _shuffleSeats, child: const Text("Shuffle seats")),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _settings.passLocks,
            title: const Text("Passing locks you out for the rest of the trick"),
            onChanged: (value) => setState(() => _settings = _settings.copyWith(passLocks: value)),
          ),
          SwitchListTile(
            value: _settings.autoplay,
            title: const Text("Autoplay"),
            subtitle: const Text("Off until you turn it on. Pass a short hand or the best play of its kind. A single 2♠ is always passed."),
            onChanged: (value) => setState(() => _settings = _settings.copyWith(autoplay: value)),
          ),
          SwitchListTile(
            value: _settings.straightsWrap,
            title: const Text("Straight wrap"),
            subtitle: const Text("Saved for this game. A straight still cannot pass the 2."),
            onChanged: (value) => setState(() => _settings = _settings.copyWith(straightsWrap: value)),
          ),
          const Text("Turn timer", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Wrap(
            spacing: 8,
            children: [
              for (final seconds in [0, 15, 30, 45, 60])
                ChoiceChip(
                  label: Text(seconds == 0 ? "Off" : "${seconds}s"),
                  selected: _settings.turnTimerSeconds == seconds,
                  onSelected: (_) => setState(() => _settings = _settings.copyWith(turnTimerSeconds: seconds)),
                ),
            ],
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text("Season ${_settings.season}"),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(onPressed: () => setState(() => _settings = _settings.copyWith(season: _settings.season - 1)), icon: const Icon(Icons.remove_circle_outline)),
                IconButton(onPressed: () => setState(() => _settings = _settings.copyWith(season: _settings.season + 1)), icon: const Icon(Icons.add_circle_outline)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _runDeal(_deal),
            child: const Text("Deal"),
          ),
          if (widget.testPreview) ...[
            const SizedBox(height: 12),
            const Text("One-card examples", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _runDeal(_dealExample), child: const Text("Lead, next has one card")),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _runDeal(_dealMustPlay), child: const Text("Must play your highest card")),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _runDeal(_dealTwoOnTable), child: const Text("A 2 is on the table")),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _runDeal(_dealCannotBeat), child: const Text("Highest card can't beat")),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _runDeal(_dealNormalSingle), child: const Text("Normal single, rule off")),
          ],
        ],
      ),
    );
  }

  Widget _sweepScreen() {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text("2♠ – everyone passes", textAlign: TextAlign.center, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                const Text("The lead is coming back.", textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                if (_undo != null) ...[
                  const SizedBox(height: 24),
                  OutlinedButton(onPressed: _undoLast, child: const Text("Undo")),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _coverScreen(HandState state) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text("Pass the phone to", style: TextStyle(fontSize: 24)),
                const SizedBox(height: 8),
                Text(_names[state.turn], textAlign: TextAlign.center, style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800)),
                if (_banner == noPlayMessage) ...[
                  const SizedBox(height: 16),
                  const Text("No play – auto pass", textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 24),
                FilledButton(onPressed: _reveal, child: const Text("Show my cards")),
                if (_undo != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _undoLast, child: const Text("Undo")),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _table(HandState state) {
    final seat = state.turn;
    final issue = _selected.isEmpty ? "Select cards to play" : playIssue(state, seat, parseCards(_selected.toList()), _settings);
    final stuck = stuckOnTwos(state, seat, _settings);
    final timer = _secondsLeft == null ? "" : "  ·  ${_secondsLeft}s";
    final piles = _piles(state);
    final current = piles.$1;
    final previous = piles.$2;
    final oneCard = nextPlayerHasOneCard(state, seat);
    final note = stuck ? onlyTwosLeadNote : (oneCard ? oneCardNote(state, seat, _settings) : null);
    final mayPass = passIssue(state, seat, _settings) == null;
    return Scaffold(
      body: TableView(
        bottom: _spot(seat, state),
        left: _spot((seat + 1) % 4, state),
        top: _spot((seat + 2) % 4, state),
        right: _spot((seat + 3) % 4, state),
        hand: [for (final id in _order) parseCard(id)],
        selected: _selected,
        trick: (current?.cards ?? state.trickCards).map(parseCard).toList(),
        trickLabel: current?.label ?? state.trick?.label,
        trickPlayer: state.trickSeat == null ? null : _names[current?.seat ?? state.trickSeat!],
        previousCards: (previous?.cards ?? const <String>[]).map(parseCard).toList(),
        previousLabel: previous?.label,
        previousPlayer: previous == null ? null : _names[previous.seat],
        previousIsLastTrick: previous?.lastTrick ?? false,
        yourTurn: true,
        playToken: _playToken,
        trickOrigin: _trickOrigin,
        dealToken: _dealToken,
        soundOn: _sound,
        onToggleSound: _toggleSound,
        canPlay: issue == null && !_sweeping,
        canPass: mayPass && !_sweeping,
        canUndo: _undo != null && !_sweeping,
        passLabel: stuck ? "Pass lead" : "Pass",
        reason: _reason ?? (issue == null || _selected.isEmpty ? note : issue),
        banner: "$_banner$timer",
        onPlay: _playSelected,
        onPass: _passTurn,
        onUndo: _undoLast,
        onSortRank: () => _sort("rank"),
        onSortSuit: () => _sort("suit"),
        onScores: _scores,
        onToggle: (id) => setState(() {
          if (!_selected.add(id)) _selected.remove(id);
          _reason = null;
        }),
        onReorder: _reorder,
      ),
    );
  }

  SeatSpot _spot(int seat, HandState state) {
    return SeatSpot(
      name: _names[seat],
      cardsLeft: state.hands[seat].length,
      total: state.running[seat],
      turn: state.turn == seat,
      passing: _passing(seat),
      passChip: _passChip(seat),
    );
  }

  Widget _summary(HandState state) {
    final result = _result!;
    final winner = result.winner == null ? "Nobody went out" : "${_names[result.winner!]} wins the hand";
    final roundWinner = roundWinnerName(_names, result.runningTotals, result.roundOver);
    final bonuses = result.bonuses.map((bonus) => "${_names[bonus.seat]} ${bonus.combo} +${bonus.pointsEach}").join("; ");
    return Scaffold(
      appBar: AppBar(title: Text(result.roundOver ? "Round over" : "Hand over"), actions: [
        TextButton(onPressed: _scores, child: const Text("Scores")),
      ]),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                WinnerPulse(text: winner),
                const SizedBox(height: 8),
                Text(_banner, style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 16),
                for (var seat = 0; seat < 4; seat++) ...[
                  Text(
                    "${_names[seat]}: ${result.cardsLeft[seat]} cards, ${result.handPoints[seat]} this hand, total ${result.runningTotals[seat]}",
                    style: TextStyle(fontSize: 18, color: result.runningTotals[seat] >= 50 ? gold : Colors.white),
                  ),
                  LeftoverCards(cards: state.hands[seat]),
                ],
                if (bonuses.isNotEmpty) Text(bonuses, style: const TextStyle(fontSize: 16, color: gold)),
                if (roundWinner != null) ...[
                  const SizedBox(height: 8),
                  Text("Round winner: $roundWinner", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: gold)),
                ],
                if (_deck != null && _commitment != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    commitDeck(parseCards(_deck!.split(","))).commitment == _commitment
                        ? "The revealed deal matches the commitment made at the start."
                        : "The revealed deal does not match.",
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: result.roundOver
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text("You can change the player order before the next round is dealt."),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(() {
                          _state = null;
                          _result = null;
                          _startingRound = true;
                          _cover = false;
                          _selected.clear();
                        }),
                        child: const Text("New round"),
                      ),
                    ],
                  )
                : FilledButton(onPressed: _deal, child: const Text("Deal next hand")),
          ),
        ],
      ),
    );
  }
}

class _UndoSnap {
  final HandState state;
  final List<String> order;
  final List<RecentAction> acts;
  final int seq;
  const _UndoSnap({
    required this.state,
    required this.order,
    required this.acts,
    required this.seq,
  });
}
