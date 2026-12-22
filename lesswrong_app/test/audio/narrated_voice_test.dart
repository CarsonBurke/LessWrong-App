import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/narrated_text.dart';
import 'package:lesswrong_app/audio/narrated_voice.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:mocktail/mocktail.dart';

/// Holds a playlist, and moves through it only when told to.
class _FakePlayer extends Fake implements AudioPlayer {
  final _states = StreamController<PlayerState>.broadcast();
  final _positions = StreamController<Duration>.broadcast();
  final _indexes = StreamController<int?>.broadcast();
  final _errors = StreamController<PlayerException>.broadcast();

  List<Uri> addresses = [];
  List<String> get playlist => [
    for (final address in addresses) address.pathSegments.last,
  ];

  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  Duration position = Duration.zero;
  @override
  int? currentIndex;
  @override
  double speed = 1;

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;
  @override
  Stream<Duration> get positionStream => _positions.stream;
  @override
  Stream<int?> get currentIndexStream => _indexes.stream;
  @override
  Stream<PlayerException> get errorStream => _errors.stream;

  void _tell() => _states.add(PlayerState(playing, processingState));

  void at(int index, Duration position) {
    currentIndex = index;
    this.position = position;
    _indexes.add(index);
    _positions.add(position);
  }

  void runOut() {
    processingState = ProcessingState.completed;
    _tell();
  }

  void breakDown() => _errors.add(PlayerException(0, 'lost', currentIndex));

  static Uri _address(AudioSource source) => (source as UriAudioSource).uri;

  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    addresses = audioSources.map(_address).toList();
    processingState = ProcessingState.ready;
    at(0, initialPosition ?? Duration.zero);
    _tell();
    return null;
  }

  @override
  Future<void> addAudioSource(AudioSource audioSource) async =>
      addresses.add(_address(audioSource));

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    processingState = ProcessingState.ready;
    at(index ?? currentIndex!, position!);
    _tell();
  }

  @override
  Future<void> play() async {
    playing = true;
    _tell();
  }

  @override
  Future<void> pause() async {
    playing = false;
    _tell();
  }

  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;

  @override
  Future<void> dispose() async {}
}

class _MockNarrations extends Mock implements NarrationsRepository {}

