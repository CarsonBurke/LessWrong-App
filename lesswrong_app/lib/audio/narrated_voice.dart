import 'dart:async';

import 'package:collection/collection.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/narrated_text.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

/// A post as the site narrates it in one voice.
class NarratedPost {
  NarratedPost({
    required this._narrations,
    required this.script,
    required this.text,
    required this.voiceId,
    required List<NarrationAudio> existing,
  }) : _existing = {for (final audio in existing) audio.partId: audio};

  /// Has the site prepare the narration, if nobody has listened before.
  static Future<NarratedPost> open(
    NarrationsRepository narrations,
    PostDetail detail, {
    required String voiceId,
  }) async {
    final document = ContentParser.parseAsync(detail.html);
    final script = await narrations.prepare(detail.post.id);
    final existing = await narrations.existing(script.id, voiceId);
    return NarratedPost(
      narrations: narrations,
      script: script,
      text: NarratedText(script, await document),
      voiceId: voiceId,
      existing: existing,
    );
  }

  final NarrationsRepository _narrations;
  final NarrationScript script;
  final NarratedText text;
  final String voiceId;
  final Map<String, NarrationAudio> _existing;

  List<NarrationPart> get parts => script.parts;

  /// How long each part takes, as far as that is known.
  Duration lengthOf(NarrationPart part) =>
      _existing[part.id]?.duration ?? part.estimate;

  Duration get duration =>
      parts.fold(Duration.zero, (sum, part) => sum + lengthOf(part));

  bool isMade(NarrationPart part) => _existing.containsKey(part.id);

  /// Gets a part ready. All of it, if there [isTime] for that.
  Future<NarratedSound> load(NarrationPart part, {required bool isTime}) async {
    final audio = _existing[part.id] ??= await _narrations.generate(
      part.id,
      voiceId,
    );
    final timings = await _narrations.timings(audio);
    final uri = isTime
        ? await _narrations.download(audio)
        : await _narrations.locate(audio);
    return NarratedSound(
      audio: audio,
      uri: uri,
      timings: timings,
      cues: text.cuesOf(timings),
    );
  }
}

/// A part of a narration, ready to be heard.
class NarratedSound {
  const NarratedSound({
    required this.audio,
    required this.uri,
    this.timings = const [],
    this.cues = const [],
  });

  final NarrationAudio audio;

  /// On the device or, if somebody was waiting for it, on the web.
  final Uri uri;
  final List<BlockTiming> timings;
  final List<Cue> cues;

  SpokenSentence? sentenceAt(Duration position) =>
      (cues.lastWhereOrNull((cue) => cue.start <= position) ?? cues.firstOrNull)
          ?.sentence;
}

/// Plays the narration LessWrong makes of a post, part by part.
///
/// A part is only asked for when it is about to be heard. What the player has
/// is always a run of parts without gaps, from [_first] up to [_end].
class NarratedVoice extends Voice {
  NarratedVoice(
    this._post, {
    required double speed,
    Duration startAt = Duration.zero,
    SpokenPlace? from,
    AudioPlayer? player,
  }) : _player =
           player ??
           // Focus and interruptions are handled for every voice alike.
           AudioPlayer(
             handleInterruptions: false,
             handleAudioSessionActivation: false,
           ) {
    _subscriptions = [
      _player.playerStateStream.listen((_) => _update(), onError: _onError),
      _player.positionStream.listen((_) => _update(), onError: _onError),
      _player.currentIndexStream.listen(
        (_) => unawaited(_readAhead()),
        onError: _onError,
      ),
      _player.errorStream.listen(_onError),
    ];
    final place = from == null ? null : _post.text.find(from);
    if (place == null) {
      final (part, within) = _partAt(startAt);
      _position = startAt;
      unawaited(_start(speed, part, (_) => within));
    } else {
      _position = _startOf(place.part);
      unawaited(
        _start(
          speed,
          place.part,
          (sound) => NarratedText.timeOf(place, sound.timings),
        ),
      );
    }
    emit(VoiceState(position: _position, duration: _duration));
  }

  /// How far to look ahead, in characters: about a minute and a half, as the
  /// site does, or further where that makes nobody any work.
  static const _ahead = 1500;
  static const _aheadIfMade = 6000;

