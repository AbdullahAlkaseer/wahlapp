import 'dart:async';
import 'package:flutter/foundation.dart';

// Display only: the backend is always authoritative.
class VotingCountdown extends ValueNotifier<int> {
  VotingCountdown() : super(-1);
  final Stopwatch _clock = Stopwatch();
  Timer? _timer;
  int _initial = 0;
  void start(int seconds) {
    _timer?.cancel();
    _initial = seconds.clamp(0, 1200).toInt();
    _clock..reset()..start();
    value = _initial;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final left = (_initial - (_clock.elapsedMilliseconds ~/ 1000)).clamp(0, 1200).toInt();
      if (value != left) value = left;
      if (left == 0) _timer?.cancel();
    });
  }
  void expire() { _timer?.cancel(); _clock.stop(); value = 0; }
  void clear() { _timer?.cancel(); _clock.stop(); value = -1; }
  static String format(int seconds) => '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  @override
  void dispose() { _timer?.cancel(); _clock.stop(); super.dispose(); }
}
