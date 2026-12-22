import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:lesswrong_app/l10n/l10n.dart';

/// What the system can ask for: from the lock screen, a headset, a watch or a
/// car.
abstract interface class MediaControls {
  Future<void> play();
  Future<void> pause();
  Future<void> dismiss();
  Future<void> seek(Duration position);
  Future<void> skip(Duration amount);
  Future<void> setSpeed(double speed);
}

/// What the system shows about the post being listened to.
typedef NowPlaying = ({
  String id,
  String title,
  String author,
  String? imageUrl,
  Duration duration,
});

/// The app's place in the system's media controls, and its turn at the
/// speaker.
class MediaSession {
  static const skipBack = Duration(seconds: 15);
  static const skipForward = Duration(seconds: 30);

  _Handler? _handler;
  Future<void>? _starting;
  AudioSession? _audio;
  bool _shouldResume = false;

  /// Takes over the speaker. Returns `false` if the system says no, as it does
  /// during a phone call.
  Future<bool> activate(MediaControls controls) async {
    await (_starting ??= _start());
    _handler!.controls = controls;
    return _audio!.setActive(true);
  }

  /// The system wants names before there is a widget to ask for them.
  static AppLocalizations get _l10n => lookupAppLocalizations(
    basicLocaleListResolution(
      PlatformDispatcher.instance.locales,
      AppLocalizations.supportedLocales,
    ),
  );

  // Only once somebody listens: most sessions with the app are silent.
  Future<void> _start() async {
    _handler = await AudioService.init(
      builder: _Handler.new,
      config: AudioServiceConfig(
        androidNotificationChannelId: 'listening',
        androidNotificationChannelName: _l10n.listen,
        androidNotificationIcon: 'drawable/ic_notification',
        androidNotificationOngoing: true,
        rewindInterval: skipBack,
        fastForwardInterval: skipForward,
      ),
    );
    final audio = _audio = await AudioSession.instance;
    await audio.configure(const AudioSessionConfiguration.speech());
    audio.interruptionEventStream.listen(_onInterruption);
    // Headphones were pulled out.
    audio.becomingNoisyEventStream.listen((_) => _handler!.pause());
  }

  void _onInterruption(AudioInterruptionEvent event) {
    final handler = _handler!;
    if (event.begin) {
      _shouldResume =
          handler.playbackState.value.playing &&
          event.type != AudioInterruptionType.unknown;
      unawaited(handler.pause());
    } else if (_shouldResume) {
      _shouldResume = false;
      unawaited(handler.play());
    }
  }

  void show(
    NowPlaying post, {
    required bool isPlaying,
    required bool isLoading,
    required Duration position,
    required double speed,
  }) {
    final handler = _handler;
    if (handler == null) return;
    final item = MediaItem(
      id: post.id,
      title: post.title,
      artist: post.author,
      duration: post.duration,
      artUri: post.imageUrl == null ? null : Uri.tryParse(post.imageUrl!),
    );
    final shown = handler.mediaItem.value;
    if (shown != item || shown?.duration != item.duration) {
      handler.mediaItem.add(item);
    }

    // The system counts along by itself, so only tell it what it cannot know.
    final last = handler.playbackState.value;
    final drift = (last.position - position).abs();
    if (last.playing == isPlaying &&
        last.speed == speed &&
        (last.processingState == AudioProcessingState.loading) == isLoading &&
        last.processingState != AudioProcessingState.idle &&
        drift < const Duration(seconds: 2)) {
      return;
    }
    handler.playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.rewind,
          if (isPlaying) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {MediaAction.seek, MediaAction.setSpeed},
        processingState: isLoading
            ? AudioProcessingState.loading
            : AudioProcessingState.ready,
        playing: isPlaying,
        updatePosition: position,
        speed: speed,
      ),
    );
  }

  /// Gives the speaker back and takes the controls down.
  Future<void> deactivate() async {
    _shouldResume = false;
    _handler?.playbackState.add(PlaybackState());
    await _audio?.setActive(false);
  }
}

class _Handler extends BaseAudioHandler {
  MediaControls? controls;

  @override
  Future<void> play() async => controls?.play();

  @override
  Future<void> pause() async => controls?.pause();

  @override
  Future<void> stop() async => controls?.dismiss();

  @override
  Future<void> seek(Duration position) async => controls?.seek(position);

  @override
  Future<void> rewind() async => controls?.skip(-MediaSession.skipBack);

  @override
  Future<void> fastForward() async => controls?.skip(MediaSession.skipForward);

  // What the buttons of a headset send.
  @override
  Future<void> skipToNext() => fastForward();

  @override
  Future<void> skipToPrevious() => rewind();

  @override
  Future<void> setSpeed(double speed) async => controls?.setSpeed(speed);

  /// Swiping the app away while paused means being done with it.
  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.value.playing) await stop();
  }
}
