import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/cubit/listening_cubit.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/audio/narrated_voice.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/audio/voice.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:mocktail/mocktail.dart';

class _MockPosts extends Mock implements PostsRepository {}

class _MockNarrations extends Mock implements NarrationsRepository {}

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
    this.narrated,
    this.from,
  }) {
    emit(VoiceState(duration: duration, position: position));
  }

  final SpeechScript? script;
  final NarratedPost? narrated;
  final SpokenPlace? from;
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

  const finley = NarrationVoice(id: 'finley', name: 'Finley');
  const maisie = NarrationVoice(id: 'maisie', name: 'Maisie');

  late _MockPosts posts;
  const firstReturn = Duration(milliseconds: 100);
  late _MockNarrations narrations;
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
    narrations = _MockNarrations();
    when(narrations.voices).thenAnswer((_) async => const [finley, maisie]);
    when(() => narrations.prepare(any())).thenAnswer(
      (_) async => const NarrationScript(
        id: 'script',
        blocks: [NarratedBlock(speech: 'Words.')],
        parts: [
          NarrationPart(id: 'p', startBlock: 0, endBlock: 1, characters: 1000),
        ],
      ),
    );
    when(
      () => narrations.existing(any(), any()),
    ).thenAnswer((_) async => const []);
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
      narrations: narrations,
      firstReturn: firstReturn,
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
      createNarrated:
          (
            post, {
            required speed,
            startAt = Duration.zero,
            from,
          }) {
            final voice = _FakeVoice(
              duration: post.duration,
              position: startAt,
              narrated: post,
              from: from,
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
    expect(cubit.state.source, VoiceSource.recording);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(cubit.state.voice.position, const Duration(minutes: 3));
  });

  test('has the site read what nobody recorded', () async {
    await cubit.start(silent);
    expect(cubit.state.source, VoiceSource.narration);
    expect(cubit.state.voiceId, 'finley');
    expect(cubit.state.voices, [finley, maisie]);
    expect(voices.single.narrated!.voiceId, 'finley');
    expect(cubit.state.voice.isPlaying, isTrue);
  });

  test('starts at a place in the text in a voice that can', () async {
    const place = (block: 0, flow: 0, offset: 6);
    await cubit.start(narrated, from: place);
    expect(cubit.state.source, VoiceSource.narration);
    expect(voices.single.from, place);
  });

  test('keeps to the voice that was chosen', () async {
    await cubit.start(silent);
    await cubit.chooseVoice(VoiceSource.narration, voiceId: 'maisie');
    expect(cubit.state.preferredVoice, 'maisie');
    expect(voices.first.isDisposed, isTrue);
    expect(voices.last.narrated!.voiceId, 'maisie');

    await cubit.chooseVoice(VoiceSource.device);
    expect(voices.last.script, isNotNull);
    await cubit.start(silent);
    expect(cubit.state.source, VoiceSource.device);
    expect(cubit.state.isFallback, isFalse);
    expect(voices, hasLength(4));
  });

  test('uses the site’s first voice if the chosen one is gone', () async {
    await cubit.chooseVoice(VoiceSource.narration, voiceId: 'retired');
    await cubit.start(silent);
    expect(cubit.state.voiceId, 'finley');
  });

  test('the device steps in for what the site does not read', () async {
    when(
      () => narrations.prepare(any()),
    ).thenAnswer((_) async => throw const RequestRejectedException('No'));
    await cubit.start(silent);
    expect(cubit.state.source, VoiceSource.device);
    expect(cubit.state.isFallback, isTrue);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(cubit.state.failures, 0);
    expect(cubit.state.preferredVoice, isNull);
  });

  test('the device goes on at the sentence where the site stopped', () async {
    await cubit.start(silent);
    voices.single
      ..emit(
        voices.single.state.copyWith(
          sentence: () => const SpokenSentence(
            text: 'Second.',
            flow: 1,
            block: 1,
            start: 0,
            end: 7,
          ),
        ),
      )
      ..fail('offline');
    await pumpEventQueue();
    expect(cubit.state.isFallback, isTrue);
    final voice = voices.last;
    expect(
      voice.script!.sentences[voice.script!.indexAt(voice.state.position)].text,
      'Second.',
    );
  });

  test('the site takes over again once it can be reached', () async {
    var isOnline = false;
    var attempts = 0;
    when(() => narrations.prepare(any())).thenAnswer((_) async {
      attempts++;
      if (!isOnline) throw const NetworkException('offline');
      return const NarrationScript(id: 's', blocks: [], parts: []);
    });
    Future<void> pass() => Future.delayed(firstReturn * 1.5);

    await cubit.start(silent);
    await pass();
    expect(cubit.state.isFallback, isTrue);
    expect(attempts, 2);

    // Nobody is listening, so there is nothing to see to.
    await cubit.pause();
    await pass();
    await pass();
    expect(attempts, 2);

    isOnline = true;
    await cubit.play();
    await pass();
    await pass();
    expect(cubit.state.isFallback, isFalse);
    expect(cubit.state.source, VoiceSource.narration);
    expect(cubit.state.voice.isPlaying, isTrue);
  });

  test('the device keeps reading if it is chosen while it steps in', () async {
    var isOnline = false;
    when(() => narrations.prepare(any())).thenAnswer((_) async {
      if (!isOnline) throw const NetworkException('offline');
      return const NarrationScript(id: 's', blocks: [], parts: []);
    });
    await cubit.start(silent);
    expect(cubit.state.isFallback, isTrue);
    await cubit.chooseVoice(VoiceSource.device);
    expect(cubit.state.isFallback, isFalse);
    isOnline = true;
    await Future<void>.delayed(firstReturn * 1.5);
    expect(cubit.state.source, VoiceSource.device);
    expect(voices, hasLength(1));
  });

  test('gives back to the recording it stepped in for', () async {
    when(
      () => posts.watchPost('narrated'),
    ).thenAnswer((_) => Stream.value(const Snapshot(narrated)));
    await cubit.chooseVoice(VoiceSource.device);
    await cubit.start(narrated);
    expect(cubit.state.source, VoiceSource.recording);
    voices.single.fail('offline');
    await pumpEventQueue();
    expect(cubit.state.source, VoiceSource.device);
    expect(cubit.state.isFallback, isTrue);
    await Future<void>.delayed(firstReturn * 1.5);
    expect(cubit.state.source, VoiceSource.recording);
    expect(cubit.state.isFallback, isFalse);
  });

  test('ends up in the voice that was chosen last', () async {
    await cubit.start(silent);
    await Future.wait([
      cubit.chooseVoice(VoiceSource.narration, voiceId: 'maisie'),
      cubit.chooseVoice(VoiceSource.narration, voiceId: 'finley'),
    ]);
    expect(cubit.state.voiceId, 'finley');
    expect(cubit.state.preferredVoice, 'finley');
    expect(voices.last.narrated!.voiceId, 'finley');
    expect(voices.last.state.isPlaying, isTrue);
  });

  test('a place from a slower voice is not past the end', () async {
    when(() => readings.read('silent')).thenAnswer(
      (_) async => Reading(
        post: silent.post,
        position: const ReadingPosition(),
        openedAt: DateTime(2026),
        listenedTo: const Duration(minutes: 3),
      ),
    );
    await cubit.start(silent);
    // The site takes 68 seconds.
    expect(cubit.state.voice.position, const Duration(seconds: 38));
  });

  test('can be paused and resumed while the site prepares', () async {
    final script = Completer<NarrationScript>();
    when(() => narrations.prepare(any())).thenAnswer((_) => script.future);
    final starting = cubit.start(silent);
    await pumpEventQueue();
    expect(cubit.state.voice.isLoading, isTrue);
    await cubit.pause();
    expect(cubit.state.voice.isPlaying, isFalse);
    verifyNever(() => readings.saveListenedTo(any(), any()));
    await cubit.play();
    expect(cubit.state.voice.isPlaying, isTrue);
    script.complete(
      const NarrationScript(
        id: 's',
        blocks: [],
        parts: [
          NarrationPart(id: 'p', startBlock: 0, endBlock: 0, characters: 9),
        ],
      ),
    );
    await starting;
    expect(voices.single.state.isPlaying, isTrue);
  });

  test('uses the device’s voice at a place in the text if asked to', () async {
    await cubit.chooseVoice(VoiceSource.device);
    await cubit.start(narrated, from: (block: 0, flow: 0, offset: 6));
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
    await cubit.chooseVoice(VoiceSource.device);
    expect(cubit.state.source, VoiceSource.device);
    expect(cubit.state.voice.isPlaying, isTrue);
    expect(voices.first.isDisposed, isTrue);
    final VoiceState(:position, :duration) = cubit.state.voice;
    expect(position.inMilliseconds / duration.inMilliseconds, closeTo(.5, .2));
  });

  test('falls back to the device’s voice without a connection', () async {
    await cubit.start(narrated);
    voices.single.fail('offline');
    await pumpEventQueue();
    expect(cubit.state.source, VoiceSource.device);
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

    test('still counts as playing while the next post loads', () async {
      final loading = Completer<Snapshot<PostDetail>>();
      when(
        () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
      ).thenAnswer((_) => Stream.fromFuture(loading.future));
      await cubit.start(narrated, sequenceId: 's');
      voices.single.finish();
      await pumpEventQueue();
      expect(session.isShownPlaying, isTrue);

      await cubit.pause();
      expect(session.isShownPlaying, isFalse);
      loading.complete(const Snapshot(silent));
      await pumpEventQueue();
      expect(cubit.state.isAbout('narrated'), isTrue);
      expect(cubit.state.voice.isPlaying, isFalse);
    });

    test('waits to hear what comes after the next post', () async {
      const onward = PostDetail(
        post: Post(id: 'silent', title: 'Silent'),
        html: '<p>First.</p>',
        sequence: SequenceBrief(id: 's', title: 'S'),
        next: Post(id: 'third'),
      );
      final stored = Snapshot(silent, cachedAt: DateTime(2026));
      Stream<Snapshot<PostDetail>> answers({required bool isOnline}) async* {
        yield stored;
        if (!isOnline) throw const NetworkException('offline');
        yield const Snapshot(onward);
      }

      when(
        () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
      ).thenAnswer((_) => answers(isOnline: true));
      await cubit.start(narrated, sequenceId: 's');
      voices.single.finish();
      await pumpEventQueue();
      expect(cubit.state.detail, onward);

      when(
        () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
      ).thenAnswer((_) => answers(isOnline: false));
      await cubit.start(narrated, sequenceId: 's');
      voices.last.finish();
      await pumpEventQueue();
      expect(cubit.state.detail, silent);
      expect(cubit.state.voice.isPlaying, isTrue);
    });

    test('does not wait long on a bad connection', () {
      fakeAsync((async) {
        // Like a request under way, which does not let itself be cancelled.
        Stream<Snapshot<PostDetail>> hanging(PostDetail stored) async* {
          yield Snapshot(stored, cachedAt: DateTime(2026));
          await Completer<void>().future;
        }

        void playUpTo(PostDetail stored) {
          when(
            () => posts.watchPost(any(), sequenceId: any(named: 'sequenceId')),
          ).thenAnswer((_) => hanging(stored));
          unawaited(cubit.start(narrated, sequenceId: 's'));
          async.flushMicrotasks();
          voices.last.finish();
          async.flushMicrotasks();
        }

        playUpTo(silent);
        expect(cubit.state.isAbout('narrated'), isTrue);
        async.elapse(const Duration(seconds: 5));
        expect(cubit.state.detail, silent);

        // Knows what comes after it already.
        final known = PostDetail(
          post: silent.post,
          html: silent.html,
          sequence: const SequenceBrief(id: 's', title: 'S'),
        );
        playUpTo(known);
        expect(cubit.state.detail, known);
      });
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
      expect(cubit.state.voice.isPlaying, isFalse);
      expect(session.isShownPlaying, isFalse);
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
