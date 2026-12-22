import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/audio/narrated_voice.dart';
import 'package:lesswrong_app/audio/recorded_voice.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/speech_voice.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/snapshot.dart';
import 'package:lesswrong_app/storage/storage.dart';

/// Who reads a post aloud.
enum VoiceSource {
  /// Somebody who recorded it for the site.
  recording,

  /// One of the site's own voices.
  narration,

  /// The speech engine of this device, which needs no connection.
  device,
}

/// When to fall silent without being told.
sealed class SleepTimer extends Equatable {
  const SleepTimer();

  @override
  List<Object?> get props => [];
}

final class SleepAt extends SleepTimer {
  const SleepAt(this.time);

  final DateTime time;

  @override
  List<Object?> get props => [time];
}

final class SleepAtEndOfPost extends SleepTimer {
  const SleepAtEndOfPost();
}

/// The post being listened to.
class ListeningState extends Equatable {
  const ListeningState({
    required this.speed,
    this.detail,
    this.sequenceId,
    this.preferredVoice,
    this.voices = const [],
    this.source = VoiceSource.device,
    this.voiceId,
    this.isFallback = false,
    this.voice = const VoiceState(),
    this.sleepTimer,
    this.failures = 0,
  });

  /// `null` when nothing is being listened to.
  final PostDetail? detail;

  /// The sequence being listened through, one post after another.
  final String? sequenceId;

  /// What stands for the device's own voice in [preferredVoice].
  static const deviceVoice = 'device';

  /// The voice the listener wants for posts nobody has recorded:
  /// [deviceVoice], or the id of one of the site's. `null` if they never chose.
  final String? preferredVoice;

  /// The site's voices, once they are known.
  final List<NarrationVoice> voices;

  final VoiceSource source;

  /// Which of the site's voices is reading, for [VoiceSource.narration].
  final String? voiceId;

  /// Whether the device had to step in because the site's narration could not
  /// be had.
  final bool isFallback;
  final VoiceState voice;
  final double speed;
  final SleepTimer? sleepTimer;

  /// How often no sound could be made. An increase is worth a message.
  final int failures;

  Post? get post => detail?.post;

  bool isAbout(String postId) => detail?.post.id == postId;

  ListeningState copyWith({
    PostDetail? detail,
    String? preferredVoice,
    List<NarrationVoice>? voices,
    VoiceSource? source,
    String? voiceId,
    bool? isFallback,
    VoiceState? voice,
    double? speed,
    SleepTimer? Function()? sleepTimer,
    int? failures,
  }) => ListeningState(
    detail: detail ?? this.detail,
    sequenceId: sequenceId,
    preferredVoice: preferredVoice ?? this.preferredVoice,
    voices: voices ?? this.voices,
    source: source ?? this.source,
    voiceId: voiceId ?? this.voiceId,
    isFallback: isFallback ?? this.isFallback,
    voice: voice ?? this.voice,
    speed: speed ?? this.speed,
    sleepTimer: sleepTimer == null ? this.sleepTimer : sleepTimer(),
    failures: failures ?? this.failures,
  );

  @override
  List<Object?> get props => [
    detail,
    sequenceId,
    preferredVoice,
    voices,
    source,
    voiceId,
    isFallback,
    voice,
    speed,
    sleepTimer,
    failures,
  ];
}

/// Where to begin: at a place in the post if it is known, or else at a time,
/// given how long all of it takes.
typedef _Beginning = ({
  SpokenPlace? place,
  Duration Function(Duration duration) position,
});

typedef RecordedVoiceFactory = Voice Function(
  Narration narration, {
  required double speed,
  Duration startAt,
});
typedef NarratedVoiceFactory = Voice Function(
  NarratedPost post, {
  required double speed,
  Duration startAt,
  SpokenPlace? from,
});
typedef SpeechVoiceFactory = Voice Function(
  SpeechScript script, {
  required double speed,
  int startAt,
});