  static const _retryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 4),
  ];

  final NarratedPost _post;
  final AudioPlayer _player;
  late final List<StreamSubscription<Object?>> _subscriptions;

  final Map<int, NarratedSound> _sounds = {};
  final Map<int, Future<NarratedSound>> _loading = {};
  late final List<Duration> _lengths = _post.parts.map(_post.lengthOf).toList();

  int _first = 0;
  int _end = 0;

  /// Counts the times the player was given something else to play, so that a
  /// slow part does not turn up after another was asked for.
  int _run = 0;
  bool _isWanted = false;
  bool _isReadingAhead = false;
  Duration _position = Duration.zero;
  DateTime? _lastError;

  bool get _hasSound => _end > _first;

  int get _part => _first + (_player.currentIndex ?? 0);

  Duration get _duration => _startOf(_lengths.length);

  Duration _startOf(int part) =>
      _lengths.take(part).fold(Duration.zero, (sum, length) => sum + length);

  (int, Duration) _partAt(Duration position) {
    var rest = position < Duration.zero ? Duration.zero : position;
    for (final (part, length) in _lengths.indexed) {
      if (rest < length || part == _lengths.length - 1) return (part, rest);
      rest -= length;
    }
    return (0, Duration.zero);
  }

  void _update() {
    if (!_hasSound) {
      emit(
        state.copyWith(
          isPlaying: _isWanted,
          isLoading: true,
          position: _position,
          duration: _duration,
        ),
      );
      return;
    }
    final part = _part;
    final player = _player.processingState;
    final isOut = player == ProcessingState.completed;
    if (isOut && _end == _lengths.length) {
      // Or it would start by itself after moving back.
      _isWanted = false;
      if (_player.playing) unawaited(_player.pause());
      emit(
        state.copyWith(
          isPlaying: false,
          isLoading: false,
          isFinished: true,
          position: _duration,
          duration: _duration,
        ),
      );
      return;
    }
    if (isOut) unawaited(_readAhead());
    final within = _player.position;
    _position = _startOf(part) + within;
    emit(
      state.copyWith(
        isPlaying: _isWanted,
        isLoading:
            isOut ||
            player == ProcessingState.loading ||
            player == ProcessingState.buffering,
        isFinished: false,
        position: Duration(seconds: _position.inSeconds),
        duration: _duration,
        sentence: () => _sounds[part]?.sentenceAt(within),
      ),
    );
  }

  /// Gets a part, trying again where that could help.
  Future<NarratedSound> _soundOf(int part, {bool isTime = false}) =>
      _loading[part] ??= _fetch(part, isTime: isTime).then(
        (sound) {
          _lengths[part] = sound.audio.duration;
          return _sounds[part] = sound;
        },
        onError: (Object error, StackTrace stackTrace) {
          unawaited(_loading.remove(part));
          Error.throwWithStackTrace(error, stackTrace);
        },
      );

  Future<NarratedSound> _fetch(int part, {required bool isTime}) async {
    Future<NarratedSound> load() =>
        _post.load(_post.parts[part], isTime: isTime);
    for (final delay in _retryDelays) {
      try {
        return await load();
      } on ApiException catch (error) {
        if (!error.isRetryable) rethrow;
      }
      await Future<void>.delayed(delay);
    }
    return load();
  }

  Future<void> _start(
    double speed,
    int part,
    Duration Function(NarratedSound sound) within,
  ) async {
    await _player.setSpeed(speed);
    await _jump(part, within);
  }

  /// Plays from somewhere the player has nothing of.
  Future<void> _jump(
    int part,
    Duration Function(NarratedSound sound) within,
  ) async {
    final run = ++_run;
    _first = _end = part;
    _update();
    try {
      if (_player.playing) await _player.pause();
      final sound = await _soundOf(part);
      if (run != _run) return;
      await _player.setAudioSources(
        [_source(sound)],
        initialPosition: within(sound),
      );
      if (run != _run) return;
      _end = part + 1;
      _update();
      if (_isWanted) unawaited(_player.play());
      unawaited(_readAhead());
    } on PlayerInterruptedException {
      // Something else was asked for.
    } on Exception catch (error) {
      if (run == _run) fail(error);
    }
  }

  static AudioSource _source(NarratedSound sound) => AudioSource.uri(sound.uri);

  bool get _isWorthwhile {
    if (!_hasSound || _end >= _lengths.length) return false;
    final characters = _post.parts
        .getRange(_part + 1, _end)
        .fold(0, (sum, part) => sum + part.characters);
    return characters <
        (_post.isMade(_post.parts[_end]) ? _aheadIfMade : _ahead);
  }

  Future<void> _readAhead() async {
    if (_isReadingAhead) return;
    _isReadingAhead = true;
    try {
      while (_isWorthwhile) {
        final run = _run;
        final next = _end;
        final sound = await _soundOf(next, isTime: true);
        // Moved elsewhere, where something else comes next.
        if (run != _run) continue;
        await _player.addAudioSource(_source(sound));
        if (run != _run) continue;
        _end = next + 1;
        // Everything before it was over already.
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero, index: next - _first);
        }
        _update();
      }
    } on Exception catch (error) {
      // There may be a minute left to hear. It is tried again at the end.
      if (_player.processingState == ProcessingState.completed) fail(error);
    } finally {
      _isReadingAhead = false;
    }
  }

  /// The connection may only have changed, from Wi-Fi to mobile.
  void _onError(Object error) {
    if (!_hasSound) return fail(error);
    final now = DateTime.now();
    final last = _lastError;
    _lastError = now;
    if (last != null && now.difference(last) < const Duration(seconds: 30)) {
      fail(error);
      return;
    }
    final (part, within) = _partAt(_position);
    // By now it may be on the device, or no longer be.
    unawaited(_loading.remove(part));
    unawaited(_jump(part, (_) => within));
  }

  @override
  Future<void> play() async {
    _isWanted = true;
    _update();
    // The player's own future lasts until playback ends.
    if (_hasSound) unawaited(_player.play());
  }

  @override
  Future<void> pause() async {
    _isWanted = false;
    _update();
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    final (part, within) = _partAt(position);
    _position = position;
    // What is said there is not known until it is heard.
    emit(
      state.copyWith(
        position: position,
        isFinished: false,
        sentence: () => null,
      ),
    );
    if (_hasSound && part >= _first && part < _end) {
      await _player.seek(within, index: part - _first);
      _update();
      unawaited(_readAhead());
    } else {
      await _jump(part, (_) => within);
    }
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> dispose() async {
    _run++;
    _first = _end = 0;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await super.dispose();
  }
}
