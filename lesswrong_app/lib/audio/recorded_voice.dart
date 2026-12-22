import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/models/post.dart';

/// Plays the narration LessWrong publishes with many posts.
class RecordedVoice extends Voice {
  RecordedVoice(
    this._narration, {
    required double speed,
    Duration startAt = Duration.zero,
  }) {
    emit(VoiceState(position: startAt, duration: _narration.duration));
    _subscriptions = [
      _player.playerStateStream.listen(
        (player) => emit(
          state.copyWith(
            isPlaying:
                player.playing &&
                player.processingState != ProcessingState.completed,
            isLoading:
                player.processingState == ProcessingState.loading ||
                player.processingState == ProcessingState.buffering,
            isFinished: player.processingState == ProcessingState.completed,
          ),
        ),
        onError: fail,
      ),
      _player.positionStream.listen((position) {
        // Reported as zero until the recording has loaded.
        if (_player.processingState == ProcessingState.ready) {
          emit(
            state.copyWith(position: Duration(seconds: position.inSeconds)),
          );
        }
      }, onError: fail),
      _player.durationStream.listen((duration) {
        if (duration != null) emit(state.copyWith(duration: duration));
      }, onError: fail),
      _player.errorStream.listen(fail),
    ];
    unawaited(_load(startAt, speed));
  }

  final Narration _narration;

  /// Focus and interruptions are handled for every voice alike elsewhere.
  final AudioPlayer _player = AudioPlayer(
    handleInterruptions: false,
    handleAudioSessionActivation: false,
  );
  late final List<StreamSubscription<Object?>> _subscriptions;

  Future<void> _load(Duration startAt, double speed) async {
    try {
      await _player.setSpeed(speed);
      await _player.setAudioSource(
        AudioSource.uri(Uri.parse(_narration.audioUrl)),
        initialPosition: startAt,
      );
    } on Exception catch (error) {
      if (error is! PlayerInterruptedException) fail(error);
    }
  }

  // The player's own future lasts until playback ends.
  @override
  Future<void> play() async => unawaited(_player.play());

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) async {
    emit(state.copyWith(position: position, isFinished: false));
    await _player.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await super.dispose();
  }
}