/// Reads posts aloud, on whatever page the reader is and with the screen off.
class ListeningCubit extends Cubit<ListeningState> implements MediaControls {
  ListeningCubit({
    required this._posts,
    required this._narrations,
    required this._readings,
    required this._session,
    required double speed,
    String? preferredVoice,
    this._firstReturn = const Duration(minutes: 1),
    this._createRecorded = RecordedVoice.new,
    this._createNarrated = NarratedVoice.new,
    this._createSpeech = SpeechVoice.new,
  }) : super(ListeningState(speed: speed, preferredVoice: preferredVoice));

  static const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

  final PostsRepository _posts;
  final NarrationsRepository _narrations;
  final ReadingStore _readings;
  final MediaSession _session;
  final RecordedVoiceFactory _createRecorded;
  final NarratedVoiceFactory _createNarrated;
  final SpeechVoiceFactory _createSpeech;

  Voice? _voice;
  StreamSubscription<VoiceState>? _subscription;
  Timer? _sleep;

  /// When to see whether what the device stepped in for can go on again.
  Timer? _return;
  VoiceSource _returnTo = VoiceSource.narration;
  final Duration _firstReturn;
  late Duration _returnDelay = _firstReturn;

  /// Counts what was asked for, so that a slow start gives way to whatever
  /// came after it.
  int _request = 0;

  /// Whether the listener wants sound, which may take a moment to come.
  bool _isWanted = false;
  Duration _savedPosition = Duration.zero;
  int? _savedBlock;

  /// Reads out [detail], from [from] if given and otherwise from where it was
  /// last listened to.
  ///
  /// A recording is preferred when the post has one, except for starting at a
  /// particular place, since nobody knows where that is in it.
  Future<void> start(
    PostDetail detail, {
    String? sequenceId,
    SpokenPlace? from,
  }) async {
    final request = ++_request;
    _isWanted = true;
    _returnDelay = _firstReturn;
    await _silence();
    if (request != _request) return;
    final recording = detail.post.narration;
    emit(
      ListeningState(
        detail: detail,
        sequenceId: sequenceId,
        preferredVoice: state.preferredVoice,
        voices: state.voices,
        speed: state.speed,
        sleepTimer: state.sleepTimer,
        failures: state.failures,
        voice: VoiceState(
          isPlaying: true,
          isLoading: true,
          duration: recording?.duration ?? Duration.zero,
        ),
      ),
    );
    final reading = from == null ? await _readings.read(detail.post.id) : null;
    if (request != _request) return;
    await _beginFrom(
      _preferredSource(detail, isAnywhere: from == null),
      (
        place: from,
        position: (duration) {
          final listenedTo = reading?.listenedTo ?? Duration.zero;
          // Another voice may have taken longer to get there than this one
          // takes for all of it.
          final latest = duration - _ending;
          return listenedTo < duration || latest <= Duration.zero
              ? listenedTo
              : latest;
        },
      ),
      request,
    );
  }

  /// What is worth hearing again rather than skipping it.
  static const _ending = Duration(seconds: 30);

  VoiceSource _preferredSource(PostDetail detail, {required bool isAnywhere}) =>
      isAnywhere && detail.post.narration != null
      ? VoiceSource.recording
      : state.preferredVoice == ListeningState.deviceVoice
      ? VoiceSource.device
      : VoiceSource.narration;

  /// Has the post read by [source], or by the device if the site cannot.
  Future<void> _beginFrom(
    VoiceSource source,
    _Beginning beginning,
    int request, {
    bool isFallback = false,
  }) async {
    final detail = state.detail!;
    emit(state.copyWith(source: source, isFallback: isFallback));
    switch (source) {
      case VoiceSource.recording:
        final narration = detail.post.narration!;
        await _begin(
          _createRecorded(
            narration,
            speed: state.speed,
            startAt: beginning.position(narration.duration),
          ),
          request,
        );
      case VoiceSource.narration:
        final NarratedPost post;
        try {
          post = await _openNarration(detail);
        } on ApiException catch (error) {
          if (request != _request) return;
          await _beginFrom(
            VoiceSource.device,
            beginning,
            request,
            isFallback: true,
          );
          if (error.isRetryable) _returnLater(source);
          return;
        }
        if (request != _request) return;
        emit(state.copyWith(voiceId: post.voiceId));
        await _begin(
          _createNarrated(
            post,
            speed: state.speed,
            startAt: beginning.position(post.duration),
            from: beginning.place,
          ),
          request,
        );
      case VoiceSource.device:
        await _beginSpeech(detail, beginning, request);
    }
  }

