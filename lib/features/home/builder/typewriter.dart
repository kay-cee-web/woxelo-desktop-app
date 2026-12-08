import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/i18n/i18n.dart';

/// useTypewriter.js: types each phrase out at 100 ms a character, holds it
/// 2 s, deletes at 50 ms a character, then moves to the next phrase.
class Typewriter extends ValueNotifier<String> {
  Typewriter(List<String> phrases) : _phrases = phrases, super('') {
    _schedule();
  }

  static const _type = Duration(milliseconds: 100);
  static const _delete = Duration(milliseconds: 50);
  static const _hold = Duration(seconds: 2);

  List<String> _phrases;
  int _phrase = 0;
  int _char = 0;
  bool _deleting = false;
  Timer? _timer;

  /// Restart on a new list (a mode switch).
  set phrases(List<String> next) {
    if (listEquals(next, _phrases)) return;
    _phrases = next;
    _phrase = 0;
    _char = 0;
    _deleting = false;
    value = '';
    _schedule();
  }

  void _schedule([Duration? delay]) {
    _timer?.cancel();
    _timer = Timer(delay ?? (_deleting ? _delete : _type), _tick);
  }

  void _tick() {
    if (_phrases.isEmpty) return;
    // The phrases are /*tr*/-marked English; shown in the current language.
    final phrase = _phrases[_phrase % _phrases.length].tr;
    if (_char > phrase.length) _char = phrase.length; // the language changed mid-phrase
    if (!_deleting && _char < phrase.length) {
      _char++;
      value = phrase.substring(0, _char);
      _schedule();
    } else if (!_deleting) {
      _deleting = true;
      _schedule(_hold);
    } else if (_char > 0) {
      _char--;
      value = phrase.substring(0, _char);
      _schedule();
    } else {
      _deleting = false;
      _phrase = (_phrase + 1) % _phrases.length;
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
