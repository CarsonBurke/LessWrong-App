import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/audio/recorded_voice.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/speech_voice.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/snapshot.dart';
import 'package:lesswrong_app/storage/storage.dart';

/// A place in a post to start listening from.
typedef SpokenPlace = ({int block, int? flow, int offset});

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
    this.isRecording = false,
    this.voice = const VoiceState(),
    this.sleepTimer,
    this.failures = 0,
  });

  /// `null` when nothing is being listened to.
  final PostDetail? detail;

  /// The sequence being listened through, one post after another.
  final String? sequenceId;

  /// Whether this is a recorded narration rather than the device's own voice.
  final bool isRecording;
  final VoiceState voice;
  final double speed;
  final SleepTimer? sleepTimer;

  /// How often no sound could be made. An increase is worth a message.
  final int failures;

  Post? get post => detail?.post;

  bool isAbout(String postId) => detail?.post.id == postId;

  ListeningState copyWith({
    PostDetail? detail,
    bool? isRecording,
    VoiceState? voice,
    double? speed,
    SleepTimer? Function()? sleepTimer,
    int? failures,
  }) => ListeningState(
    detail: detail ?? this.detail,
    sequenceId: sequenceId,
    isRecording: isRecording ?? this.isRecording,
    voice: voice ?? this.voice,
    speed: speed ?? this.speed,
    sleepTimer: sleepTimer == null ? this.sleepTimer : sleepTimer(),
    failures: failures ?? this.failures,
  );

  @override
  List<Object?> get props => [
    detail,
    sequenceId,
    isRecording,
    voice,
    speed,
    sleepTimer,
    failures,
  ];
}

typedef RecordedVoiceFactory = Voice Function(
  Narration narration, {
  required double speed,
  Duration startAt,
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
    required this._readings,
    required this._session,
    required double speed,
    this._createRecorded = RecordedVoice.new,
    this._createSpeech = SpeechVoice.new,
  }) : super(ListeningState(speed: speed));

  static const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

  final PostsRepository _posts;
  final ReadingStore _readings;
  final MediaSession _session;
  final RecordedVoiceFactory _createRecorded;
  final SpeechVoiceFactory _createSpeech;

  Voice? _voice;
  StreamSubscription<VoiceState>? _subscription;
  Timer? _sleep;

  /// Counts what was asked for, so that a slow start gives way to whatever
  /// came after it.
  int _request = 0;

  /// Whether the listener wants sound, which may take a moment to come.
  bool _isWanted = false;
  Duration _savedPosition = Duration.zero;
  int? _savedBlock;

  /// Reads out [detail], from [from] if given.
  ///
  /// A narration is preferred when the post has one, except for starting at a
  /// particular place, since nobody knows where that is in the recording.
  Future<void> start(
    PostDetail detail, {
    String? sequenceId,
    SpokenPlace? from,
  }) async {
    final request = ++_request;
    _isWanted = true;
    await _silence();
    if (request != _request) return;
    final narration = detail.post.narration;
    final isRecording = narration != null && from == null;
    emit(
      ListeningState(
        detail: detail,
        sequenceId: sequenceId,
        isRecording: isRecording,
        speed: state.speed,
        sleepTimer: state.sleepTimer,
        failures: state.failures,
        voice: VoiceState(
          isPlaying: true,
          isLoading: true,
          duration: narration?.duration ?? Duration.zero,
        ),
      ),
    );
    if (isRecording) {
      final reading = await _readings.read(detail.post.id);
      if (request != _request) return;
      await _begin(
        _createRecorded(
          narration,
          speed: state.speed,
          startAt: reading?.listenedTo ?? Duration.zero,
        ),
        request,
      );
    } else {
      await _beginSpeech(
        detail,
        request,
        (script) => from == null
            ? 0
            : script.indexFrom(
                block: from.block,
                flow: from.flow,
                offset: from.offset,
              ),
      );
    }
  }

  Future<void> _beginSpeech(
    PostDetail detail,
    int request,
    int Function(SpeechScript script) startAt,
  ) async {
    final document = await ContentParser.parseAsync(detail.html);
    if (request != _request) return;
    final author = detail.post.author?.displayName;
    final script = SpeechScript.of(
      document,
      title: [detail.post.title, ?author].join('. '),
    );
    await _begin(
      _createSpeech(script, speed: state.speed, startAt: startAt(script)),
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
    if (post == null) return;
    final voice = state.voice;
    if (state.isRecording) {
      final moved = (voice.position - _savedPosition).abs();
      final isWorthwhile =
          isFinal || voice.isFinished || moved >= const Duration(seconds: 10);
      if (!isWorthwhile) return;
      _savedPosition = voice.position;
      unawaited(
        _readings.saveListenedTo(
          post.id,
          voice.isFinished ? Duration.zero : voice.position,
        ),
      );
      return;
    }
    final sentence = voice.sentence;
    if (sentence?.flow == null || sentence!.block == _savedBlock) return;
    _savedBlock = sentence.block;
    unawaited(
      _readings.savePosition(
        post.id,
        ReadingPosition(
          block: sentence.block,
          fraction: _fraction,
        ),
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
    // Without a connection there is no recording, but there is still a voice.
    if (state.isRecording) {
      final wasWanted = _isWanted;
      emit(state.copyWith(voice: state.voice.copyWith(isPlaying: wasWanted)));
      await switchVoice();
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

  /// Changes between the narration and the device's voice, at about the same
  /// place.
  Future<void> switchVoice() async {
    final detail = state.detail;
    final narration = detail?.post.narration;
    if (detail == null || narration == null) return;
    final request = ++_request;
    final fraction = _fraction;
    _isWanted = state.voice.isPlaying;
    final toRecording = !state.isRecording;
    await _silence();
    if (request != _request) return;
    emit(state.copyWith(isRecording: toRecording));
    if (toRecording) {
      await _begin(
        _createRecorded(
          narration,
          speed: state.speed,
          startAt: narration.duration * fraction,
        ),
        request,
      );
    } else {
      await _beginSpeech(
        detail,
        request,
        (script) => script.indexAt(script.duration * fraction),
      );
    }
  }

  Future<void> toggle() => state.voice.isPlaying ? pause() : play();

  @override
  Future<void> play() async {
    final voice = _voice;
    if (voice == null || state.voice.isPlaying) return;
    _isWanted = true;
    if (state.voice.isFinished) await voice.seek(Duration.zero);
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

  /// Moves a device voice to a place in the post.
  Future<void> readFrom(SpokenPlace place) async {
    if (state.detail case final detail?) {
      await start(detail, sequenceId: state.sequenceId, from: place);
    }
  }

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
    final silence = _silence();
    emit(ListeningState(speed: state.speed, failures: state.failures));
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
    await _silence();
    await super.close();
  }
}