  Future<NarratedPost> _openNarration(PostDetail detail) async {
    final voices = await _loadVoices();
    final preferred = state.preferredVoice;
    final isOffered =
        preferred == NarrationVoice.authorId ||
        voices.any((voice) => voice.id == preferred);
    final voiceId = isOffered ? preferred : voices.firstOrNull?.id;
    if (voiceId == null) throw const NotFoundException();
    return NarratedPost.open(_narrations, detail, voiceId: voiceId);
  }

  Future<List<NarrationVoice>> _loadVoices() async {
    final voices = await _narrations.voices();
    if (!isClosed) emit(state.copyWith(voices: voices));
    return voices;
  }

  /// Finds out which voices there are to choose from.
  Future<void> refreshVoices() async {
    try {
      await _loadVoices();
    } on ApiException {
      // The ones known already will do.
    }
  }

  Future<void> _beginSpeech(
    PostDetail detail,
    _Beginning beginning,
    int request,
  ) async {
    final document = await ContentParser.parseAsync(detail.html);
    if (request != _request) return;
    final author = detail.post.author?.displayName;
    final script = SpeechScript.of(
      document,
      title: [detail.post.title, ?author].join('. '),
    );
    await _begin(
      _createSpeech(
        script,
        speed: state.speed,
        startAt: switch (beginning.place) {
          final place? => script.indexFrom(place),
          null => script.indexAt(beginning.position(script.duration)),
        },
      ),
      request,
    );
  }

  Future<void> _begin(Voice voice, int request) async {
    _voice = voice;
    _savedPosition = voice.state.position;
    _savedBlock = null;
    _subscription = voice.states.listen(
      _onVoice,
      onError: (Object _) => _onFailure(),
    );
    emit(
      state.copyWith(
        voice: voice.state.copyWith(
          isPlaying: _isWanted,
          isLoading: _isWanted,
        ),
      ),
    );
    if (_isWanted) await _play(voice, request);
  }

  Future<void> _play(Voice voice, int request) async {
    final isActive = await _session.activate(this);
    if (request != _request || _voice != voice) return;
    if (!_isWanted) return;
    if (isActive) {
      await voice.play();
    } else {
      emit(
        state.copyWith(
          voice: voice.state.copyWith(isPlaying: false, isLoading: false),
        ),
      );
    }
  }

  void _onVoice(VoiceState voice) {
    // Between two posts this still counts as playing. The system would not
    // let the app go on in the background if it were to stop.
    final isGoingOn =
        voice.isFinished &&
        state.sequenceId != null &&
        state.detail?.next != null &&
        state.sleepTimer is! SleepAtEndOfPost;
    emit(
      state.copyWith(
        voice: isGoingOn
            ? voice.copyWith(isPlaying: true, isLoading: true)
            : voice,
      ),
    );
    _show();
    _remember();
    if (voice.isFinished) unawaited(_onFinished());
  }

  void _show() {
    final post = state.post;
    if (post == null) return;
    _session.show(
      (
        id: post.id,
        title: post.title,
        author: post.author?.displayName ?? '',
        imageUrl: post.imageUrl,
        duration: state.voice.duration,
      ),
      isPlaying: state.voice.isPlaying,
      isLoading: state.voice.isLoading,
      position: state.voice.position,
      speed: state.speed,
    );
  }

  /// Keeps the place, so that reading or listening can pick up from here.
  void _remember({bool isFinal = false}) {
    final post = state.post;
    // Before there is a voice, there is no place to speak of.
    if (post == null || _voice == null) return;
    final voice = state.voice;
    final moved = (voice.position - _savedPosition).abs();
    if (isFinal || voice.isFinished || moved >= const Duration(seconds: 10)) {
      _savedPosition = voice.position;
      unawaited(
        _readings.saveListenedTo(
          post.id,
          voice.isFinished ? Duration.zero : voice.position,
        ),
      );
    }
    final sentence = voice.sentence;
    if (sentence?.flow == null || sentence!.block == _savedBlock) return;
    _savedBlock = sentence.block;
    unawaited(
      _readings.savePosition(
        post.id,
        ReadingPosition(block: sentence.block, fraction: _fraction),
      ),
    );
  }

