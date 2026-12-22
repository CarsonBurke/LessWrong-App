import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/audio/speech_script.dart';

/// What a [Voice] is doing.
class VoiceState extends Equatable {
  const VoiceState({
    this.isPlaying = false,
    this.isLoading = false,
    this.isFinished = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.sentence,
  });

  final bool isPlaying;
  final bool isLoading;
  final bool isFinished;

  /// At normal speed.
  final Duration position;
  final Duration duration;

  /// What is being said, if known.
  final SpokenSentence? sentence;

  VoiceState copyWith({
    bool? isPlaying,
    bool? isLoading,
    bool? isFinished,
    Duration? position,
    Duration? duration,
    SpokenSentence? Function()? sentence,
  }) => VoiceState(
    isPlaying: isPlaying ?? this.isPlaying,
    isLoading: isLoading ?? this.isLoading,
    isFinished: isFinished ?? this.isFinished,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    sentence: sentence == null ? this.sentence : sentence(),
  );

  @override
  List<Object?> get props => [
    isPlaying,
    isLoading,
    isFinished,
    position,
    duration,
    sentence,
  ];
}

/// Thrown into [Voice.states] when nothing can be heard.
class VoiceException implements Exception {
  const VoiceException([this.message = '']);

  final String message;

  @override
  String toString() => 'VoiceException: $message';
}

/// Reads one post aloud, from a recording or by synthesis.
abstract class Voice {
  final _states = StreamController<VoiceState>.broadcast();
  VoiceState _state = const VoiceState();

  VoiceState get state => _state;

  /// Changes to [state], and a [VoiceException] when playback breaks down.
  Stream<VoiceState> get states => _states.stream;

  void emit(VoiceState state) {
    if (state == _state || _states.isClosed) return;
    _state = state;
    _states.add(state);
  }

  void fail(Object error) {
    if (!_states.isClosed) _states.addError(VoiceException('$error'));
  }

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);

  Future<void> dispose() => _states.close();
}
