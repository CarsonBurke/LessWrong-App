import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/cubit/listening_cubit.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:mocktail/mocktail.dart';

class _MockPosts extends Mock implements PostsRepository {}

class _MockReadings extends Mock implements ReadingStore {}

class _FakeSession extends Fake implements MediaSession {
  bool isFree = true;
  bool isActive = false;
  bool? isShownPlaying;

  @override
  Future<bool> activate(MediaControls controls) async => isActive = isFree;

  @override
  Future<void> deactivate() async => isActive = false;

  @override
  void show(
    NowPlaying post, {
    required bool isPlaying,
    required bool isLoading,
    required Duration position,
    required double speed,
  }) => isShownPlaying = isPlaying;
}

/// Does what it is told, and moves only when told to.
class _FakeVoice extends Voice {
  _FakeVoice({
    required Duration duration,
    required Duration position,
    this.script,
  }) {
    emit(VoiceState(duration: duration, position: position));
  }

  final SpeechScript? script;
  bool isDisposed = false;
  double? speed;

  @override
  Future<void> play() async => emit(state.copyWith(isPlaying: true));

  @override
  Future<void> pause() async => emit(state.copyWith(isPlaying: false));

  @override
  Future<void> seek(Duration position) async =>
      emit(state.copyWith(position: position, isFinished: false));

  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;

  void finish() => emit(
    state.copyWith(
      isPlaying: false,
      isFinished: true,
      position: state.duration,
    ),
  );

  @override
  Future<void> dispose() {
    isDisposed = true;
    return super.dispose();
  }
}