  double get _fraction {
    final total = state.voice.duration.inMilliseconds;
    return total == 0
        ? 0
        : (state.voice.position.inMilliseconds / total).clamp(0, 1);
  }

  Future<void> _onFinished() async {
    if (state.sleepTimer is SleepAtEndOfPost) {
      setSleepTimer(null);
      return;
    }
    if (state.sequenceId != null) await playNext();
  }

  /// How long to be silent for the sake of knowing what comes after a post.
  static const _patience = Duration(seconds: 5);

  /// The next post, knowing what comes after it. Settles for not knowing when
  /// there is no connection, or a bad one.
  Future<PostDetail> _fetchNext(String id, String? sequenceId) {
    final result = Completer<PostDetail>();
    PostDetail? stored;
    Timer? patience;
    late final StreamSubscription<Snapshot<PostDetail>> subscription;

    void settle([Object error = const NotFoundException()]) {
      if (result.isCompleted) return;
      patience?.cancel();
      // Not awaited: that would wait for the request under way.
      unawaited(subscription.cancel());
      if (stored case final detail? when error is ApiException) {
        result.complete(detail);
      } else {
        result.completeError(error);
      }
    }

    subscription = _posts
        .watchPost(id, sequenceId: sequenceId)
        .listen(
          (snapshot) {
            final detail = stored = snapshot.data;
            if (snapshot.isFresh || detail.sequence?.id == sequenceId) {
              settle();
            } else {
              patience = Timer(_patience, settle);
            }
          },
          onError: settle,
          onDone: settle,
        );
    return result.future;
  }

  /// Goes on to the next post of the sequence.
  Future<void> playNext() async {
    final next = state.detail?.next;
    final sequenceId = state.sequenceId;
    if (next == null) return;
    final request = ++_request;
    try {
      final detail = await _fetchNext(next.id, sequenceId);
      if (request != _request) return;
      await _readings.open(detail.post);
      if (request != _request) return;
      await start(detail, sequenceId: sequenceId);
    } on ApiException {
      if (request != _request) return;
      emit(
        state.copyWith(
          failures: state.failures + 1,
          voice: _voice?.state ?? state.voice,
        ),
      );
      _show();
    }
  }

  Future<void> _onFailure() async {
    // Without a connection there is still the device's own voice.
    final source = state.source;
    if (source != VoiceSource.device) {
      await _switchTo(VoiceSource.device, isFallback: true);
      _returnLater(source);
      return;
    }
    emit(
      state.copyWith(
        failures: state.failures + 1,
        voice: state.voice.copyWith(isPlaying: false, isLoading: false),
      ),
    );
    _show();
  }

  /// Hands back to [source] once the site can be reached, trying less and less
  /// often in case that is not what the trouble was.
  void _returnLater(VoiceSource source) {
    _returnTo = source;
    _return?.cancel();
    _return = Timer(_returnDelay, () => unawaited(_tryReturn()));
  }

  Future<void> _tryReturn() async {
    final post = state.post;
    final request = _request;
    if (post == null || !state.isFallback || !state.voice.isPlaying) return;
    _returnDelay *= 2;
    final source = _returnTo;
    try {
      if (source == VoiceSource.recording) {
        // It only has to be reached.
        await _posts.watchPost(post.id).last;
      } else {
        await _narrations.prepare(post.id);
      }
    } on ApiException catch (error) {
      if (request == _request && error.isRetryable) _returnLater(source);
      return;
    }
    if (request == _request && state.isFallback && state.voice.isPlaying) {
      await _switchTo(source);
    }
  }