void main() {
  // Each takes a minute, by the estimate.
  const characters = 60000 ~/ 68;
  final parts = [
    for (var index = 0; index < 4; index++)
      NarrationPart(
        id: 'p$index',
        startBlock: index,
        endBlock: index + 1,
        characters: characters,
      ),
  ];
  NarrationAudio audio(String id) => NarrationAudio(
    partId: id,
    audioUrl: 'https://example.com/$id',
    timingsUrl: '',
    duration: const Duration(seconds: 50),
  );

  late _MockNarrations narrations;
  late _FakePlayer player;

  setUpAll(() => registerFallbackValue(audio('')));

  setUp(() {
    narrations = _MockNarrations();
    player = _FakePlayer();
    when(() => narrations.generate(any(), any())).thenAnswer(
      (call) async => audio(call.positionalArguments.first as String),
    );
    when(() => narrations.timings(any())).thenAnswer((_) async => const []);
    when(() => narrations.locate(any())).thenAnswer(
      (call) async => Uri.parse(
        (call.positionalArguments.first as NarrationAudio).audioUrl,
      ),
    );
    when(() => narrations.download(any())).thenAnswer(
      (call) async => Uri.file(
        '/${(call.positionalArguments.first as NarrationAudio).partId}',
      ),
    );
  });

  NarratedVoice voice({
    Duration startAt = Duration.zero,
    List<String> existing = const [],
  }) {
    final script = NarrationScript(
      id: 's',
      blocks: [for (final _ in parts) const NarratedBlock(speech: 'Words.')],
      parts: parts,
    );
    final voice = NarratedVoice(
      NarratedPost(
        narrations: narrations,
        script: script,
        text: NarratedText(script, ContentParser.parse('<p>Words.</p>')),
        voiceId: 'v',
        existing: existing.map(audio).toList(),
      ),
      speed: 1.5,
      startAt: startAt,
      player: player,
    );
    addTearDown(voice.dispose);
    return voice;
  }

  List<Object?> generated() => verify(
    () => narrations.generate(captureAny(), 'v'),
  ).captured;

  test('has only what is about to be heard made', () async {
    final reading = voice();
    await reading.play();
    await pumpEventQueue();
    expect(player.playing, isTrue);
    expect(player.speed, 1.5);
    expect(player.playlist, ['p0', 'p1', 'p2']);
    expect(generated(), ['p0', 'p1', 'p2']);

    player.at(1, const Duration(seconds: 5));
    await pumpEventQueue();
    expect(player.playlist, ['p0', 'p1', 'p2', 'p3']);
    expect(reading.state.position, const Duration(seconds: 55));
    expect(reading.state.duration, const Duration(seconds: 200));
  });

  test('starts in the middle, and moves without gaps', () async {
    final reading = voice(startAt: const Duration(seconds: 130));
    await reading.play();
    await pumpEventQueue();
    expect(player.playlist, ['p2', 'p3']);
    expect(player.position.inSeconds, closeTo(10, 1));

    // Within what the player has.
    await reading.seek(reading.state.position + const Duration(seconds: 50));
    expect(player.currentIndex, 1);
    expect(player.playlist, ['p2', 'p3']);

    // And outside of it.
    await reading.seek(const Duration(seconds: 3));
    await pumpEventQueue();
    expect(player.playlist.first, 'p0');
    expect(player.position, const Duration(seconds: 3));
    expect(player.playing, isTrue);
    expect(reading.state.isLoading, isFalse);
  });

  test('downloads what comes next, but does not make anyone wait', () async {
    await voice().play();
    await pumpEventQueue();
    verify(() => narrations.locate(any())).called(1);
    verify(() => narrations.download(any())).called(2);
    expect(player.addresses.map((uri) => uri.scheme), [
      'https',
      'file',
      'file',
    ]);
  });

  test('waits for a slow part, and still counts as playing', () async {
    final slow = Completer<NarrationAudio>();
    when(() => narrations.generate('p1', any())).thenAnswer((_) => slow.future);
    final reading = voice();
    await reading.play();
    await pumpEventQueue();
    player.runOut();
    await pumpEventQueue();
    expect(reading.state.isPlaying, isTrue);
    expect(reading.state.isLoading, isTrue);
    expect(reading.state.isFinished, isFalse);

    slow.complete(audio('p1'));
    await pumpEventQueue();
    expect(player.currentIndex, 1);
    expect(reading.state.isLoading, isFalse);
  });

  test('stays paused when paused before there is sound', () async {
    final reading = voice();
    await reading.play();
    await reading.pause();
    await pumpEventQueue();
    expect(player.playing, isFalse);
    expect(reading.state.isPlaying, isFalse);
    await reading.play();
    expect(player.playing, isTrue);
  });

  test('finishes after the last part, and can start over', () async {
    final reading = voice(existing: ['p0', 'p1', 'p2', 'p3']);
    await reading.play();
    await pumpEventQueue();
    expect(player.playlist, hasLength(4));
    verifyNever(() => narrations.generate(any(), any()));
    player
      ..at(3, const Duration(seconds: 50))
      ..runOut();
    await pumpEventQueue();
    expect(reading.state.isFinished, isTrue);
    expect(reading.state.isPlaying, isFalse);
    expect(reading.state.position, reading.state.duration);

    await reading.seek(Duration.zero);
    await reading.play();
    await pumpEventQueue();
    expect(reading.state.isFinished, isFalse);
    expect(reading.state.isPlaying, isTrue);
    expect(player.currentIndex, 0);
  });

  test('tries again before giving up', () {
    fakeAsync((async) {
      var attempts = 0;
      when(() => narrations.generate('p0', any())).thenAnswer((_) async {
        if (++attempts < 3) throw const NetworkException('offline');
        return audio('p0');
      });
      final reading = voice();
      final errors = <Object>[];
      reading.states.listen(null, onError: errors.add);
      unawaited(reading.play());
      async.elapse(const Duration(seconds: 10));
      expect(attempts, 3);
      expect(errors, isEmpty);
      expect(player.playing, isTrue);
    });
  });

  test('gives up at once on what the site refuses', () async {
    when(
      () => narrations.generate('p0', any()),
    ).thenAnswer((_) async => throw const RequestRejectedException('No'));
    final reading = voice();
    final error = expectLater(
      reading.states,
      emitsThrough(emitsError(anything)),
    );
    await reading.play();
    await error;
    verify(() => narrations.generate('p0', any())).called(1);
  });

  test('picks up where the connection broke, but not for ever', () async {
    final reading = voice();
    final errors = <Object>[];
    reading.states.listen(null, onError: errors.add);
    await reading.play();
    await pumpEventQueue();
    player.at(1, const Duration(seconds: 20));
    await pumpEventQueue();
    player.breakDown();
    await pumpEventQueue();
    expect(player.playlist.first, 'p1');
    expect(player.position, const Duration(seconds: 20));
    expect(player.playing, isTrue);
    expect(errors, isEmpty);

    player.breakDown();
    await pumpEventQueue();
    expect(errors, hasLength(1));
  });
}