void main() {
  const narration = (
    audioUrl: 'https://example.com/a.mp3',
    duration: Duration(minutes: 10),
  );
  const narrated = PostDetail(
    post: Post(id: 'narrated', title: 'Narrated', narration: narration),
    html: '<p>One. Two. Three. Four.</p>',
    next: Post(id: 'silent'),
  );
  const silent = PostDetail(
    post: Post(id: 'silent', title: 'Silent'),
    html: '<p>First.</p><p>Second.</p>',
  );

  late _MockPosts posts;
  late _MockReadings readings;
  late _FakeSession session;
  late List<_FakeVoice> voices;
  late ListeningCubit cubit;

  setUpAll(() {
    registerFallbackValue(const Post(id: ''));
    registerFallbackValue(const ReadingPosition());
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    posts = _MockPosts();
    readings = _MockReadings();
    session = _FakeSession();
    voices = [];
    when(() => readings.read(any())).thenAnswer((_) async => null);
    when(
      () => readings.saveListenedTo(any(), any()),
    ).thenAnswer((_) async {});
    when(() => readings.savePosition(any(), any())).thenAnswer((_) async {});
    when(() => readings.open(any())).thenAnswer(
      (call) async => Reading(
        post: call.positionalArguments.first as Post,
        position: const ReadingPosition(),
        openedAt: DateTime(2026),
      ),
    );
    when(
      () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
    ).thenAnswer((_) => Stream.value(const Snapshot(silent)));
    cubit = ListeningCubit(
      posts: posts,
      readings: readings,
      session: session,
      speed: 1,
      createRecorded: (narration, {required speed, startAt = Duration.zero}) {
        final voice = _FakeVoice(
          duration: narration.duration,
          position: startAt,
        );
        voices.add(voice);
        return voice;
      },
      createSpeech: (script, {required speed, startAt = 0}) {
        final voice = _FakeVoice(
          duration: script.duration,
          position: script.startOf(startAt),
          script: script,
        );
        voices.add(voice);
        return voice;
      },
    );
  });

  tearDown(() => cubit.close());

  test('prefers a narration, and picks it up where it was left', () async {
    when(() => readings.read('narrated')).thenAnswer(
      (_) async => Reading(
        post: narrated.post,
        position: const ReadingPosition(),
        openedAt: DateTime(2026),
        listenedTo: const Duration(minutes: 3),
      ),
    );
    await cubit.start(narrated);
    expect(cubit.state.isRecording, isTrue);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(cubit.state.voice.position, const Duration(minutes: 3));
  });

  test('uses the device’s voice to start at a place in the text', () async {
    await cubit.start(narrated, from: (block: 0, flow: 0, offset: 6));
    expect(cubit.state.isRecording, isFalse);
    final voice = voices.single;
    expect(
      voice.script!.sentences[voice.script!.indexAt(voice.state.position)].text,
      'Two.',
    );
  });

  test('only the latest of several requests is heard', () async {
    unawaited(cubit.start(narrated));
    await cubit.start(silent);
    await pumpEventQueue();
    expect(cubit.state.isAbout('silent'), isTrue);
    expect(voices.where((voice) => !voice.isDisposed), hasLength(1));
  });

  test('stays quiet when paused before the sound came', () async {
    final starting = cubit.start(narrated);
    await cubit.pause();
    await starting;
    expect(cubit.state.voice.isPlaying, isFalse);
    expect(voices.every((voice) => !voice.state.isPlaying), isTrue);
    await cubit.play();
    expect(cubit.state.voice.isPlaying, isTrue);
  });

  test('stays quiet during a phone call', () async {
    session.isFree = false;
    await cubit.start(narrated);
    expect(cubit.state.voice.isPlaying, isFalse);
    expect(cubit.state.voice.isLoading, isFalse);
  });

  test('switches voices at about the same place', () async {
    await cubit.start(narrated);
    await cubit.seek(const Duration(minutes: 5));
    await cubit.switchVoice();
    expect(cubit.state.isRecording, isFalse);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(voices.first.isDisposed, isTrue);
    final VoiceState(:position, :duration) = cubit.state.voice;
    expect(position.inMilliseconds / duration.inMilliseconds, closeTo(.5, .2));
  });

  test('falls back to the device’s voice without a connection', () async {
    await cubit.start(narrated);
    voices.single.fail('offline');
    await pumpEventQueue();
    expect(cubit.state.isRecording, isFalse);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(cubit.state.failures, 0);

    voices.last.fail('no voice installed');
    await pumpEventQueue();
    expect(cubit.state.voice.isPlaying, isFalse);
    expect(cubit.state.failures, 1);
  });

  test('remembers the place, but not after the end', () async {
    await cubit.start(narrated);
    await cubit.seek(const Duration(minutes: 2));
    await pumpEventQueue();
    verify(
      () => readings.saveListenedTo('narrated', const Duration(minutes: 2)),
    ).called(1);
    voices.single.finish();
    await pumpEventQueue();
    verify(() => readings.saveListenedTo('narrated', Duration.zero)).called(1);
  });

  test('stays within the post', () async {
    await cubit.start(narrated);
    await cubit.skip(const Duration(hours: 1));
    await pumpEventQueue();
    expect(cubit.state.voice.position, narration.duration);
    await cubit.skip(-const Duration(hours: 1));
    await pumpEventQueue();
    expect(cubit.state.voice.position, Duration.zero);
  });

  group('at the end', () {
    test('goes on with the sequence', () async {
      await cubit.start(narrated, sequenceId: 's');
      voices.single.finish();
      await pumpEventQueue();
      expect(cubit.state.isAbout('silent'), isTrue);
      expect(cubit.state.sequenceId, 's');
      expect(cubit.state.voice.isPlaying, isTrue);
    });

    test('stops when it is not a sequence', () async {
      await cubit.start(narrated);
      voices.single.finish();
      await pumpEventQueue();
      expect(cubit.state.isAbout('narrated'), isTrue);
      expect(cubit.state.voice.isPlaying, isFalse);
    });

    test('stops when asked to sleep there', () async {
      await cubit.start(narrated, sequenceId: 's');
      cubit.setSleepTimer(const SleepAtEndOfPost());
      voices.single.finish();
      await pumpEventQueue();
      expect(cubit.state.isAbout('narrated'), isTrue);
      expect(cubit.state.sleepTimer, isNull);
    });

    test('says so when the next post cannot be had', () async {
      when(
        () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
      ).thenAnswer((_) => Stream.error(const NetworkException('offline')));
      await cubit.start(narrated, sequenceId: 's');
      voices.single.finish();
      await pumpEventQueue();
      expect(cubit.state.failures, 1);
    });
  });

  test('falls asleep on time', () {
    fakeAsync((async) {
      unawaited(cubit.start(narrated));
      async.flushMicrotasks();
      cubit.setSleepTimer(
        SleepAt(DateTime.now().add(const Duration(minutes: 5))),
      );
      async.elapse(const Duration(minutes: 4));
      expect(cubit.state.voice.isPlaying, isTrue);
      async.elapse(const Duration(minutes: 2));
      expect(cubit.state.voice.isPlaying, isFalse);
      expect(cubit.state.sleepTimer, isNull);
    });
  });

  test('leaves nothing behind when dismissed', () async {
    await cubit.start(narrated);
    await cubit.dismiss();
    expect(cubit.state.detail, isNull);
    expect(session.isActive, isFalse);
    expect(voices.single.isDisposed, isTrue);
  });
}
