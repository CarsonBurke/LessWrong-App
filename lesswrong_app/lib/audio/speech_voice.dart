import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_tts/flutter_tts.dart';
import 'package:lesswrong_app/audio/speakable.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/voice.dart';

/// Reads a script with the device's own speech engine. This works for every
/// post, offline, and knows which sentence it is at.
class SpeechVoice extends Voice {
  SpeechVoice(this._script, {required this._speed, int startAt = 0})
    : _index = startAt {
    emit(_stateAt(startAt));
    _tts
      ..setStartHandler(_onStart)
      ..setProgressHandler((_, start, _, _) => _onProgress(start))
      ..setCompletionHandler(_onPassageDone)
      ..setErrorHandler(_onError);
  }

  /// An engine that has not made a sound by now never will.
  static const _patience = Duration(seconds: 12);

  final SpeechScript _script;
  final FlutterTts _tts = FlutterTts();
  double _speed;

  /// The sentence being spoken, or to start from.
  int _index;

  /// Offsets of the sentences within the passage given to the engine.
  final List<int> _offsets = [];
  int _passageStart = 0;
  int _passageEnd = 0;

  /// Whether the current passage is what is being heard. An event may still
  /// arrive from one that was cut off.
  bool _hasStarted = false;
  bool _isPrepared = false;
  Timer? _watchdog;

  VoiceState _stateAt(int index) => VoiceState(
    isPlaying: state.isPlaying,
    position: _script.startOf(index),
    duration: _script.duration,
    sentence: _script.sentences[index],
  );

  @override
  Future<void> play() async {
    if (state.isPlaying) return;
    if (state.isFinished) _index = 0;
    emit(_stateAt(_index).copyWith(isPlaying: true, isLoading: true));
    if (!_isPrepared) {
      _isPrepared = true;
      // Posts are in English. A device that speaks it already may have a voice
      // chosen for it, which should be kept.
      if (PlatformDispatcher.instance.locale.languageCode != 'en') {
        await _tts.setLanguage('en-US');
      }
    }
    if (state.isPlaying) await _speak();
  }

  Future<void> _speak() async {
    _passageStart = _index;
    _passageEnd = _script.endOfPassage(_index);
    _offsets.clear();
    final passage = StringBuffer();
    for (final sentence in _script.sentences.getRange(
      _passageStart,
      _passageEnd,
    )) {
      _offsets.add(passage.length);
      passage.write('${speakable(sentence.text)} ');
    }
    _hasStarted = false;
    _watchdog?.cancel();
    _watchdog = Timer(_patience, () => _onError('no response'));
    final start = _passageStart;
    // The plugin calls normal speed 0.5 on every platform.
    await _tts.setSpeechRate(_speed / 2);
    // Paused or sent elsewhere in the meantime.
    if (!state.isPlaying || start != _passageStart) return;
    await _tts.speak('$passage');
  }

  void _onStart() {
    if (!state.isPlaying) return;
    _hasStarted = true;
    _watchdog?.cancel();
    emit(_stateAt(_index));
  }

  void _onProgress(int offset) {
    if (!_hasStarted || !state.isPlaying) return;
    final within = _offsets.lastIndexWhere((start) => start <= offset);
    final index = _passageStart + (within < 0 ? 0 : within);
    if (index == _index) return;
    _index = index;
    emit(_stateAt(index));
  }

  void _onPassageDone() {
    if (!_hasStarted || !state.isPlaying) return;
    if (_passageEnd >= _script.sentences.length) {
      emit(
        state.copyWith(
          isPlaying: false,
          isFinished: true,
          position: _script.duration,
        ),
      );
      return;
    }
    _index = _passageEnd;
    emit(_stateAt(_index));
    unawaited(_speak());
  }

  void _onError(Object? message) {
    if (!state.isPlaying) return;
    _watchdog?.cancel();
    emit(_stateAt(_index).copyWith(isPlaying: false));
    fail(message ?? '');
  }

  @override
  Future<void> pause() async {
    _watchdog?.cancel();
    emit(state.copyWith(isPlaying: false, isLoading: false));
    await _tts.stop();
  }

  @override
  Future<void> seek(Duration position) => _moveTo(_script.indexAt(position));

  Future<void> _moveTo(int index) async {
    _index = index;
    emit(_stateAt(index));
    if (!state.isPlaying) return;
    _hasStarted = false;
    await _tts.stop();
    if (state.isPlaying) await _speak();
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (speed == _speed) return;
    _speed = speed;
    // Engines apply this from the next passage on, so say this sentence again.
    if (state.isPlaying) await _moveTo(_index);
  }

  @override
  Future<void> dispose() async {
    _watchdog?.cancel();
    emit(state.copyWith(isPlaying: false));
    await _tts.stop();
    await super.dispose();
  }
}