  /// Has somebody else go on reading, and later posts too unless it is about
  /// the recording of this one.
  Future<void> chooseVoice(VoiceSource source, {String? voiceId}) async {
    if (source != VoiceSource.recording) {
      emit(
        state.copyWith(
          preferredVoice: source == VoiceSource.device
              ? ListeningState.deviceVoice
              : voiceId,
        ),
      );
    }
    final isSame =
        source == state.source &&
        (source != VoiceSource.narration || voiceId == state.voiceId);
    if (state.detail == null) return;
    if (!isSame) return _switchTo(source, voiceId: voiceId);
    // Now it is reading by choice.
    _return?.cancel();
    if (state.isFallback) emit(state.copyWith(isFallback: false));
  }

  /// Goes on in another voice at the same place, or about the same if only
  /// the time is known.
  Future<void> _switchTo(
    VoiceSource source, {
    String? voiceId,
    bool isFallback = false,
  }) async {
    final request = ++_request;
    _return?.cancel();
    final fraction = _fraction;
    final place = state.voice.sentence?.place;
    _isWanted = state.voice.isPlaying;
    // Said right away, so that choosing again is measured against this.
    emit(
      state.copyWith(
        source: source,
        voiceId: voiceId,
        isFallback: isFallback,
        voice: state.voice.copyWith(isLoading: _isWanted),
      ),
    );
    await _silence();
    if (request != _request) return;
    await _beginFrom(
      source,
      (place: place, position: (duration) => duration * fraction),
      request,
      isFallback: isFallback,
    );
  }

  Future<void> toggle() => state.voice.isPlaying ? pause() : play();

  @override
  Future<void> play() async {
    final voice = _voice;
    if (state.voice.isPlaying) return;
    _isWanted = true;
    if (voice == null) {
      // It is still being prepared, and starts once it is there.
      if (state.detail != null) {
        emit(
          state.copyWith(
            voice: state.voice.copyWith(isPlaying: true, isLoading: true),
          ),
        );
      }
      return;
    }
    if (state.voice.isFinished) await voice.seek(Duration.zero);
    if (state.isFallback) _returnLater(_returnTo);
    await _play(voice, _request);
  }

  @override
  Future<void> pause() async {
    _isWanted = false;
    // Not on to the next post, either.
    if (state.voice.isFinished) _request++;
    // Said here too, as a voice that has yet to start has nothing to report.
    emit(
      state.copyWith(
        voice: state.voice.copyWith(isPlaying: false, isLoading: false),
      ),
    );
    _show();
    await _voice?.pause();
    _remember(isFinal: true);
  }

  @override
  Future<void> seek(Duration position) async {
    final duration = state.voice.duration;
    await _voice?.seek(
      position < Duration.zero
          ? Duration.zero
          : position > duration
          ? duration
          : position,
    );
  }

  @override
  Future<void> skip(Duration amount) => seek(state.voice.position + amount);

  @override
  Future<void> setSpeed(double speed) async {
    emit(state.copyWith(speed: speed));
    await _voice?.setSpeed(speed);
    _show();
  }

  void setSleepTimer(SleepTimer? timer) {
    _sleep?.cancel();
    emit(state.copyWith(sleepTimer: () => timer));
    if (timer is SleepAt) {
      _sleep = Timer(timer.time.difference(DateTime.now()), () {
        unawaited(pause());
        emit(state.copyWith(sleepTimer: () => null));
      });
    }
  }

  /// Stops listening altogether.
  @override
  Future<void> dismiss() async {
    _request++;
    _sleep?.cancel();
    _return?.cancel();
    final silence = _silence();
    emit(
      ListeningState(
        speed: state.speed,
        preferredVoice: state.preferredVoice,
        voices: state.voices,
        failures: state.failures,
      ),
    );
    await silence;
    await _session.deactivate();
  }

  Future<void> _silence() async {
    final voice = _voice;
    if (voice == null) return;
    _remember(isFinal: true);
    unawaited(_subscription?.cancel());
    _voice = null;
    _subscription = null;
    await voice.dispose();
  }

  @override
  Future<void> close() async {
    _request++;
    _sleep?.cancel();
    _return?.cancel();
    await _silence();
    await super.close();
  }
}
